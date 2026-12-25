import SwiftUI

struct AddCredentialSheet: View {
    enum EntryKind: String, CaseIterable, Identifiable {
        case passkey = "Passkey"
        case password = "Password"
        var id: String { rawValue }
    }

    @Bindable var viewModel: VaultViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var kind: EntryKind = .passkey
    @State private var title = ""
    @State private var domain = ""
    @State private var username = ""
    @State private var displayName = ""
    @State private var passwordValue = ""
    @State private var notes = ""
    @State private var useEd25519 = false
    @State private var validationError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Credential Type", selection: $kind) {
                        ForEach(EntryKind.allCases) { entry in
                            Text(entry.rawValue).tag(entry)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Account Details") {
                    TextField("Title (e.g. Personal Account)", text: $title)
                    TextField(kind == .passkey ? "Relying Party (e.g. demo.example)" : "Website / Domain (e.g. demo.example)", text: $domain)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif
                    TextField("Username or Email", text: $username)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif

                    if kind == .passkey {
                        TextField("Display Name (optional)", text: $displayName)
                        Toggle("Use Ed25519 (EdDSA) instead of P-256 (ES256)", isOn: $useEd25519)
                    } else {
                        HStack {
                            SecureField("Password", text: $passwordValue)
                            Button("Generate") {
                                passwordValue = generateStrongPassword()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                Section("Notes") {
                    TextField("Optional notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }

                if let validationError {
                    Section {
                        Text(validationError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(kind == .passkey ? "Generate Passkey" : "New Password")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveItem() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
    }

    private func saveItem() {
        validationError = nil
        let cleanDomain = normalizeDomain(domain)
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = cleanTitle.isEmpty ? (cleanDomain.isEmpty ? cleanUser : cleanDomain) : cleanTitle

        guard !cleanDomain.isEmpty else {
            validationError = "Please enter a domain or relying party identifier."
            return
        }
        guard !cleanUser.isEmpty else {
            validationError = "Please enter a username."
            return
        }

        do {
            let now = Date()
            let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let item: VaultItem
            switch kind {
            case .passkey:
                let passkey = try WebAuthnEngine.generatePasskey(
                    relyingPartyIdentifier: cleanDomain,
                    userName: cleanUser,
                    userDisplayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                    useEd25519: useEd25519
                )
                item = VaultItem(
                    title: resolvedTitle,
                    subtitle: cleanUser,
                    createdAt: now,
                    modifiedAt: now,
                    urls: ["https://\(cleanDomain)"],
                    passkey: passkey,
                    notes: cleanNotes.isEmpty ? nil : cleanNotes
                )
            case .password:
                guard !passwordValue.isEmpty else {
                    validationError = "Please enter or generate a password."
                    return
                }
                item = VaultItem(
                    title: resolvedTitle,
                    subtitle: cleanUser,
                    createdAt: now,
                    modifiedAt: now,
                    urls: ["https://\(cleanDomain)"],
                    password: VaultPassword(username: cleanUser, password: passwordValue),
                    notes: cleanNotes.isEmpty ? nil : cleanNotes
                )
            }

            try viewModel.addItem(item)
            viewModel.selectedItemID = item.id
            dismiss()
        } catch {
            validationError = error.localizedDescription
        }
    }

    private func normalizeDomain(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let host = url.host(percentEncoded: false), !host.isEmpty {
            return host.lowercased()
        }
        if let url = URL(string: "https://\(trimmed)"), let host = url.host(percentEncoded: false), !host.isEmpty {
            return host.lowercased()
        }
        return trimmed.lowercased()
    }

    private func generateStrongPassword(length: Int = 24) -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%^&*-_")
        guard let random = try? WebAuthnEngine.randomBytes(count: length) else {
            return UUID().uuidString.replacingOccurrences(of: "-", with: "")
        }
        return String(random.map { alphabet[Int($0) % alphabet.count] })
    }
}
