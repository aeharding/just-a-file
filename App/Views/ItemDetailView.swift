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

            if let notes = item.notes, !notes.isEmpty {
                Section("Notes") {
                    Text(notes)
                        .font(.callout)
                        .textSelection(.enabled)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .listStyle(.inset)
        #endif
        .navigationTitle(item.displayTitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if !viewModel.classicVaultMode {
                        Button {
                            Task {
                                await viewModel.exportViaCXP(items: [item], exportManager: credentialExportManager)
                            }
                        } label: {
                            Label("Transfer to Another App (CXP)", systemImage: "arrow.left.arrow.right")
                        }
                        Divider()
                    }
                    Button(role: .destructive) {
                        showingDeleteConfirm = true
                    } label: {
                        Label("Delete Credential", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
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
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \"\(item.displayTitle)\" from your local vault.")
        }
        .sheet(isPresented: $showingExportSheet) {
            ExportOptionsSheet(targetItem: item, viewModel: viewModel)
        }
    }

    // MARK: - Header & Primary Actions

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayTitle)
                        .font(.title2.weight(.bold))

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

                if let passkey = item.passkey, !viewModel.classicVaultMode {
                    let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)

                    VStack(spacing: 10) {
                        Button {
                            showingExportSheet = true
                        } label: {
                            Label("Export This Single Passkey", systemImage: "square.and.arrow.up")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        Button {
                            viewModel.copyToClipboard(inspection.privateKeyPEM, label: "private key")
                        } label: {
                            Label("Copy Private Key", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                    }
                } else if !item.hasPasskey && !viewModel.classicVaultMode {
                    Button {
                        showingExportSheet = true
                    } label: {
                        Label("Export to File…", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .padding(.vertical, 6)
        }
    }

    // MARK: - Passkey Metadata & Raw Private Key

    @ViewBuilder
    private func passkeySections(_ passkey: VaultPasskey) -> some View {
        if viewModel.classicVaultMode {
            Section {
                LabeledContent("Account", value: passkey.userName)
            } header: {
                Text("Passkey")
            } footer: {
                Text("Private key material and single-item export are hidden because Classic Vault Mode is enabled in Settings.")
            }
        } else {
            let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)
            let credID = passkey.credentialID.base64URLEncodedString
            let userHandle = passkey.userHandle.base64URLEncodedString

            Section("Passkey Metadata") {
                CopyableFieldRow(label: "Relying Party (rpId)", value: passkey.relyingPartyIdentifier, monospace: true) {
                    viewModel.copyToClipboard(passkey.relyingPartyIdentifier, label: "rpId")
                }

                CopyableFieldRow(label: "Username", value: passkey.userName, monospace: false) {
                    viewModel.copyToClipboard(passkey.userName, label: "username")
                }

                CopyableFieldRow(label: "Credential ID", value: credID, monospace: true) {
                    viewModel.copyToClipboard(credID, label: "credentialId")
                }

                CopyableFieldRow(label: "User Handle", value: userHandle, monospace: true) {
                    viewModel.copyToClipboard(userHandle, label: "userHandle")
                }

                LabeledContent("Algorithm") {
                    Text("\(inspection.algorithm.displayName)")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("Encoding", selection: $showPrivateKeyBase64URL) {
                    Text("PEM").tag(false)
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
                    .padding(.vertical, 2)
            } header: {
                Text("Private Key (PKCS#8)")
            } footer: {
                Text("BE = 1 (extractable software key). Tap any row above to copy.")
            }
        }
    }

    // MARK: - Password Section

    private func passwordSection(_ password: VaultPassword) -> some View {
        Section("Password") {
            CopyableFieldRow(label: "Username", value: password.username, monospace: false) {
                viewModel.copyToClipboard(password.username, label: "username")
            }

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Password")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(revealPassword ? password.password : String(repeating: "•", count: max(8, min(password.password.count, 16))))
                        .font(.system(.callout, design: .monospaced))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.copyToClipboard(password.password, label: "password")
                }

                Spacer()

                Button(revealPassword ? "Hide" : "Show") {
                    revealPassword.toggle()
                }
                .font(.caption)
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.vertical, 2)
        }
    }
}

private struct CopyableFieldRow: View {
    let label: String
    let value: String
    let monospace: Bool
    let onCopy: () -> Void

    var body: some View {
        Button(action: onCopy) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(alignment: .top, spacing: 8) {
                    Text(value)
                        .font(monospace ? .system(.footnote, design: .monospaced) : .callout)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
