import AuthenticationServices
import Foundation
import OSLog

public enum CredentialStoreSync {
    private static let logger = Logger(subsystem: "app.justafile", category: "CredentialStoreSync")

    public static func isAutoFillEnabled() async -> Bool {
        let state = await ASCredentialIdentityStore.shared.state()
        return state.isEnabled
    }

    public static func sync(items: [VaultItem]) async {
        let store = ASCredentialIdentityStore.shared
        let state = await store.state()
        guard state.isEnabled else {
            logger.debug("ASCredentialIdentityStore is disabled; skipping identity sync.")
            return
        }

        var identities: [any ASCredentialIdentity] = []
        identities.reserveCapacity(items.count * 2)

        for item in items {
            if let passkey = item.passkey {
                let passkeyIdentity = ASPasskeyCredentialIdentity(
                    relyingPartyIdentifier: passkey.relyingPartyIdentifier,
                    userName: passkey.userName,
                    credentialID: passkey.credentialID,
                    userHandle: passkey.userHandle,
                    recordIdentifier: item.id.uuidString
                )
                identities.append(passkeyIdentity)
            }

            if let password = item.password,
               let domain = item.primaryDomain,
               !domain.isEmpty {
                let serviceID = ASCredentialServiceIdentifier(identifier: domain, type: .domain)
                let passwordIdentity = ASPasswordCredentialIdentity(
                    serviceIdentifier: serviceID,
                    user: password.username,
                    recordIdentifier: item.id.uuidString
                )
                identities.append(passwordIdentity)
            }
        }

        do {
            try await store.replaceCredentialIdentities(identities)
            logger.info("Synchronized \(identities.count) credential identities to AutoFill store.")
        } catch {
            logger.error("Failed to synchronize credential identities: \(error.localizedDescription, privacy: .public)")
        }
    }

    public static func clear() async {
        let store = ASCredentialIdentityStore.shared
        let state = await store.state()
        guard state.isEnabled else { return }
        do {
            try await store.removeAllCredentialIdentities()
        } catch {
            logger.error("Failed to clear credential identities: \(error.localizedDescription, privacy: .public)")
        }
    }
}
