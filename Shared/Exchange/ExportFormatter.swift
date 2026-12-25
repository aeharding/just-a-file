import AuthenticationServices
import Foundation
import UniformTypeIdentifiers

public enum CredentialExportFormat: String, CaseIterable, Identifiable, Sendable {
    case cxfJSON
    case pkcs8PEM
    case vaultCompatibleJSON

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cxfJSON:
            return "Standard FIDO CXF (.json)"
        case .pkcs8PEM:
            return "PKCS#8 Private Key (.pem)"
        case .vaultCompatibleJSON:
            return "Vault-Compatible JSON (.json)"
        }
    }

    public var subtitle: String {
        switch self {
        case .cxfJSON:
            return "FIDO Credential Exchange Format v1.0 document"
        case .pkcs8PEM:
            return "RFC 5958 private key block(s) readable by standard crypto tools"
        case .vaultCompatibleJSON:
            return "Portable vault JSON containing fido2Credentials"
        }
    }

    public var fileExtension: String {
        switch self {
        case .cxfJSON, .vaultCompatibleJSON: return "json"
        case .pkcs8PEM: return "pem"
        }
    }

    public var contentType: UTType {
        switch self {
        case .cxfJSON, .vaultCompatibleJSON:
            return .json
        case .pkcs8PEM:
            return UTType(filenameExtension: "pem") ?? .plainText
        }
    }
}

public enum ExportFormatterError: LocalizedError, Sendable {
    case noPasskeysToExportAsPEM
    case noCredentialsToExport
    case unrecognizedImportFormat

    public var errorDescription: String? {
        switch self {
        case .noPasskeysToExportAsPEM:
            return "No passkey private keys are present in the selection to export as PKCS#8 PEM."
        case .noCredentialsToExport:
            return "There are no credentials to export."
        case .unrecognizedImportFormat:
            return "The selected file is not a valid FIDO CXF JSON or Vault-Compatible JSON document."
        }
    }
}

public struct ExportArtifact: Sendable {
    public let data: Data
    public let filename: String
    public let contentType: UTType
    public let format: CredentialExportFormat
}

public enum ExportFormatter {
    public static func exportSingleItem(
        _ item: VaultItem,
        database: VaultDatabase,
        format: CredentialExportFormat
    ) throws -> ExportArtifact {
        let data = try encode(items: [item], database: database, format: format)
        let baseName = sanitizeFilenameComponent(item.passkey?.relyingPartyIdentifier ?? item.displayTitle)
        let userPart = sanitizeFilenameComponent(item.displayAccountLabel)
        let suffix: String
        switch format {
        case .cxfJSON: suffix = "cxf"
        case .pkcs8PEM: suffix = "private-key"
        case .vaultCompatibleJSON: suffix = "vault"
        }
        let stem = userPart.isEmpty ? "\(baseName)-\(suffix)" : "\(baseName)-\(userPart)-\(suffix)"
        return ExportArtifact(
            data: data,
            filename: "\(stem).\(format.fileExtension)",
            contentType: format.contentType,
            format: format
        )
    }

    public static func exportWholeVault(
        database: VaultDatabase,
        format: CredentialExportFormat
    ) throws -> ExportArtifact {
        guard !database.items.isEmpty else {
            throw ExportFormatterError.noCredentialsToExport
        }
        let data = try encode(items: database.items, database: database, format: format)
        let dateStamp = Self.filenameDateString(from: Date())
        let suffix: String
        switch format {
        case .cxfJSON: suffix = "cxf"
        case .pkcs8PEM: suffix = "passkeys-pkcs8"
        case .vaultCompatibleJSON: suffix = "vault"
        }
        return ExportArtifact(
            data: data,
            filename: "just-a-file-\(suffix)-\(dateStamp).\(format.fileExtension)",
            contentType: format.contentType,
            format: format
        )
    }

