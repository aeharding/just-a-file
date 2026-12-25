import AuthenticationServices
import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum ExtensionFlowMode {
    case authenticateAndFulfill(any ASCredentialRequest)
    case pickCredential(serviceIdentifiers: [ASCredentialServiceIdentifier], passkeyParams: ASPasskeyCredentialRequestParameters?)
    case registerPasskey(ASPasskeyCredentialRequest)
}

@MainActor
final class CredentialProviderViewController: ASCredentialProviderViewController {
    #if canImport(UIKit)
    private var hostingController: UIHostingController<ExtensionRootView>?
    #elseif canImport(AppKit)
    private var hostingController: NSHostingController<ExtensionRootView>?
    #endif

    override func loadView() {
        #if canImport(UIKit)
        super.loadView()
        #elseif canImport(AppKit)
        self.view = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 480))
        self.preferredContentSize = NSSize(width: 420, height: 480)
        #endif
    }

    // MARK: - Background Requests (Always Require Biometric / Passcode Verification)

    override func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        let error = NSError(
            domain: ASExtensionErrorDomain,
            code: ASExtensionError.userInteractionRequired.rawValue
        )
        extensionContext.cancelRequest(withError: error)
    }

    // MARK: - Interactive Requests

    override func prepareInterfaceToProvideCredential(for credentialRequest: any ASCredentialRequest) {
        presentExtensionUI(mode: .authenticateAndFulfill(credentialRequest))
    }

    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        presentExtensionUI(mode: .pickCredential(serviceIdentifiers: serviceIdentifiers, passkeyParams: nil))
    }

    override func prepareCredentialList(
        for serviceIdentifiers: [ASCredentialServiceIdentifier],
        requestParameters: ASPasskeyCredentialRequestParameters
    ) {
        presentExtensionUI(
            mode: .pickCredential(serviceIdentifiers: serviceIdentifiers, passkeyParams: requestParameters)
        )
    }

    override func prepareInterface(forPasskeyRegistration registrationRequest: any ASCredentialRequest) {
        guard let passkeyRequest = registrationRequest as? ASPasskeyCredentialRequest else {
            cancelWithError(.failed)
            return
        }
        presentExtensionUI(mode: .registerPasskey(passkeyRequest))
    }

    // MARK: - Hosting & Completion Bridges

    private func presentExtensionUI(mode: ExtensionFlowMode) {
        let rootView = ExtensionRootView(
            mode: mode,
            onSelectPasskey: { [weak self] item, clientDataHash in
                self?.completePasskeyAssertion(item: item, clientDataHash: clientDataHash)
            },
            onSelectPassword: { [weak self] password in
                self?.completePasswordSelection(password: password)
            },
            onRegisterPasskey: { [weak self] request in
                self?.completePasskeyRegistration(request: request)
            },
            onCancel: { [weak self] in
                self?.cancelWithError(.userCanceled)
            },
            onFail: { [weak self] code in
                self?.cancelWithError(code)
            }
        )

        #if canImport(UIKit)
        if let existing = hostingController {
            existing.rootView = rootView
            return
        }
        let host = UIHostingController(rootView: rootView)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
        hostingController = host
        #elseif canImport(AppKit)
        if let existing = hostingController {
            existing.rootView = rootView
            return
        }
        let host = NSHostingController(rootView: rootView)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        hostingController = host
        #endif
    }

    private func completePasskeyAssertion(item: VaultItem, clientDataHash: Data) {
        guard let passkey = item.passkey else {
            cancelWithError(.credentialIdentityNotFound)
            return
        }
        do {
            let assertion = try WebAuthnEngine.createAssertion(
                for: passkey,
                clientDataHash: clientDataHash,
                userVerified: true
            )
            let credential = ASPasskeyAssertionCredential(
                userHandle: assertion.userHandle,
                relyingParty: assertion.relyingPartyIdentifier,
                signature: assertion.signature,
                clientDataHash: clientDataHash,
                authenticatorData: assertion.authenticatorData,
                credentialID: assertion.credentialID
            )
            extensionContext.completeAssertionRequest(using: credential, completionHandler: nil)
        } catch {
            cancelWithError(.failed)
        }
    }

    private func completePasswordSelection(password: VaultPassword) {
        let credential = ASPasswordCredential(user: password.username, password: password.password)
        extensionContext.completeRequest(withSelectedCredential: credential, completionHandler: nil)
    }

    private func completePasskeyRegistration(request: ASPasskeyCredentialRequest) {
        guard let identity = request.credentialIdentity as? ASPasskeyCredentialIdentity else {
            cancelWithError(.failed)
            return
        }

        do {
            let store = try EncryptedVaultStore()
            var database = try store.load()

            // Respect WebAuthn excludeCredentials list.
            if let excluded = request.excludedCredentials, !excluded.isEmpty {
                let excludedIDs = Set(excluded.map(\.credentialID))
                let alreadyExists = database.items.contains { item in
                    guard let pk = item.passkey else { return false }
                    return pk.relyingPartyIdentifier.caseInsensitiveCompare(identity.relyingPartyIdentifier) == .orderedSame
                        && excludedIDs.contains(pk.credentialID)
                }
                if alreadyExists {
                    cancelWithError(.matchedExcludedCredential)
                    return
                }
            }

            let supportedAlgs = request.supportedAlgorithms.map(\.rawValue)
            let reg = try WebAuthnEngine.createRegistration(
                relyingPartyIdentifier: identity.relyingPartyIdentifier,
                userName: identity.userName,
                userDisplayName: identity.userName,
                userHandle: identity.userHandle,
                supportedCOSEAlgorithms: supportedAlgs,
                userVerified: true
            )

            let now = Date()
            let newItem = VaultItem(
                title: identity.relyingPartyIdentifier,
                subtitle: identity.userName,
                createdAt: now,
                modifiedAt: now,
                urls: ["https://\(identity.relyingPartyIdentifier)"],
                passkey: reg.passkey
            )
            database.items.insert(newItem, at: 0)
            try store.save(database)

            let snapshot = database.items
            let registrationCredential = ASPasskeyRegistrationCredential(
                relyingParty: identity.relyingPartyIdentifier,
                clientDataHash: request.clientDataHash,
                credentialID: reg.passkey.credentialID,
                attestationObject: reg.attestationObject
            )

            extensionContext.completeRegistrationRequest(using: registrationCredential) { _ in
                Task {
                    await CredentialStoreSync.sync(items: snapshot)
                }
            }
        } catch {
            cancelWithError(.failed)
        }
    }

    private func cancelWithError(_ code: ASExtensionError.Code) {
        let error = NSError(domain: ASExtensionErrorDomain, code: code.rawValue)
        extensionContext.cancelRequest(withError: error)
    }
}
