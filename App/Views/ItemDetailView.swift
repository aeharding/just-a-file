import AuthenticationServices
import SwiftUI

struct ItemDetailView: View {
    let item: VaultItem
    @Bindable var viewModel: VaultViewModel

    @Environment(\.credentialExportManager) private var credentialExportManager
    @Environment(\.dismiss) private var dismiss

    @State private var showingExportSheet = false
    @State private var showingDeleteConfirm = false
    @State private var revealPassword = false
    @State private var showPrivateKeyBase64URL = false
    @State private var showCredentialIDHex = false

    private static let createdDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    var body: some View {
        List {
            headerSection

            if let passkey = item.passkey {
                passkeySections(passkey)
            }

            if let password = item.password {
                passwordSection(password)
            }

            if !item.urls.isEmpty || (item.notes?.isEmpty == false) {
                detailsSection
            }

            actionsSection
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .listStyle(.inset)
        #endif
        .navigationTitle(item.displayTitle)
        .confirmationDialog(
            "Delete Credential?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Permanently", role: .destructive) {
                viewModel.deleteItem(id: item.id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \"\(item.displayTitle)\" from your local encrypted vault. Because there is no cloud sync, deleted items cannot be recovered unless you exported a file.")
        }
        .sheet(isPresented: $showingExportSheet) {
            ExportOptionsSheet(targetItem: item, viewModel: viewModel)
        }
    }

    // MARK: - Header & Primary Actions

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.displayTitle)
                    .font(.title3.weight(.bold))

