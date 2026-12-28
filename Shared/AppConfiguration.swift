import Foundation

public enum AppConfiguration {
    public static let appDisplayName = "Just a File"
    public static let sourceRepositoryURL = URL(string: "https://github.com/aeharding/just-a-file")!
    public static let exporterRPID = "justafile.app"
    public static let vaultFileName = "vault.jaf"
    public static let keychainService = "app.justafile.vault.masterkey"
    public static let keychainAccount = "primary-aes256-gcm"

    public static var appGroupIdentifier: String? {
        resolvedInfoString(forKey: "JAFAppGroupIdentifier")
    }

    public static var keychainAccessGroup: String? {
        resolvedInfoString(forKey: "JAFKeychainAccessGroup")
    }

    public static var autoFillExtensionBundleID: String? {
        resolvedInfoString(forKey: "JAFAutoFillExtensionBundleID")
    }

    public static var sharedUserDefaults: UserDefaults {
        if let groupID = appGroupIdentifier,
           let suite = UserDefaults(suiteName: groupID) {
            return suite
        }
        return .standard
    }

    public static func vaultDirectoryURL(fileManager: FileManager = .default) throws -> URL {
        if let groupID = appGroupIdentifier,
           let container = fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
            let dir = container.appendingPathComponent("Vault", isDirectory: true)
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }

        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = appSupport.appendingPathComponent("JustAFile", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func vaultFileURL(fileManager: FileManager = .default) throws -> URL {
        try vaultDirectoryURL(fileManager: fileManager).appendingPathComponent(vaultFileName)
    }

    private static func resolvedInfoString(forKey key: String) -> String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else {
            return nil
        }
        return trimmed
    }
}
