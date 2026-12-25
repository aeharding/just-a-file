import AuthenticationServices
import SwiftUI

struct ExtensionRootView: View {
    let mode: ExtensionFlowMode
    let onSelectPasskey: (VaultItem, Data) -> Void
    let onSelectPassword: (VaultPassword) -> Void
    let onRegisterPasskey: (ASPasskeyCredentialRequest) -> Void
    let onCancel: () -> Void
    let onFail: (ASExtensionError.Code) -> Void

    @State private var isUnlocked = false
    @State private var isAuthenticating = false
    @State private var items: [VaultItem] = []
    @State private var searchText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if !isUnlocked {
                    unlockPromptView
                } else {
                    unlockedContent
                }
            }
            .navigationTitle("Just a File")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
        }
        .task {
            await authenticateAndLoad()
        }
    }

    private var unlockPromptView: some View {
        VStack(spacing: 18) {
            Spacer()

            Image(systemName: BiometricGate.currentAvailability().symbolName)
                .font(.system(size: 42))
                .foregroundStyle(Color.accentColor)

            Text("Unlock Local Vault")
                .font(.headline)

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button("Authenticate") {
                Task { await authenticateAndLoad() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isAuthenticating)

            Spacer()
        }
        .padding()
    }

    @ViewBuilder
    private var unlockedContent: some View {
        switch mode {
        case .authenticateAndFulfill:
            VStack(spacing: 12) {
                ProgressView()
                Text("Completing credential request…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding()

        case .registerPasskey(let request):
            passkeyRegistrationView(request)

        case .pickCredential(let serviceIdentifiers, let passkeyParams):
            credentialPickerList(serviceIdentifiers: serviceIdentifiers, passkeyParams: passkeyParams)
        }
    }

    private func passkeyRegistrationView(_ request: ASPasskeyCredentialRequest) -> some View {
        let identity = request.credentialIdentity as? ASPasskeyCredentialIdentity
        let rpId = identity?.relyingPartyIdentifier ?? "Unknown Relying Party"
        let userName = identity?.userName ?? "Account"

        return VStack(spacing: 20) {
            Spacer()

            Image(systemName: "person.badge.key.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            VStack(spacing: 6) {
                Text("Create Passkey")
                    .font(.title3.weight(.bold))
                Text("Save a new extractable P-256 passkey in your local Just a File vault.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 0) {
                HStack {
                    Text("Relying Party")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(rpId)
                        .font(.system(.callout, design: .monospaced))
                }
                .padding()
                Divider()
                HStack {
                    Text("Account")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(userName)
                        .font(.callout)
                }
                .padding()
            }
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button {
                onRegisterPasskey(request)
            } label: {
                Text("Save Passkey")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Spacer()
        }
        .padding(24)
    }

    private func credentialPickerList(
        serviceIdentifiers: [ASCredentialServiceIdentifier],
        passkeyParams: ASPasskeyCredentialRequestParameters?
    ) -> some View {
        let domains = serviceIdentifiers.compactMap { identifier -> String? in
            if identifier.type == .domain {
                return identifier.identifier.lowercased()
            }
            return URL(string: identifier.identifier)?.host(percentEncoded: false)?.lowercased()
        }
        let targetRP = passkeyParams?.relyingPartyIdentifier.lowercased()
        let allowedIDs = Set(passkeyParams?.allowedCredentials ?? [])

        let matchingPasskeys: [VaultItem] = {
            guard passkeyParams != nil else { return [] }
            return items.filter { item in
                guard let pk = item.passkey else { return false }
                let rpMatches = targetRP.map { matchesDomain(pk.relyingPartyIdentifier.lowercased(), against: $0) } ?? true
                let allowMatches = allowedIDs.isEmpty || allowedIDs.contains(pk.credentialID)
                let searchMatches = item.matches(searchText: searchText)
                return rpMatches && allowMatches && searchMatches
            }
        }()

        let matchingPasswords = items.filter { item in
            guard item.hasPassword else { return false }
            guard item.matches(searchText: searchText) else { return false }
            if domains.isEmpty { return true }
            guard let itemDomain = item.primaryDomain?.lowercased() else { return false }
            return domains.contains { matchesDomain(itemDomain, against: $0) }
        }

        let otherPasswords = items.filter { item in
            guard item.hasPassword else { return false }
            guard item.matches(searchText: searchText) else { return false }
            return !matchingPasswords.contains(where: { $0.id == item.id })
        }

        return List {
            if let passkeyParams, !matchingPasskeys.isEmpty {
                Section("Passkeys") {
                    ForEach(matchingPasskeys) { item in
                        Button {
                            onSelectPasskey(item, passkeyParams.clientDataHash)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "person.badge.key.fill")
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.displayTitle)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(item.passkey?.userName ?? item.displayAccountLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }

            if !matchingPasswords.isEmpty {
                Section("Matching Passwords") {
                    ForEach(matchingPasswords) { item in
                        if let pw = item.password {
                            Button {
                                onSelectPassword(pw)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "key.horizontal.fill")
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.displayTitle)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(pw.username)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if !otherPasswords.isEmpty {
                Section("All Passwords") {
                    ForEach(otherPasswords) { item in
                        if let pw = item.password {
                            Button {
                                onSelectPassword(pw)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "key.horizontal.fill")
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.displayTitle)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(pw.username)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if matchingPasskeys.isEmpty && matchingPasswords.isEmpty && otherPasswords.isEmpty {
                ContentUnavailableView(
                    "No Matching Credentials",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Import credentials or generate a passkey in Just a File to use AutoFill.")
                )
            }
        }
        .searchable(text: $searchText, prompt: "Search vault")
    }

    // MARK: - Auth & Fulfillment

    private func authenticateAndLoad() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        do {
            let ok = try await BiometricGate.authenticate(
                reason: "Authenticate to access your Just a File credentials."
            )
            guard ok else {
                onCancel()
                return
            }

            let store = try EncryptedVaultStore()
            let database = try store.load()
            items = database.items
            isUnlocked = true

            if case .authenticateAndFulfill(let request) = mode {
                fulfillDirectRequest(request, items: database.items)
            }
        } catch {
            if let nsError = error as NSError?, nsError.code == -2 {
                onCancel()
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func fulfillDirectRequest(_ request: any ASCredentialRequest, items: [VaultItem]) {
        if let passkeyRequest = request as? ASPasskeyCredentialRequest,
           let identity = passkeyRequest.credentialIdentity as? ASPasskeyCredentialIdentity {
            let match = items.first { item in
                if let recID = identity.recordIdentifier, item.id.uuidString == recID {
                    return item.passkey != nil
                }
                guard let pk = item.passkey else { return false }
                return pk.relyingPartyIdentifier.caseInsensitiveCompare(identity.relyingPartyIdentifier) == .orderedSame
                    && pk.credentialID == identity.credentialID
            }
            if let match {
                onSelectPasskey(match, passkeyRequest.clientDataHash)
            } else {
                onFail(.credentialIdentityNotFound)
            }
            return
        }

        if let passwordRequest = request as? ASPasswordCredentialRequest,
           let identity = passwordRequest.credentialIdentity as? ASPasswordCredentialIdentity {
            let match = items.first { item in
                if let recID = identity.recordIdentifier, item.id.uuidString == recID {
                    return item.password != nil
                }
                guard let pw = item.password else { return false }
                let domainMatch = item.primaryDomain.map {
                    matchesDomain($0.lowercased(), against: identity.serviceIdentifier.identifier.lowercased())
                } ?? false
                return domainMatch && pw.username.caseInsensitiveCompare(identity.user) == .orderedSame
            }
            if let pw = match?.password {
                onSelectPassword(pw)
            } else {
                onFail(.credentialIdentityNotFound)
            }
            return
        }

        onFail(.failed)
    }

    private func matchesDomain(_ candidate: String, against target: String) -> Bool {
        if candidate == target { return true }
        return candidate.hasSuffix(".\(target)") || target.hasSuffix(".\(candidate)")
    }
}
