@preconcurrency import AuthenticationServices
import Foundation
import Observation
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
@Observable
public final class VaultViewModel {
    private enum DefaultsKey {
        static let classicVaultMode = "jaf.classicVaultMode"
        static let autoLockSeconds = "jaf.autoLockSeconds"
        static let testPasskeyCounter = "jaf.testPasskeyCounter"
    }

    public private(set) var database = VaultDatabase()
    public private(set) var isUnlocked = false
    public private(set) var isAuthenticating = false
    public private(set) var isAutoFillEnabled = false
    public var searchText = ""
    public var selectedFilter: VaultFilter = .all
    public var selectedItemID: UUID?

    public var classicVaultMode: Bool {
        didSet {
            defaults.set(classicVaultMode, forKey: DefaultsKey.classicVaultMode)
        }
    }

    public var autoLockTimeout: AutoLockTimeout {
        didSet {
            defaults.set(autoLockTimeout.rawValue, forKey: DefaultsKey.autoLockSeconds)
        }
    }

    public var pendingImportToken: UUID?
    public var importBannerText: String?
    public var errorBannerMessage: String?
    public var toastMessage: String?

    private var lastBackgroundDate: Date?
    private let defaults: UserDefaults
    private var store: EncryptedVaultStore?

    public init(defaults: UserDefaults = AppConfiguration.sharedUserDefaults) {
        self.defaults = defaults
        self.classicVaultMode = defaults.bool(forKey: DefaultsKey.classicVaultMode)
        let savedSeconds = defaults.object(forKey: DefaultsKey.autoLockSeconds) as? Int ?? AutoLockTimeout.oneMinute.rawValue
        self.autoLockTimeout = AutoLockTimeout(rawValue: savedSeconds) ?? .oneMinute

        do {
            let store = try EncryptedVaultStore()
            self.store = store
            if !store.vaultFileExists {
                // First launch with no saved credentials yet: show the empty state immediately
                // without putting a Face ID wall in front of an empty vault.
                self.isUnlocked = true
            }
        } catch {
            self.errorBannerMessage = "Could not initialize local vault storage: \(error.localizedDescription)"
        }
    }

    // MARK: - Filtered Items