    public static func encode(
        items: [VaultItem],
        database: VaultDatabase,
        format: CredentialExportFormat
    ) throws -> Data {
        switch format {
        case .cxfJSON:
            let cxf = CXFMapper.exportedCredentialData(items: items, database: database, formatVersion: .v1)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .secondsSince1970
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return try encoder.encode(cxf)

        case .pkcs8PEM:
            let passkeyItems = items.compactMap { item -> (VaultItem, VaultPasskey)? in
                guard let pk = item.passkey else { return nil }
                return (item, pk)
            }
            guard !passkeyItems.isEmpty else {
                throw ExportFormatterError.noPasskeysToExportAsPEM
            }
            if passkeyItems.count == 1 {
                let pem = passkeyItems[0].1.privateKeyPKCS8.pemEncoded(label: "PRIVATE KEY")
                return Data(pem.utf8)
            }
            var sections: [String] = []
            for (item, pk) in passkeyItems {
                let inspection = PKCS8Inspector.inspect(pkcs8DER: pk.privateKeyPKCS8)
                let header = [
                    "# Title: \(item.displayTitle)",
                    "# Relying Party (rpId): \(pk.relyingPartyIdentifier)",
                    "# Username: \(pk.userName)",
                    "# Credential ID (base64url): \(pk.credentialID.base64URLEncodedString)",
                    "# Algorithm: \(inspection.algorithm.displayName)"
                ].joined(separator: "\n")
                let pem = pk.privateKeyPKCS8.pemEncoded(label: "PRIVATE KEY")
                sections.append("\(header)\n\(pem)")
            }
            return Data(sections.joined(separator: "\n").utf8)

        case .vaultCompatibleJSON:
            let doc = PortableVaultDocument(items: items.map(PortableVaultItem.init(from:)))
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return try encoder.encode(doc)
        }
    }

    /// Imports items from either a FIDO CXF JSON document or a Vault-Compatible JSON document.
    public static func importFromJSONData(_ data: Data) throws -> [VaultItem] {
        // 1. Try standard FIDO CXF (ASExportedCredentialData)
        let cxfDecoder = JSONDecoder()
        cxfDecoder.dateDecodingStrategy = .secondsSince1970
        if let cxf = try? cxfDecoder.decode(ASExportedCredentialData.self, from: data) {
            return CXFMapper.vaultItems(from: cxf)
        }

        // 2. Try Vault-Compatible JSON with fido2Credentials
        let genericDecoder = JSONDecoder()
        if let portable = try? genericDecoder.decode(PortableVaultDocument.self, from: data) {
            return portable.items.compactMap { $0.toVaultItem() }
        }

        throw ExportFormatterError.unrecognizedImportFormat
    }

    public static func sanitizeFilenameComponent(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        let cleaned = raw.lowercased().unicodeScalars.map { scalar -> Character in
            allowed.contains(scalar) ? Character(scalar) : "-"
        }
        let collapsed = String(cleaned)
            .replacingOccurrences(of: "--+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-._"))
        return String(collapsed.prefix(48))
    }

    private static func filenameDateString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }
}

// MARK: - Portable Vault JSON Schema (with fido2Credentials)

public struct PortableVaultDocument: Codable, Sendable {
    public var encrypted: Bool
    public var folders: [PortableVaultFolder]
    public var items: [PortableVaultItem]

    public init(encrypted: Bool = false, folders: [PortableVaultFolder] = [], items: [PortableVaultItem]) {
        self.encrypted = encrypted
        self.folders = folders
        self.items = items
    }
}

public struct PortableVaultFolder: Codable, Sendable {
    public var id: String
    public var name: String
}

public struct PortableVaultItem: Codable, Sendable {
    public var id: String
    public var type: Int
    public var name: String
    public var notes: String?
    public var favorite: Bool?
    public var login: PortableVaultLogin?

