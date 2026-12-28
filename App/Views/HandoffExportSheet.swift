import SwiftUI

struct PendingHandoff: Identifiable, Sendable {
    let id = UUID()
    let items: [VaultItem]
    let sourceLabel: String

    var passkeyItems: [VaultItem] {
        items
            .filter(\.hasPasskey)
            .sorted { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
    }

    var passkeyCount: Int { items.filter(\.hasPasskey).count }
    var passwordCount: Int { items.filter(\.hasPassword).count }

    var summaryHeadline: String {
        if passkeyCount > 0 && passwordCount > 0 {
            return "\(passkeyCount) \(passkeyCount == 1 ? "Passkey" : "Passkeys") · \(passwordCount) \(passwordCount == 1 ? "Password" : "Passwords")"
        } else if passkeyCount > 0 {
            return passkeyCount == 1 ? "1 Passkey Ready" : "\(passkeyCount) Passkeys Ready"
        } else {
            return passwordCount == 1 ? "1 Password Ready" : "\(passwordCount) Passwords Ready"
        }
    }
}

struct HandoffExportSheet: View {
    let handoff: PendingHandoff
    @Bindable var viewModel: VaultViewModel

    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormat: CredentialExportFormat = .cxfJSON
    @State private var keepForAutoFill = false
    @State private var shareItem: ShareURLItem?
    @State private var exportArtifact: ExportArtifact?
    @State private var showingFileExporter = false
    @State private var localError: String?

    private var availableFormats: [CredentialExportFormat] {
        handoff.passkeyCount > 0 ? CredentialExportFormat.allCases : [.cxfJSON, .vaultCompatibleJSON]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                List {
                    Section {
                        HStack(spacing: 14) {
                            DocumentMarkView(size: 52)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(handoff.summaryHeadline)
                                    .font(.headline)
                                Text("Choose a format below to save or share.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section("File Format") {
                        ForEach(availableFormats) { format in
                            Button {
                                selectedFormat = format
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(format.title)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(format.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if selectedFormat == format {
                                        Image(systemName: "checkmark")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !handoff.passkeyItems.isEmpty {
                        Section {
                            if handoff.passkeyItems.count == 1, let onlyPasskey = handoff.passkeyItems.first {
                                NavigationLink {
                                    ItemDetailView(
                                        item: onlyPasskey,
                                        viewModel: viewModel,
                                        isEphemeralHandoffItem: true,
                                        onEphemeralExportFinished: handoff.items.count == 1 ? { dismissHandoff() } : nil
                                    )
                                } label: {
                                    Label("Inspect Passkey", systemImage: "person.badge.key")
                                }
                            } else {
                                NavigationLink {
                                    HandoffSinglePasskeyPicker(
                                        passkeys: handoff.passkeyItems,
                                        viewModel: viewModel
                                    )
                                } label: {
                                    Label(
                                        "Export One Passkey (\(handoff.passkeyCount))",
                                        systemImage: "person.badge.key"
                                    )
                                }
                            }
                        }
                    }

                    Section {
                        Toggle("Also save for AutoFill", isOn: $keepForAutoFill.animation(.snappy))

                        if keepForAutoFill {
                            Button {
                                if viewModel.saveHandoffToLocalVault(handoff) {
                                    dismissHandoff()
                                }
                            } label: {
                                Text("Save for AutoFill Only")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }
                        }
                    } footer: {
                        Text(
                            keepForAutoFill
                                ? "Saves an encrypted copy on this device for AutoFill."
                                : "Nothing is stored in this app unless you turn this on."
                        )
                    }

                    if let localError {
                        Section {
                            Text(localError)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                }
                #if os(iOS)
                .listStyle(.insetGrouped)
                #endif

                VStack(spacing: 0) {
                    Divider()
                    Button {
                        triggerDirectExport()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.body.weight(.semibold))
                            Text(keepForAutoFill ? "Export File & Save Copy" : "Save / Share File")
                                .font(.body.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(JAFPressButtonStyle())
                    .padding(16)
                }
                .background(.bar)
            }
            .navigationTitle("Save as File")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismissHandoff()
                    }
                }
            }
            .onAppear {
                if !availableFormats.contains(selectedFormat), let first = availableFormats.first {
                    selectedFormat = first
                }
            }
            #if os(iOS)
            .sheet(item: $shareItem) { item in
                ActivityShareSheet(url: item.url) { completed in
                    if completed {
                        finishSuccessfulExport(filename: item.url.lastPathComponent)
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
                    finishSuccessfulExport(filename: exportArtifact?.filename ?? "file")
                case .failure(let error):
                    localError = error.localizedDescription
                }
            }
        }
        .jafToast(viewModel.toastMessage)
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 460)
        #endif
    }

    private func triggerDirectExport() {
        localError = nil
        do {
            let tempDB = VaultDatabase(items: handoff.items)
            let artifact = try ExportFormatter.exportWholeVault(database: tempDB, format: selectedFormat)
            exportArtifact = artifact
            #if os(iOS)
            let url = try ExportTempFileWriter.write(data: artifact.data, filename: artifact.filename)
            shareItem = ShareURLItem(url: url)
            #else
            showingFileExporter = true
            #endif
        } catch {
            localError = error.localizedDescription
        }
    }

    private func finishSuccessfulExport(filename: String) {
        if keepForAutoFill {
            let saved = viewModel.saveHandoffToLocalVault(handoff, showConfirmationToast: false)
            if saved {
                viewModel.showToast("Exported \(filename) and saved for AutoFill.")
            } else {
                viewModel.showToast("Exported \(filename).")
            }
        } else {
            viewModel.showToast("Exported \(filename).")
        }
        dismissHandoff()
    }

    private func dismissHandoff() {
        viewModel.clearPendingHandoff()
        dismiss()
    }
}

private struct HandoffSinglePasskeyPicker: View {
    let passkeys: [VaultItem]
    @Bindable var viewModel: VaultViewModel

    @State private var searchText = ""

    private var filtered: [VaultItem] {
        passkeys.filter { $0.matches(searchText: searchText) }
    }

    var body: some View {
        List(filtered) { item in
            NavigationLink {
                ItemDetailView(
                    item: item,
                    viewModel: viewModel,
                    isEphemeralHandoffItem: true
                )
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.badge.key.fill")
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.displayTitle)
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                        if !item.displayAccountLabel.isEmpty {
                            Text(item.displayAccountLabel)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if let passkey = item.passkey, !viewModel.classicVaultMode {
                        let curve = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8).algorithm.keyCurveName
                        Text(curve)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "Search passkeys")
        .navigationTitle("Pick a Passkey")
    }
}
