import Foundation

public struct VaultDatabase: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var accountID: Data
    public var accountUserName: String
    public var accountEmail: String
    public var accountFullName: String?
    public var items: [VaultItem]
    public var updatedAt: Date

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        accountID: Data = Self.makeRandomID(),
        accountUserName: String = "local",
        accountEmail: String = "local@justafile.invalid",
        accountFullName: String? = "Local Vault",
        items: [VaultItem] = [],
        updatedAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.accountID = accountID
        self.accountUserName = accountUserName
        self.accountEmail = accountEmail
        self.accountFullName = accountFullName
        self.items = items
        self.updatedAt = updatedAt
    }

    public static func makeRandomID() -> Data {
        var uuid = UUID().uuid
        return withUnsafeBytes(of: &uuid) { Data($0) }
    }
}

public struct VaultItem: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var rawCXFID: Data
    public var title: String
    public var subtitle: String?
    public var favorite: Bool
    public var tags: [String]
    public var createdAt: Date
    public var modifiedAt: Date
    public var urls: [String]
    public var passkey: VaultPasskey?
    public var password: VaultPassword?
    public var totp: VaultTOTP?
    public var notes: String?
    /// Lossless storage for any additional CXF credentials (e.g. custom fields, SSH keys)
    /// encoded as JSON using `ASImportableCredential` so round-trip CXP/CXF exports keep them intact.
    public var rawExtraCredentials: [Data]

    public init(
        id: UUID = UUID(),
        rawCXFID: Data? = nil,
        title: String,
        subtitle: String? = nil,
        favorite: Bool = false,
        tags: [String] = [],
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        urls: [String] = [],
        passkey: VaultPasskey? = nil,
        password: VaultPassword? = nil,
        totp: VaultTOTP? = nil,
        notes: String? = nil,
        rawExtraCredentials: [Data] = []
    ) {
        self.id = id
        if let rawCXFID {
            self.rawCXFID = rawCXFID
        } else {
            var uuidBytes = id.uuid
            self.rawCXFID = withUnsafeBytes(of: &uuidBytes) { Data($0) }
        }
        self.title = title
        self.subtitle = subtitle
        self.favorite = favorite
        self.tags = tags
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.urls = urls
        self.passkey = passkey
        self.password = password
        self.totp = totp
        self.notes = notes
        self.rawExtraCredentials = rawExtraCredentials
    }

    public var hasPasskey: Bool { passkey != nil }
    public var hasPassword: Bool { password != nil }

    public var displayTitle: String {
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        if let rp = passkey?.relyingPartyIdentifier, !rp.isEmpty {
            return rp
        }
        if let host = primaryDomain, !host.isEmpty {
            return host
        }
        return "Untitled Credential"
    }

    public var displayAccountLabel: String {
        if let name = passkey?.userName, !name.isEmpty {
            return name
        }
        if let user = password?.username, !user.isEmpty {
            return user
        }
        if let subtitle, !subtitle.isEmpty {
            return subtitle
        }
        return primaryDomain ?? ""
    }

    public var primaryDomain: String? {
        if let rp = passkey?.relyingPartyIdentifier, !rp.isEmpty {
            return rp
        }
        for raw in urls {
            if let host = URL(string: raw)?.host(percentEncoded: false), !host.isEmpty {
                return host
            }
            if let host = URL(string: "https://\(raw)")?.host(percentEncoded: false), !host.isEmpty {
                return host
            }
        }
        return nil
    }

    public func matches(searchText: String) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return true }
        let haystacks: [String?] = [
            title,
            subtitle,
            passkey?.relyingPartyIdentifier,
            passkey?.userName,
            passkey?.userDisplayName,
            password?.username,
            notes
        ] + urls + tags
        return haystacks.compactMap { $0?.lowercased() }.contains { $0.contains(query) }
    }
}

public struct VaultPasskey: Codable, Hashable, Sendable {
    public var credentialID: Data
    public var relyingPartyIdentifier: String
    public var userName: String
    public var userDisplayName: String
    public var userHandle: Data
    /// PKCS#8 ASN.1 DER private key bytes (RFC 5958).
    public var privateKeyPKCS8: Data
    public var signCount: UInt32
    public var createdAt: Date

    public init(
        credentialID: Data,
        relyingPartyIdentifier: String,
        userName: String,
        userDisplayName: String,
        userHandle: Data,
        privateKeyPKCS8: Data,
        signCount: UInt32 = 0,
        createdAt: Date = Date()
    ) {
        self.credentialID = credentialID
        self.relyingPartyIdentifier = relyingPartyIdentifier
        self.userName = userName
        self.userDisplayName = userDisplayName
        self.userHandle = userHandle
        self.privateKeyPKCS8 = privateKeyPKCS8
        self.signCount = signCount
        self.createdAt = createdAt
    }
}

public struct VaultPassword: Codable, Hashable, Sendable {
    public var username: String
    public var password: String

    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}

public struct VaultTOTP: Codable, Hashable, Sendable {
    public var secret: Data
    public var period: UInt16
    public var digits: UInt16
    public var algorithm: String
    public var issuer: String?
    public var userName: String?

    public init(
        secret: Data,
        period: UInt16 = 30,
        digits: UInt16 = 6,
        algorithm: String = "sha1",
        issuer: String? = nil,
        userName: String? = nil
    ) {
        self.secret = secret
        self.period = period
        self.digits = digits
        self.algorithm = algorithm
        self.issuer = issuer
        self.userName = userName
    }
}

public enum VaultFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case passkeys = "Passkeys"
    case passwords = "Passwords"

    public var id: String { rawValue }
}
