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
    let targetItem: VaultItem?
    @Bindable var viewModel: VaultViewModel

    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormat: CredentialExportFormat = .cxfJSON
    @State private var pendingAction: ExportDeliveryAction?
    @State private var showingSupervisionAlert = false
    @State private var approvedArtifact: ExportArtifact?
    @State private var showingFileExporter = false
    @State private var shareItem: ShareURLItem?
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
            VStack(spacing: 0) {
                List {
                    Section {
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
                    } header: {
                        Text("Choose Format")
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

                HStack(spacing: 12) {
                    Button {
                        pendingAction = .saveToFiles
                        showingSupervisionAlert = true
                    } label: {
                        Label("Save to Files", systemImage: "folder")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    #if os(iOS)
                    Button {
                        pendingAction = .shareSheet
                        showingSupervisionAlert = true
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    #else
                    if let artifact = try? viewModel.makeExportArtifact(for: targetItem, format: selectedFormat) {
                        ShareLink(
                            item: ShareableCredentialFile(data: artifact.data, filename: artifact.filename),
                            preview: SharePreview(artifact.filename, image: Image(systemName: "doc.text"))
                        ) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                    #endif
                }
                .padding(16)
                .background(.bar)
            }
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
                    Text("You are about to export a single credential to your own filesystem.")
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
            .sheet(item: $shareItem) { item in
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
        #if os(iOS)
        .presentationDetents([.medium])
        #else
        .frame(minWidth: 440, minHeight: 340)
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
                let url = try ExportTempFileWriter.write(data: artifact.data, filename: artifact.filename)
                shareItem = ShareURLItem(url: url)
            }
        } catch {
            localError = error.localizedDescription
        }
    }
}

private struct ShareURLItem: Identifiable {
    let id = UUID()
    let url: URL
}

#if os(iOS)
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