    public init(from item: VaultItem) {
        self.id = item.id.uuidString.lowercased()
        self.type = 1
        self.name = item.displayTitle
        self.notes = item.notes
        self.favorite = item.favorite

        var uris = item.urls.map { PortableVaultURI(uri: $0) }
        if uris.isEmpty, let rp = item.passkey?.relyingPartyIdentifier {
            uris.append(PortableVaultURI(uri: "https://\(rp)"))
        }

        var fido2: [PortableFIDO2Credential] = []
        if let passkey = item.passkey {
            fido2.append(PortableFIDO2Credential(from: passkey))
        }

        self.login = PortableVaultLogin(
            uris: uris,
            username: item.password?.username ?? item.passkey?.userName,
            password: item.password?.password,
            totp: nil,
            fido2Credentials: fido2.isEmpty ? nil : fido2
        )
    }

    public func toVaultItem() -> VaultItem? {
        guard let login else { return nil }
        let urls = login.uris?.compactMap(\.uri) ?? []
        let password: VaultPassword?
        if let pass = login.password, !pass.isEmpty {
            password = VaultPassword(username: login.username ?? "", password: pass)
        } else {
            password = nil
        }

        var passkey: VaultPasskey?
        if let cred = login.fido2Credentials?.first,
           let keyData = Base64URL.decode(cred.keyValue),
           let credIDData = decodeCredentialID(cred.credentialId),
           let userHandleData = Base64URL.decode(cred.userHandle) {
            let created = cred.creationDate.flatMap { Self.parseISO8601($0) } ?? Date()
            passkey = VaultPasskey(
                credentialID: credIDData,
                relyingPartyIdentifier: cred.rpId,
                userName: cred.userName ?? login.username ?? "",
                userDisplayName: cred.userDisplayName ?? cred.userName ?? login.username ?? "",
                userHandle: userHandleData,
                privateKeyPKCS8: keyData,
                signCount: UInt32(cred.counter ?? "0") ?? 0,
                createdAt: created
            )
        }

        guard passkey != nil || password != nil else { return nil }
        return VaultItem(
            id: UUID(uuidString: id) ?? UUID(),
            title: name,
            subtitle: passkey?.userName ?? password?.username,
            favorite: favorite ?? false,
            createdAt: passkey?.createdAt ?? Date(),
            modifiedAt: Date(),
            urls: urls,
            passkey: passkey,
            password: password,
            notes: notes
        )
    }

    private func decodeCredentialID(_ raw: String) -> Data? {
        if let uuid = UUID(uuidString: raw) {
            var bytes = uuid.uuid
            return withUnsafeBytes(of: &bytes) { Data($0) }
        }
        return Base64URL.decode(raw)
    }

    private static func parseISO8601(_ string: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFractional.date(from: string) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }
}

public struct PortableVaultLogin: Codable, Sendable {
    public var uris: [PortableVaultURI]?
    public var username: String?
    public var password: String?
    public var totp: String?
    public var fido2Credentials: [PortableFIDO2Credential]?
}

public struct PortableVaultURI: Codable, Sendable {
    public var uri: String?
}

public struct PortableFIDO2Credential: Codable, Sendable {
    public var credentialId: String
    public var keyType: String
    public var keyAlgorithm: String
    public var keyCurve: String
    public var keyValue: String
    public var rpId: String
    public var userHandle: String
    public var userName: String?
    public var userDisplayName: String?
    public var rpName: String?
    public var counter: String?
    public var discoverable: String?
    public var creationDate: String?

    public init(from passkey: VaultPasskey) {
        let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        self.credentialId = passkey.credentialID.base64URLEncodedString
        self.keyType = "public-key"
        self.keyAlgorithm = inspection.algorithm.keyAlgorithmName
        self.keyCurve = inspection.algorithm.keyCurveName
        self.keyValue = passkey.privateKeyPKCS8.base64URLEncodedString
        self.rpId = passkey.relyingPartyIdentifier
        self.userHandle = passkey.userHandle.base64URLEncodedString
        self.userName = passkey.userName
        self.userDisplayName = passkey.userDisplayName
        self.rpName = passkey.relyingPartyIdentifier
        self.counter = String(passkey.signCount)
        self.discoverable = "true"
        self.creationDate = iso.string(from: passkey.createdAt)
    }
}
