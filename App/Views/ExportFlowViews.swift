import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
#endif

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
            let url = try ExportTempFileWriter.write(data: item.data, filename: item.filename)
            return SentTransferredFile(url)
        }
    }
}

private enum ExportTempFileWriter {
    static func write(data: Data, filename: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JustAFileExports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(filename)
        try data.write(to: url, options: [.atomic])
        return url
    }
}

private enum ExportDeliveryAction {
    case saveToFiles
    case shareSheet
}

struct ExportOptionsSheet: View {
    /// When `nil`, exports the entire vault; otherwise exports the single credential item.
    let targetItem: VaultItem?
    @Bindable var viewModel: VaultViewModel

    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormat: CredentialExportFormat = .cxfJSON
    @State private var pendingAction: ExportDeliveryAction?
    @State private var showingSupervisionAlert = false
    @State private var approvedArtifact: ExportArtifact?
    @State private var showingFileExporter = false
    @State private var shareFileURL: URL?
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
                    Text("Format")
                } footer: {
                    if let targetItem {
                        Text("Exporting: \(targetItem.displayTitle)")
                    } else {
                        Text("Exporting \(viewModel.passkeyCount) passkey(s) and \(viewModel.passwordCount) password(s).")
                    }
                }

                Section("Destination") {
                    Button {
                        pendingAction = .saveToFiles
                        showingSupervisionAlert = true
                    } label: {
                        Label("Save to Files…", systemImage: "folder.badge.plus")
                            .fontWeight(.semibold)
                    }

                    #if os(iOS)
                    Button {
                        pendingAction = .shareSheet
                        showingSupervisionAlert = true
                    } label: {
                        Label("Share File…", systemImage: "square.and.arrow.up")
                    }
                    #else
                    if let artifact = try? viewModel.makeExportArtifact(for: targetItem, format: selectedFormat) {
                        ShareLink(
                            item: ShareableCredentialFile(data: artifact.data, filename: artifact.filename),
                            preview: SharePreview(artifact.filename, image: Image(systemName: "doc.text"))
                        ) {
                            Label("Share File…", systemImage: "square.and.arrow.up")
                        }
                    }
                    #endif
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
            .navigationTitle(targetItem == nil ? "Export Vault" : "Export Passkey")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                if !availableFormats.contains(selectedFormat), let first = availableFormats.first {
                    selectedFormat = first
                }
            }
            .alert("Proceed Without Supervision?", isPresented: $showingSupervisionAlert) {
                Button("Take Me Back to Safety", role: .cancel) {
                    pendingAction = nil
                }
                Button("Give Me My File") {
                    executeApprovedExport()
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
                    viewModel.showToast("Saved \(approvedArtifact?.filename ?? "file").")
                    dismiss()
                case .failure(let error):
                    localError = error.localizedDescription
                }
            }
            #if os(iOS)
            .sheet(item: Binding(
                get: { shareFileURL.map(ShareURLItem.init) },
                set: { if $0 == nil { shareFileURL = nil } }
            )) { item in
                ActivityShareSheet(url: item.url) { completed in
                    if completed {
                        viewModel.showToast("Shared \(item.url.lastPathComponent).")
                        dismiss()
                    }
                }
                .presentationDetents([.medium, .large])
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 380)
        #endif
    }

    private func executeApprovedExport() {
        localError = nil
        let action = pendingAction ?? .saveToFiles
        pendingAction = nil
        do {
            let artifact = try viewModel.makeExportArtifact(for: targetItem, format: selectedFormat)
            approvedArtifact = artifact
            switch action {
            case .saveToFiles:
                showingFileExporter = true
            case .shareSheet:
                shareFileURL = try ExportTempFileWriter.write(data: artifact.data, filename: artifact.filename)
            }
        } catch {
            localError = error.localizedDescription
        }
    }
}

#if os(iOS)
private struct ShareURLItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onComplete: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            onComplete(completed)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
