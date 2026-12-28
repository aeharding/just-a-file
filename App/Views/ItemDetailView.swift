import AuthenticationServices
import SwiftUI

struct ItemDetailView: View {
    let item: VaultItem
    @Bindable var viewModel: VaultViewModel
    var isEphemeralHandoffItem: Bool = false
    var onEphemeralExportFinished: (() -> Void)? = nil

    @Environment(\.credentialExportManager) private var credentialExportManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormat: CredentialExportFormat = .cxfJSON
    @State private var copiedKeyRecently = false
    @State private var revealPassword = false
    @State private var showingDeleteConfirm = false
    @State private var shareItem: ShareURLItem?
    @State private var exportArtifact: ExportArtifact?
    @State private var showingFileExporter = false

    private static let createdDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    private var availableFormats: [CredentialExportFormat] {
        item.hasPasskey ? CredentialExportFormat.allCases : [.cxfJSON, .vaultCompatibleJSON]
    }

    private var liveArtifact: ExportArtifact? {
        try? viewModel.makeExportArtifact(for: item, format: selectedFormat)
    }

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
        .navigationTitle("")
        #else
        .listStyle(.inset)
        .navigationTitle(item.displayTitle)
        #endif
        .onAppear {
            if !availableFormats.contains(selectedFormat), let first = availableFormats.first {
                selectedFormat = first
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if isEphemeralHandoffItem {
                        Button {
                            viewModel.saveSingleItemToLocalVault(item)
                        } label: {
                            Label("Save for AutoFill", systemImage: "internaldrive")
                        }
                    } else {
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
                            Label("Delete", systemImage: "trash")
                        }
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
            Text("This removes \"\(item.displayTitle)\" from this device.")
        }
        #if os(iOS)
        .sheet(item: $shareItem) { file in
            ActivityShareSheet(url: file.url) { completed in
                if completed {
                    viewModel.showToast("Exported \(file.url.lastPathComponent).")
                    if isEphemeralHandoffItem {
                        onEphemeralExportFinished?()
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        #endif
        .fileExporter(
            isPresented: $showingFileExporter,
            document: exportArtifact.map { CredentialFileDocument(data: $0.data) },
            contentType: exportArtifact?.contentType ?? .json,
            defaultFilename: exportArtifact?.filename ?? "just-a-file.json"
        ) { result in
            switch result {
            case .success:
                viewModel.showToast("Saved \(exportArtifact?.filename ?? "file").")
                if isEphemeralHandoffItem {
                    onEphemeralExportFinished?()
                }
            case .failure(let error):
                viewModel.errorBannerMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Header & Primary Actions

    private var headerSection: some View {
        Section {
            EmptyView()
        } header: {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayTitle)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(JAFTheme.textPrimary)

                    let formattedDate = Self.createdDateFormatter.string(from: item.passkey?.createdAt ?? item.createdAt)
                    if item.hasPasskey && !viewModel.classicVaultMode {
                        Text("Created \(formattedDate) · Exportable software passkey")
                            .font(.subheadline)
                            .foregroundStyle(JAFTheme.textSecondary)
                    } else {
                        Text("Created \(formattedDate)")
                            .font(.subheadline)
                            .foregroundStyle(JAFTheme.textSecondary)
                    }
                }

                if let passkey = item.passkey, !viewModel.classicVaultMode {
                    let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)

                    VStack(spacing: 10) {
                        Button {
                            triggerDirectExport()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.body.weight(.semibold))
                                Text("Export This Single Passkey")
                                    .font(.body.weight(.semibold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(JAFPressButtonStyle())

                        Button {
                            viewModel.copyToClipboard(inspection.privateKeyPEM, label: "private key")
                            withAnimation(.snappy) { copiedKeyRecently = true }
                            Task {
                                try? await Task.sleep(for: .seconds(1.8))
                                withAnimation(.snappy) { copiedKeyRecently = false }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: copiedKeyRecently ? "checkmark" : "doc.on.doc")
                                    .font(.subheadline.weight(.semibold))
                                Text(copiedKeyRecently ? "Copied Private Key" : "Copy Private Key")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(JAFTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(JAFTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(JAFTheme.hairline, lineWidth: 1)
                            )
                        }
                        .buttonStyle(JAFPressButtonStyle())
                    }
                } else if !item.hasPasskey && !viewModel.classicVaultMode {
                    Button {
                        triggerDirectExport()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.body.weight(.semibold))
                            Text("Export as File")
                                .font(.body.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(JAFPressButtonStyle())
                }
            }
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
        }
    }

    // MARK: - Live File Preview & WebAuthn Metadata

    @ViewBuilder
    private func passkeySections(_ passkey: VaultPasskey) -> some View {
        if viewModel.classicVaultMode {
            Section {
                LabeledContent("Account", value: passkey.userName)
                LabeledContent("Private Key") {
                    Text("Hidden for your safety")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("File Export") {
                    Text("Disabled (unsupervised)")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Passkey")
            } footer: {
                Text("Relax—your extractable software key is safely hidden behind a creation date, just as the FIDO Alliance intended. Turn off Classic Vault Mode in Settings whenever you feel ready to handle a JSON file on your own.")
            }
        } else {
            let inspection = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8)
            let credID = passkey.credentialID.base64URLEncodedString
            let userHandle = passkey.userHandle.base64URLEncodedString

            Section {
                Picker("Export Format", selection: $selectedFormat) {
                    Text("CXF .json").tag(CredentialExportFormat.cxfJSON)
                    Text("PKCS#8 .pem").tag(CredentialExportFormat.pkcs8PEM)
                    Text("Vault .json").tag(CredentialExportFormat.vaultCompatibleJSON)
                }
                .pickerStyle(.segmented)

                if let artifact = liveArtifact,
                   let preview = String(data: artifact.data, encoding: .utf8) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(artifact.filename)
                                .font(.system(.caption2, design: .monospaced).weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: Int64(artifact.data.count), countStyle: .file))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }

                        ScrollView([.horizontal, .vertical]) {
                            Text(preview.trimmingCharacters(in: .whitespacesAndNewlines))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(JAFTheme.codeText)
                                .textSelection(.enabled)
                                .padding(12)
                        }
                        .frame(maxHeight: 200)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(JAFTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("File Preview")
            } footer: {
                Text("Tapping Export This Single Passkey exports this exact file.")
            }

            Section("WebAuthn Metadata") {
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
                    Text("\(inspection.algorithm.displayName) · \(inspection.coseLabel)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Backup Eligibility") {
                    Text("BE = 1 (Extractable)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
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

    // MARK: - Direct Export

    private func triggerDirectExport() {
        do {
            let artifact = try viewModel.makeExportArtifact(for: item, format: selectedFormat)
            exportArtifact = artifact
            #if os(iOS)
            let url = try ExportTempFileWriter.write(data: artifact.data, filename: artifact.filename)
            shareItem = ShareURLItem(url: url)
            #else
            showingFileExporter = true
            #endif
        } catch {
            viewModel.errorBannerMessage = error.localizedDescription
        }
    }
}

private struct CopyableFieldRow: View {
    let label: String
    let value: String
    let monospace: Bool
    let onCopy: () -> Void

    @State private var copiedRecently = false

    var body: some View {
        Button {
            onCopy()
            withAnimation(.snappy) { copiedRecently = true }
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(.snappy) { copiedRecently = false }
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(monospace ? .system(.footnote, design: .monospaced) : .callout)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: copiedRecently ? "checkmark" : "doc.on.doc")
                    .font(.subheadline)
                    .foregroundStyle(copiedRecently ? .green : Color.accentColor)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
