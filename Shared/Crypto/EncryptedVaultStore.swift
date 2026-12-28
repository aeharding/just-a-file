import CryptoKit
import Foundation

public enum EncryptedVaultError: LocalizedError, Sendable {
    case invalidEnvelope
    case unsupportedVersion(UInt8)
    case decryptionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidEnvelope:
            return "The encrypted vault file is malformed or truncated."
        case .unsupportedVersion(let version):
            return "Unsupported encrypted vault format version (\(version))."
        case .decryptionFailed:
            return "Failed to authenticate and decrypt the local vault."
        }
    }
}

/// Authenticated AES-256-GCM local file store.
/// File format: `"JAF1"` (4 bytes) || version `0x01` (1 byte) || AES.GCM.SealedBox.combined (12B nonce || ciphertext || 16B tag).
/// The 5-byte header is passed as AAD to AES-GCM so header tampering is detected.
public final class EncryptedVaultStore: @unchecked Sendable {
    private static let magic = Data("JAF1".utf8)
    private static let formatVersion: UInt8 = 1

    private let fileURL: URL
    private let keyProvider: any MasterKeyProviding
    private let fileManager: FileManager
    private let queue = DispatchQueue(label: "app.justafile.encrypted-vault-store")

    public init(
        fileURL: URL? = nil,
        keyProvider: any MasterKeyProviding = KeychainMasterKeyProvider(),
        fileManager: FileManager = .default
    ) throws {
        self.fileURL = try fileURL ?? AppConfiguration.vaultFileURL(fileManager: fileManager)
        self.keyProvider = keyProvider
        self.fileManager = fileManager
    }

    public var vaultURL: URL { fileURL }

    public var vaultFileExists: Bool {
        fileManager.fileExists(atPath: fileURL.path)
    }

    public func deleteVaultFile() throws {
        try queue.sync {
            if fileManager.fileExists(atPath: fileURL.path) {
                try fileManager.removeItem(at: fileURL)
            }
        }
    }

    public func load() throws -> VaultDatabase {
        try queue.sync {
            guard fileManager.fileExists(atPath: fileURL.path) else {
                return VaultDatabase()
            }
            let envelope = try Data(contentsOf: fileURL)
            let key = try keyProvider.loadOrCreateMasterKey()
            let plaintext = try Self.decrypt(envelope: envelope, key: key)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(VaultDatabase.self, from: plaintext)
        }
    }

    public func save(_ database: VaultDatabase) throws {
        try queue.sync {
            var copy = database
            copy.updatedAt = Date()

            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            let plaintext = try encoder.encode(copy)

            let key = try keyProvider.loadOrCreateMasterKey()
            let envelope = try Self.encrypt(plaintext: plaintext, key: key)

            let directory = fileURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            #if os(iOS)
            try envelope.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try envelope.write(to: fileURL, options: [.atomic])
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            #endif
        }
    }

    public static func encrypt(plaintext: Data, key: SymmetricKey) throws -> Data {
        var header = magic
        header.append(formatVersion)
        let sealedBox = try AES.GCM.seal(plaintext, using: key, authenticating: header)
        guard let combined = sealedBox.combined else {
            throw EncryptedVaultError.invalidEnvelope
        }
        var output = Data(capacity: header.count + combined.count)
        output.append(header)
        output.append(combined)
        return output
    }

    public static func decrypt(envelope: Data, key: SymmetricKey) throws -> Data {
        guard envelope.count > magic.count + 1 + 28 else {
            throw EncryptedVaultError.invalidEnvelope
        }
        let headerPrefix = envelope.prefix(magic.count)
        guard headerPrefix == magic else {
            throw EncryptedVaultError.invalidEnvelope
        }
        let version = envelope[envelope.startIndex + magic.count]
        guard version == formatVersion else {
            throw EncryptedVaultError.unsupportedVersion(version)
        }
        let header = envelope.prefix(magic.count + 1)
        let combined = envelope.dropFirst(magic.count + 1)

        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key, authenticating: header)
        } catch {
            throw EncryptedVaultError.decryptionFailed
        }
    }
}
