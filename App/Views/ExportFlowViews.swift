import SwiftUI
import UniformTypeIdentifiers

struct CredentialFileDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        var types: [UTType] = [.json, .plainText]
        if let pem = UTType(filenameExtension: "pem") {
            types.append(pem)
        }
        return types
    }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ShareableCredentialFile: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { item in
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("JustAFileExports", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(item.filename)
            try item.data.write(to: url, options: [.atomic])
            return SentTransferredFile(url)
        }
    }
}

struct ExportOptionsSheet: View {
    /// When `nil`, exports the entire vault; otherwise exports the single credential item.
    let targetItem: VaultItem?
    @Bindable var viewModel: VaultViewModel

    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormat: CredentialExportFormat = .cxfJSON
    @State private var showingSupervisionAlert = false
    @State private var approvedArtifact: ExportArtifact?
    @State private var showingFileExporter = false
    @State private var localError: String?

    private var availableFormats: [CredentialExportFormat] {
        if let targetItem, !targetItem.hasPasskey {
            return [.cxfJSON, .vaultCompatibleJSON]
        }
        if targetItem == nil, viewModel.passkeyCount == 0 {
            return [.cxfJSON, .vaultCompatibleJSON]
        }
        return CredentialExportFormat.allCases
    }

    private var isSinglePasskey: Bool {
        targetItem?.hasPasskey == true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(availableFormats) { format in
                        Button {
                            selectedFormat = format
                            approvedArtifact = nil
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selectedFormat == format ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selectedFormat == format ? Color.accentColor : .secondary)
                                    .font(.title3)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(format.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(format.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(targetItem == nil ? "Export Whole Vault Format" : "Single-Item Export Format")
                } footer: {
                    if let targetItem {
                        Text("Selected item: \(targetItem.displayTitle).")
                    } else {
                        Text("Includes \(viewModel.passkeyCount) passkey(s) and \(viewModel.passwordCount) password(s).")
                    }
                }

                if let artifact = approvedArtifact {
                    Section {
                        HStack {
                            Label(artifact.filename, systemImage: "doc.text")
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(2)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: Int64(artifact.data.count), countStyle: .file))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            showingFileExporter = true
                        } label: {
                            Label("Save to Files…", systemImage: "folder.badge.plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        ShareLink(
                            item: ShareableCredentialFile(data: artifact.data, filename: artifact.filename),
                            preview: SharePreview(artifact.filename, image: Image(systemName: "doc.text"))
                        ) {
                            Label("Share File…", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        if let utf8 = String(data: artifact.data, encoding: .utf8) {
                            Button {
                                viewModel.copyToClipboard(utf8, label: artifact.filename)
                            } label: {
                                Label("Copy File Contents", systemImage: "doc.on.doc")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    } header: {
                        Text("File Ready")
                    }
                } else {
                    Section {
                        Button {
                            showingSupervisionAlert = true
                        } label: {
                            Label(
                                isSinglePasskey ? "Export This Single Passkey" : "Prepare Export File",
                                systemImage: "square.and.arrow.up"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                if let localError {
                    Section {
                        Text(localError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(targetItem == nil ? "Export Vault" : "Export Credential")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                if !availableFormats.contains(selectedFormat), let first = availableFormats.first {
                    selectedFormat = first
                }
            }
            .alert("Proceed Without Supervision?", isPresented: $showingSupervisionAlert) {
                Button("Take Me Back to Safety", role: .cancel) {}
                Button("Give Me My File") {
                    prepareExportAndSave()
                }
            } message: {
                if isSinglePasskey {
                    Text("You are about to export a single synced passkey to your own filesystem. Rest assured: if this key were actually hardware-bound, you wouldn't be reading this dialog.")
                } else if targetItem != nil {
                    Text("You are about to export a single credential to your own filesystem. Handle the resulting file with the same care you give any backup.")
                } else {
                    Text("You are about to export your local vault to your own filesystem. Rest assured: if these keys were actually hardware-bound, you wouldn't be reading this dialog.")
                }
            }
            .fileExporter(
                isPresented: $showingFileExporter,
                document: approvedArtifact.map { CredentialFileDocument(data: $0.data) },
                contentType: approvedArtifact?.contentType ?? .json,
                defaultFilename: approvedArtifact?.filename ?? "just-a-file.json"
            ) { result in
                switch result {
                case .success:
                    viewModel.showToast("Saved \(approvedArtifact?.filename ?? "file") to disk.")
                    dismiss()
                case .failure(let error):
                    localError = error.localizedDescription
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
    }

    private func prepareExportAndSave() {
        localError = nil
        do {
            let artifact = try viewModel.makeExportArtifact(for: targetItem, format: selectedFormat)
            approvedArtifact = artifact
            showingFileExporter = true
        } catch {
            localError = error.localizedDescription
        }
    }
}
