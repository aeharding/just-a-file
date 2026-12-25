import CryptoKit
import Foundation
import Security

public protocol MasterKeyProviding: Sendable {
    func loadOrCreateMasterKey() throws -> SymmetricKey
}

public enum MasterKeyError: LocalizedError, Sendable {
    case keychainFailure(OSStatus)
    case invalidKeyLength(Int)

    public var errorDescription: String? {
        switch self {
        case .keychainFailure(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
            return "Keychain error while accessing the vault key: \(message)."
        case .invalidKeyLength(let count):
            return "Stored vault key had unexpected length (\(count) bytes)."
        }
    }
}

public struct KeychainMasterKeyProvider: MasterKeyProviding, Sendable {
    private let service: String
    private let account: String
    private let accessGroup: String?

    public init(
        service: String = AppConfiguration.keychainService,
        account: String = AppConfiguration.keychainAccount,
        accessGroup: String? = AppConfiguration.keychainAccessGroup
    ) {
        self.service = service
        self.account = account
        self.accessGroup = accessGroup
    }

    public func loadOrCreateMasterKey() throws -> SymmetricKey {
        if let existing = try loadKey(useAccessGroup: true) {
            return existing
        }

        let newKey = SymmetricKey(size: .bits256)
        let keyData = newKey.withUnsafeBytes { Data($0) }

        do {
            try storeKey(keyData, useAccessGroup: true)
            return newKey
        } catch MasterKeyError.keychainFailure(errSecMissingEntitlement) {
            // Fallback for unsigned local/simulator builds without a provisioned keychain access group.
            if let existingFallback = try loadKey(useAccessGroup: false) {
                return existingFallback
            }
            try storeKey(keyData, useAccessGroup: false)
            return newKey
        }
    }

    private func baseQuery(useAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true
        ]
        if useAccessGroup, let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private func loadKey(useAccessGroup: Bool) throws -> SymmetricKey? {
        var query = baseQuery(useAccessGroup: useAccessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else {
                throw MasterKeyError.invalidKeyLength(0)
            }
            guard data.count == 32 else {
                throw MasterKeyError.invalidKeyLength(data.count)
            }
            return SymmetricKey(data: data)
        case errSecItemNotFound:
            return nil
        case errSecMissingEntitlement where useAccessGroup:
            return try loadKey(useAccessGroup: false)
        default:
            throw MasterKeyError.keychainFailure(status)
        }
    }

    private func storeKey(_ data: Data, useAccessGroup: Bool) throws {
        var query = baseQuery(useAccessGroup: useAccessGroup)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return
        }
        guard status == errSecSuccess else {
            throw MasterKeyError.keychainFailure(status)
        }
    }
}

public struct EphemeralMasterKeyProvider: MasterKeyProviding, Sendable {
    private let key: SymmetricKey

    public init(key: SymmetricKey = SymmetricKey(size: .bits256)) {
        self.key = key
    }

    public func loadOrCreateMasterKey() throws -> SymmetricKey {
        key
    }
}