                let formattedDate = Self.createdDateFormatter.string(from: item.passkey?.createdAt ?? item.createdAt)
                if item.hasPasskey && !viewModel.classicVaultMode {
                    Text("Created \(formattedDate) (and, shockingly, the rest of the key below)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Created \(formattedDate)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)

            if let passkey = item.passkey, !viewModel.classicVaultMode {
                let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)

                Button {
                    showingExportSheet = true
                } label: {
                    Label("Export This Single Passkey", systemImage: "square.and.arrow.up")
                        .fontWeight(.semibold)
                }

                Button {
                    viewModel.copyToClipboard(inspection.privateKeyPEM, label: "PKCS#8 private key (PEM)")
                } label: {
                    Label("Copy Private Key", systemImage: "doc.on.doc")
                }
            } else if !item.hasPasskey && !viewModel.classicVaultMode {
                Button {
                    showingExportSheet = true
                } label: {
                    Label("Export This Item to File…", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    // MARK: - Passkey Metadata & Raw Key

    @ViewBuilder
    private func passkeySections(_ passkey: VaultPasskey) -> some View {
        if viewModel.classicVaultMode {
            Section {
                LabeledContent("Account", value: passkey.userName)
            } header: {
                Text("Passkey")
            } footer: {
                Text("Private key details and single-item export are hidden because Classic Vault Mode is enabled in Settings.")
            }
        } else {
            let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)
            let credIDText = showCredentialIDHex
                ? passkey.credentialID.lowercaseHexString
                : passkey.credentialID.base64URLEncodedString
            let userHandleText = passkey.userHandle.base64URLEncodedString
            let utf8Handle = printableUTF8(from: passkey.userHandle)

            Section("WebAuthn Passkey") {
                CopyableRow(
                    title: "Relying Party (rpId)",
                    value: passkey.relyingPartyIdentifier,
                    monospace: true
                ) {
                    viewModel.copyToClipboard(passkey.relyingPartyIdentifier, label: "rpId")
                }

                CopyableRow(
                    title: "Username",
                    value: passkey.userName,
                    monospace: false
                ) {
                    viewModel.copyToClipboard(passkey.userName, label: "username")
                }

                if !passkey.userDisplayName.isEmpty && passkey.userDisplayName != passkey.userName {
                    CopyableRow(
                        title: "Display Name",
                        value: passkey.userDisplayName,
                        monospace: false
                    ) {
                        viewModel.copyToClipboard(passkey.userDisplayName, label: "display name")
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Credential ID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(showCredentialIDHex ? "Base64URL" : "Hex") {
                            showCredentialIDHex.toggle()
                        }
                        .font(.caption)
                    }
                    CopyableValueButton(value: credIDText, monospace: true) {
                        viewModel.copyToClipboard(credIDText, label: "credentialId")
                    }
                }
                .padding(.vertical, 2)

                CopyableRow(
                    title: utf8Handle.map { "User Handle (\($0))" } ?? "User Handle",
                    value: userHandleText,
                    monospace: true
                ) {
                    viewModel.copyToClipboard(userHandleText, label: "userHandle")
                }

                CopyableRow(
                    title: "Algorithm / Curve",
                    value: "\(inspection.algorithm.displayName) · \(inspection.coseLabel)",
                    monospace: true
                ) {
                    viewModel.copyToClipboard(inspection.algorithm.displayName, label: "algorithm")
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Backup Eligibility")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("BE = 1 · Extractable Software Key (\(inspection.rawKeyByteCount) B PKCS#8)")
                        .font(.system(.footnote, design: .monospaced))
                }
                .padding(.vertical, 2)

                if let fingerprint = inspection.publicKeyFingerprintSHA256 {
                    CopyableRow(
                        title: "Public Key Fingerprint (SHA-256)",
                        value: fingerprint,
                        monospace: true
                    ) {
                        viewModel.copyToClipboard(fingerprint, label: "public key fingerprint")
                    }
                }
            }

            Section {
                Picker("Format", selection: $showPrivateKeyBase64URL) {
                    Text("PKCS#8 PEM").tag(false)
                    Text("Base64URL").tag(true)
                }
                .pickerStyle(.segmented)

                let rawKeyText = showPrivateKeyBase64URL
                    ? inspection.privateKeyBase64URL
                    : inspection.privateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines)

                Text(rawKeyText)
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } header: {
                Text("Raw Private Key")
            } footer: {
                Text("Tap any field above to copy it. Stored locally using AES-256-GCM.")
            }
        }
    }

    // MARK: - Password Section

    private func passwordSection(_ password: VaultPassword) -> some View {
        Section("Password") {
            CopyableRow(title: "Username", value: password.username, monospace: false) {
                viewModel.copyToClipboard(password.username, label: "username")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Password")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(revealPassword ? "Hide" : "Reveal") {
                        revealPassword.toggle()
                    }
                    .font(.caption)
                }
                CopyableValueButton(
                    value: revealPassword ? password.password : String(repeating: "•", count: max(8, min(password.password.count, 18))),
                    monospace: true
                ) {
                    viewModel.copyToClipboard(password.password, label: "password")
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Details & Actions

    private var detailsSection: some View {
        Section("Details") {
            if !item.urls.isEmpty {
                CopyableRow(
                    title: item.urls.count == 1 ? "Website" : "Websites",
                    value: item.urls.joined(separator: "\n"),
                    monospace: true
                ) {
                    viewModel.copyToClipboard(item.urls.joined(separator: "\n"), label: "website")
                }
            }
            if let notes = item.notes, !notes.isEmpty {
                CopyableRow(title: "Notes", value: notes, monospace: false) {
                    viewModel.copyToClipboard(notes, label: "notes")
                }
            }
        }
    }

    private var actionsSection: some View {
        Section {
            if !viewModel.classicVaultMode {
                Button {
                    Task {
                        await viewModel.exportViaCXP(items: [item], exportManager: credentialExportManager)
                    }
                } label: {
                    Label("Transfer to Another App (CXP)", systemImage: "arrow.left.arrow.right")
                }
            }

            Button(role: .destructive) {
                showingDeleteConfirm = true
            } label: {
                Label("Delete Credential", systemImage: "trash")
            }
        }
    }

    private func printableUTF8(from data: Data) -> String? {
        guard !data.isEmpty,
              let string = String(data: data, encoding: .utf8),
              string.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value <= 0x7E }) else {
            return nil
        }
        return string
    }
}

private struct CopyableRow: View {
    let title: String
    let value: String
    let monospace: Bool
    let onCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            CopyableValueButton(value: value, monospace: monospace, onCopy: onCopy)
        }
        .padding(.vertical, 2)
    }
}

private struct CopyableValueButton: View {
    let value: String
    let monospace: Bool
    let onCopy: () -> Void

    var body: some View {
        Button(action: onCopy) {
            HStack(alignment: .top, spacing: 8) {
                Text(value)
                    .font(monospace ? .system(.footnote, design: .monospaced) : .callout)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "doc.on.doc")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
