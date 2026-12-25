import AuthenticationServices
import SwiftUI

struct ItemDetailView: View {
    let item: VaultItem
    @Bindable var viewModel: VaultViewModel

    @Environment(\.credentialExportManager) private var credentialExportManager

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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerCard

                if let passkey = item.passkey {
                    passkeySection(passkey)
                }

                if let password = item.password {
                    passwordSection(password)
                }

                if !item.urls.isEmpty || (item.notes?.isEmpty == false) {
                    additionalMetadataSection
                }

                if !viewModel.classicVaultMode {
                    transferSection
                }
            }
            .padding(20)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle(item.displayTitle)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    showingDeleteConfirm = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .confirmationDialog(
            "Delete Credential?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Permanently", role: .destructive) {
                viewModel.deleteItem(id: item.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \"\(item.displayTitle)\" from your local encrypted vault. Because there is no cloud sync, deleted items cannot be recovered unless you exported a file.")
        }
        .sheet(isPresented: $showingExportSheet) {
            ExportOptionsSheet(targetItem: item, viewModel: viewModel)
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: item.hasPasskey ? "person.badge.key.fill" : "key.horizontal.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.displayTitle)
                        .font(.title2.weight(.bold))

                    let formattedDate = Self.createdDateFormatter.string(from: item.passkey?.createdAt ?? item.createdAt)
                    if item.hasPasskey {
                        if viewModel.classicVaultMode {
                            Text("Created \(formattedDate)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Created \(formattedDate) (and, shockingly, the rest of the key below)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Created \(formattedDate)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Passkey Section

    @ViewBuilder
    private func passkeySection(_ passkey: VaultPasskey) -> some View {
        let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)

        if viewModel.classicVaultMode {
            VStack(alignment: .leading, spacing: 10) {
                Label("Passkey", systemImage: "person.badge.key.fill")
                    .font(.headline)

                MetadataRow(
                    label: "Account",
                    value: passkey.userName,
                    isMonospace: false,
                    onCopy: nil
                )

                Text("Private key material, WebAuthn identifiers, and single-item export are hidden because Classic Vault Mode is enabled in Settings.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Button {
                        viewModel.copyToClipboard(inspection.privateKeyPEM, label: "PKCS#8 private key (PEM)")
                    } label: {
                        Label("Copy Private Key", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button {
                        showingExportSheet = true
                    } label: {
                        Label("Export This Single Passkey", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("WebAuthn Passkey Metadata")
                        .font(.headline)

                    MetadataRow(
                        label: "Relying Party (rpId)",
                        value: passkey.relyingPartyIdentifier,
                        isMonospace: true,
                        onCopy: { viewModel.copyToClipboard(passkey.relyingPartyIdentifier, label: "rpId") }
                    )

                    Divider()

                    MetadataRow(
                        label: "Username",
                        value: passkey.userName,
                        isMonospace: false,
                        onCopy: { viewModel.copyToClipboard(passkey.userName, label: "username") }
                    )

                    if !passkey.userDisplayName.isEmpty && passkey.userDisplayName != passkey.userName {
                        Divider()
                        MetadataRow(
                            label: "User Display Name",
                            value: passkey.userDisplayName,
                            isMonospace: false,
                            onCopy: { viewModel.copyToClipboard(passkey.userDisplayName, label: "display name") }
                        )
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Credential ID")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(showCredentialIDHex ? "Show Base64URL" : "Show Hex") {
                                showCredentialIDHex.toggle()
                            }
                            .font(.caption)
                        }
                        let credValue = showCredentialIDHex
                            ? passkey.credentialID.lowercaseHexString
                            : passkey.credentialID.base64URLEncodedString
                        MetadataRow(
                            label: nil,
                            value: credValue,
                            isMonospace: true,
                            onCopy: { viewModel.copyToClipboard(credValue, label: "credentialId") }
                        )
                    }

                    Divider()

                    let userHandleBase64 = passkey.userHandle.base64URLEncodedString
                    let utf8Preview = printableUTF8(from: passkey.userHandle)
                    MetadataRow(
                        label: utf8Preview.map { "User Handle (UTF-8: \($0))" } ?? "User Handle (Base64URL)",
                        value: userHandleBase64,
                        isMonospace: true,
                        onCopy: { viewModel.copyToClipboard(userHandleBase64, label: "userHandle") }
                    )

                    Divider()

                    MetadataRow(
                        label: "Algorithm / Curve",
                        value: "\(inspection.algorithm.displayName) · \(inspection.coseLabel)",
                        isMonospace: true,
                        onCopy: { viewModel.copyToClipboard(inspection.algorithm.displayName, label: "algorithm") }
                    )

                    Divider()

                    MetadataRow(
                        label: "Backup Eligibility",
                        value: "BE = 1 (Extractable Software Key · \(inspection.rawKeyByteCount) bytes PKCS#8 DER)",
                        isMonospace: true,
                        onCopy: nil
                    )

                    if let fingerprint = inspection.publicKeyFingerprintSHA256 {
                        Divider()
                        MetadataRow(
                            label: "Public Key Fingerprint (SHA-256)",
                            value: fingerprint,
                            isMonospace: true,
                            onCopy: { viewModel.copyToClipboard(fingerprint, label: "public key fingerprint") }
                        )
                    }
                }
                .padding(16)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Raw Private Key (PKCS#8)")
                            .font(.headline)
                        Spacer()
                        Picker("Encoding", selection: $showPrivateKeyBase64URL) {
                            Text("PEM").tag(false)
                            Text("Base64URL").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 180)
                    }

                    let rawKeyText = showPrivateKeyBase64URL
                        ? inspection.privateKeyBase64URL
                        : inspection.privateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines)

                    Text(rawKeyText)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack {
                        Button {
                            viewModel.copyToClipboard(
                                rawKeyText,
                                label: showPrivateKeyBase64URL ? "raw private key (Base64URL)" : "raw private key (PEM)"
                            )
                        } label: {
                            Label("Copy \(showPrivateKeyBase64URL ? "Base64URL" : "PEM")", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Spacer()

                        Text("Stored encrypted locally with AES-256-GCM")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    // MARK: - Password Section

    private func passwordSection(_ password: VaultPassword) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Password Credential")
                .font(.headline)

            MetadataRow(
                label: "Username",
                value: password.username,
                isMonospace: false,
                onCopy: { viewModel.copyToClipboard(password.username, label: "username") }
            )

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Password")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(revealPassword ? "Hide" : "Reveal") {
                        revealPassword.toggle()
                    }
                    .font(.caption)
                }

                HStack(alignment: .top) {
                    Text(revealPassword ? password.password : String(repeating: "•", count: max(8, min(password.password.count, 20))))
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    Button {
                        viewModel.copyToClipboard(password.password, label: "password")
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                }
            }

            if !item.hasPasskey && !viewModel.classicVaultMode {
                Divider()
                Button {
                    showingExportSheet = true
                } label: {
                    Label("Export This Item to File…", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Additional Metadata

    private var additionalMetadataSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Details")
                .font(.headline)

            if !item.urls.isEmpty {
                MetadataRow(
                    label: item.urls.count == 1 ? "Website" : "Websites",
                    value: item.urls.joined(separator: "\n"),
                    isMonospace: true,
                    onCopy: { viewModel.copyToClipboard(item.urls.joined(separator: "\n"), label: "website URL") }
                )
            }

            if let notes = item.notes, !notes.isEmpty {
                if !item.urls.isEmpty { Divider() }
                MetadataRow(
                    label: "Notes",
                    value: notes,
                    isMonospace: false,
                    onCopy: { viewModel.copyToClipboard(notes, label: "notes") }
                )
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Bidirectional CXP Transfer

    private var transferSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Credential Exchange (CXP)")
                .font(.headline)
            Text("Transfer this credential directly to any CXP-compatible credential manager without writing a file.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                Task {
                    await viewModel.exportViaCXP(items: [item], exportManager: credentialExportManager)
                }
            } label: {
                Label("Transfer to Another App (CXP)", systemImage: "arrow.left.arrow.right")
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

private struct MetadataRow: View {
    let label: String?
    let value: String
    let isMonospace: Bool
    let onCopy: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 10) {
                Text(value)
                    .font(isMonospace ? .system(.callout, design: .monospaced) : .callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let onCopy {
                    Button(action: onCopy) {
                        Image(systemName: "doc.on.doc")
                            .font(.callout)
                    }
                    .buttonStyle(.borderless)
                    .help("Copy")
                }
            }
        }
    }
}