    public var filteredItems: [VaultItem] {
        database.items
            .filter { item in
                switch selectedFilter {
                case .all:
                    break
                case .passkeys:
                    guard item.hasPasskey else { return false }
                case .passwords:
                    guard item.hasPassword else { return false }
                }
                return item.matches(searchText: searchText)
            }
            .sorted { lhs, rhs in
                lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle) == .orderedAscending
            }
    }

    public var selectedItem: VaultItem? {
        guard let selectedItemID else { return nil }
        return database.items.first { $0.id == selectedItemID }
    }

    public var passkeyCount: Int {
        database.items.filter(\.hasPasskey).count
    }

    public var passwordCount: Int {
        database.items.filter(\.hasPassword).count
    }

    // MARK: - Authentication & Lock Lifecycle

    public func unlock(using importManager: ASCredentialImportManager? = nil) async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }

        do {
            let authenticated = try await BiometricGate.authenticate(
                reason: "Unlock your local Just a File credential vault."
            )
            guard authenticated else { return }

            try reloadVaultFromDisk()
            isUnlocked = true
            lastBackgroundDate = nil
            await refreshAutoFillStatus()

            if let token = pendingImportToken, let importManager {
                pendingImportToken = nil
                await completeCXPImport(token: token, importManager: importManager)
            }
        } catch {
            if let nsError = error as NSError?, nsError.code == -2 { // LAError.userCancel
                return
            }
            errorBannerMessage = error.localizedDescription
        }
    }

    public func lock() {
        guard let store, store.vaultFileExists, !database.items.isEmpty else {
            return
        }
        isUnlocked = false
        database = VaultDatabase()
        selectedItemID = nil
    }

    public func handleScenePhaseChange(_ newPhase: ScenePhase) {
        switch newPhase {
        case .background:
            lastBackgroundDate = Date()
            if autoLockTimeout == .immediate {
                lock()
            }
        case .active:
            if isUnlocked, let lastBackgroundDate {
                let elapsed = Date().timeIntervalSince(lastBackgroundDate)
                if elapsed >= TimeInterval(autoLockTimeout.rawValue) {
                    lock()
                }
            }
            self.lastBackgroundDate = nil
            if isUnlocked {
                Task { await refreshAutoFillStatus() }
            }
        default:
            break
        }
    }

    public func reloadVaultFromDisk() throws {
        guard let store else {
            throw EncryptedVaultError.invalidEnvelope
        }
        database = try store.load()
        selectSensibleDefaultFilter()
    }

    private func selectSensibleDefaultFilter() {
        if passkeyCount > 0 {
            selectedFilter = .passkeys
        } else if passwordCount > 0 {
            selectedFilter = .passwords
        } else {
            selectedFilter = .all
        }
    }

    public func refreshAutoFillStatus() async {
        isAutoFillEnabled = await CredentialStoreSync.isAutoFillEnabled()
    }

    public func syncAutoFillNow() async {
        await CredentialStoreSync.sync(items: database.items)
        await refreshAutoFillStatus()
        showToast(isAutoFillEnabled ? "AutoFill identities synced." : "Enable Just a File in System Settings to use AutoFill.")
    }

    // MARK: - CRUD & Test Passkey Generation

    public func generateTestPasskey() {
        do {
            let counter = defaults.integer(forKey: DefaultsKey.testPasskeyCounter)
            let item = try WebAuthnEngine.generateTestPasskeyItem(sequenceNumber: counter)
            defaults.set(counter + 1, forKey: DefaultsKey.testPasskeyCounter)
            try addItem(item)
            selectedFilter = .passkeys
            selectedItemID = item.id
            showToast("Generated test passkey for \(item.passkey?.relyingPartyIdentifier ?? "demo.example").")
        } catch {
            errorBannerMessage = error.localizedDescription
        }
    }

    public func addItem(_ item: VaultItem) throws {
        database.items.insert(item, at: 0)
        try persistAndSync()
    }

    public func updateItem(_ item: VaultItem) throws {
        guard let index = database.items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.modifiedAt = Date()
        database.items[index] = updated
        try persistAndSync()
    }

    public func deleteItem(id: UUID) {
        database.items.removeAll { $0.id == id }
        if selectedItemID == id {
            selectedItemID = nil
        }
        do {
            try persistAndSync()
        } catch {
            errorBannerMessage = error.localizedDescription
        }
    }

    public func deleteItems(at offsets: IndexSet) {
        let idsToDelete = offsets.map { filteredItems[$0].id }
        database.items.removeAll { idsToDelete.contains($0.id) }
        if let selectedItemID, idsToDelete.contains(selectedItemID) {
            self.selectedItemID = nil
        }
        do {
            try persistAndSync()
        } catch {
            errorBannerMessage = error.localizedDescription
        }
    }

    private func persistAndSync() throws {
        guard let store else {
            throw EncryptedVaultError.invalidEnvelope
        }
        try store.save(database)
        let snapshot = database.items
        Task {
            await CredentialStoreSync.sync(items: snapshot)
        }
    }

    // MARK: - Bidirectional Credential Exchange (CXP)

    public func handleIncomingCredentialExchange(
        userActivity: NSUserActivity,
        importManager: ASCredentialImportManager
    ) {
        guard userActivity.activityType == ASCredentialExchangeActivity,
              let token = userActivity.userInfo?[ASCredentialImportToken] as? UUID else {
            return
        }

        if isUnlocked {
            Task {
                await completeCXPImport(token: token, importManager: importManager)
            }
        } else {
            pendingImportToken = token
            Task {
                await unlock(using: importManager)
            }
        }
    }

    public func completeCXPImport(token: UUID, importManager: ASCredentialImportManager) async {
        nonisolated(unsafe) let manager = importManager
        do {
            let exportedData = try await manager.importCredentials(token: token)
            let incomingItems = CXFMapper.vaultItems(from: exportedData)
            let summary = CXFMapper.merge(
                importedItems: incomingItems,
                into: &database,
                sourceDescription: "Credential Exchange Handoff"
            )
            try persistAndSync()
            selectSensibleDefaultFilter()
            showImportBanner(summary)
        } catch {
            errorBannerMessage = "Credential Exchange import failed: \(Self.detailedErrorMessage(error))"
        }
    }

    public func exportViaCXP(
        items: [VaultItem],
        exportManager: ASCredentialExportManager
    ) async {
        guard !items.isEmpty else {
            errorBannerMessage = "There are no credentials to transfer."
            return
        }
        nonisolated(unsafe) let manager = exportManager
        do {
            let options = try await manager.requestExport(for: AppConfiguration.autoFillExtensionBundleID)
            let payload = CXFMapper.exportedCredentialData(
                items: items,
                database: database,
                formatVersion: options.formatVersion
            )
            try await manager.exportCredentials(payload)
            showToast("Ceremonial transfer handed off to receiving app.")
        } catch {
            let nsError = error as NSError
            if nsError.code == ASAuthorizationError.canceled.rawValue || nsError.code == 1 || nsError.code == -2 {
                return
            }
            errorBannerMessage = "Credential Exchange transfer did not complete: \(Self.detailedErrorMessage(error))"
        }
    }

    private static func detailedErrorMessage(_ error: Error) -> String {
        let nsError = error as NSError
        var parts: [String] = [nsError.localizedDescription]
        if let reason = nsError.localizedFailureReason, !reason.isEmpty, !nsError.localizedDescription.contains(reason) {
            parts.append(reason)
        }
        if let debug = nsError.userInfo[NSDebugDescriptionErrorKey] as? String, !debug.isEmpty {
            parts.append(debug)
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            parts.append("(\(underlying.domain) \(underlying.code): \(underlying.localizedDescription))")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - File Import & Export

    public func importJSONFile(from url: URL) {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let data = try Data(contentsOf: url)
            let incoming = try ExportFormatter.importFromJSONData(data)
            let summary = CXFMapper.merge(
                importedItems: incoming,
                into: &database,
                sourceDescription: url.lastPathComponent
            )
            try persistAndSync()
            selectSensibleDefaultFilter()
            showImportBanner(summary)
        } catch {
            errorBannerMessage = error.localizedDescription
        }
    }

    private func showImportBanner(_ summary: VaultImportSummary) {
        var parts: [String] = []
        if summary.addedPasskeys > 0 {
            parts.append("\(summary.addedPasskeys) \(summary.addedPasskeys == 1 ? "passkey" : "passkeys")")
        }
        if summary.addedPasswords > 0 {
            parts.append("\(summary.addedPasswords) \(summary.addedPasswords == 1 ? "password" : "passwords")")
        }
        if parts.isEmpty {
            if summary.updatedItems > 0 {
                importBannerText = "Updated \(summary.updatedItems) existing \(summary.updatedItems == 1 ? "item" : "items")."
            } else {
                importBannerText = "Everything from this handoff is already in your vault."
            }
        } else {
            importBannerText = "Imported \(parts.joined(separator: " and ")). Ceremonial handoff complete."
        }
    }

    public func makeExportArtifact(for item: VaultItem?, format: CredentialExportFormat) throws -> ExportArtifact {
        if let item {
            return try ExportFormatter.exportSingleItem(item, database: database, format: format)
        } else {
            return try ExportFormatter.exportWholeVault(database: database, format: format)
        }
    }

    // MARK: - Clipboard & Toast

    public func copyToClipboard(_ value: String, label: String) {
        #if canImport(UIKit)
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: value]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)]
        )
        #elseif canImport(AppKit)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
        #endif
        showToast("Copied \(label).")
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }
}
