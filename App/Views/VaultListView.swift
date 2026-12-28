import AuthenticationServices
import SwiftUI
import UniformTypeIdentifiers

struct VaultListView: View {
    @Bindable var viewModel: VaultViewModel
    @Environment(\.credentialExportManager) private var credentialExportManager

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var showingInfoSheet = false
    @State private var showingSettingsSheet = false
    @State private var showingAddSheet = false
    @State private var showingFileImporter = false
    @State private var exportArtifact: ExportArtifact?
    @State private var showingFileExporter = false
    @State private var shareItem: ShareURLItem?

    private var useCompactStack: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var showFilterBar: Bool {
        viewModel.passkeyCount > 0 && viewModel.passwordCount > 0
    }

    var body: some View {
        Group {
            if useCompactStack {
                NavigationStack {
                    listBody(isCompact: true)
                        .navigationDestination(for: UUID.self) { itemID in
                            if let item = viewModel.database.items.first(where: { $0.id == itemID }) {
                                ItemDetailView(item: item, viewModel: viewModel)
                            }
                        }
                }
            } else {
                NavigationSplitView {
                    listBody(isCompact: false)
                } detail: {
                    if let item = viewModel.selectedItem {
                        ItemDetailView(item: item, viewModel: viewModel)
                            .id(item.id)
                    } else if viewModel.database.items.isEmpty {
                        emptyStateView
                    } else {
                        VStack(spacing: 14) {
                            DocumentMarkView(size: 56)
                            Text("Select a passkey or password")
                                .font(.headline)
                            Text("Inspect WebAuthn metadata, copy private keys, or save as a file.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(JAFTheme.surfaceBackground)
                    }
                }
            }
        }
        .sheet(isPresented: $showingInfoSheet) {
            HowPasskeysWorkView()
        }
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsView(
                viewModel: viewModel,
                onRequestVaultExport: { format in
                    showingSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        triggerDirectExport(item: nil, format: format)
                    }
                },
                onRequestJSONImport: {
                    showingSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingFileImporter = true
                    }
                }
            )
        }
        .sheet(isPresented: $showingAddSheet) {
            AddCredentialSheet(viewModel: viewModel)
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    viewModel.importJSONFile(from: url)
                }
            case .failure(let error):
                viewModel.errorBannerMessage = error.localizedDescription
            }
        }
        .fileExporter(
            isPresented: $showingFileExporter,
            document: exportArtifact.map { CredentialFileDocument(data: $0.data) },
            contentType: exportArtifact?.contentType ?? .json,
            defaultFilename: exportArtifact?.filename ?? "just-a-file.json"
        ) { result in
            switch result {
            case .success:
                viewModel.showToast("Saved \(exportArtifact?.filename ?? "file").")
            case .failure(let error):
                viewModel.errorBannerMessage = error.localizedDescription
            }
        }
        #if os(iOS)
        .sheet(item: $shareItem) { item in
            ActivityShareSheet(url: item.url) { completed in
                if completed {
                    viewModel.showToast("Exported \(item.url.lastPathComponent).")
                }
            }
            .presentationDetents([.medium, .large])
        }
        #endif
    }

    @ViewBuilder
    private func listBody(isCompact: Bool) -> some View {
        Group {
            if viewModel.database.items.isEmpty {
                emptyStateView
            } else {
                populatedList(isCompact: isCompact)
            }
        }
        .navigationTitle("Just a File")
        .toolbar {
            toolbarContent
        }
    }

    @ViewBuilder
    private func populatedList(isCompact: Bool) -> some View {
        if isCompact {
            List {
                if viewModel.classicVaultMode {
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: "eye.slash")
                                .foregroundStyle(.secondary)
                            Text("Classic Vault Mode is on. You are safe from your own keys—just as the FIDO Alliance intended.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Turn Off") {
                                viewModel.classicVaultMode = false
                            }
                            .font(.footnote.weight(.semibold))
                        }
                    }
                }

                if showFilterBar {
                    Section {
                        EmptyView()
                    } header: {
                        Picker("Filter", selection: $viewModel.selectedFilter) {
                            Text("Passkeys (\(viewModel.passkeyCount))").tag(VaultFilter.passkeys)
                            Text("Passwords (\(viewModel.passwordCount))").tag(VaultFilter.passwords)
                            Text("All (\(viewModel.database.items.count))").tag(VaultFilter.all)
                        }
                        .pickerStyle(.segmented)
                        .textCase(nil)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    }
                }

                Section {
                    ForEach(viewModel.filteredItems) { item in
                        NavigationLink(value: item.id) {
                            VaultItemRow(item: item, classicVaultMode: viewModel.classicVaultMode)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                viewModel.deleteItem(id: item.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            if item.hasPasskey && !viewModel.classicVaultMode {
                                Button {
                                    triggerDirectExport(item: item, format: .cxfJSON)
                                } label: {
                                    Label("Export", systemImage: "square.and.arrow.up")
                                }
                                .tint(Color.accentColor)
                            }
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
            .searchable(text: $viewModel.searchText, prompt: "Search")
        } else {
            VStack(spacing: 0) {
                if showFilterBar {
                    Picker("Filter", selection: $viewModel.selectedFilter) {
                        Text("Passkeys (\(viewModel.passkeyCount))").tag(VaultFilter.passkeys)
                        Text("Passwords (\(viewModel.passwordCount))").tag(VaultFilter.passwords)
                        Text("All (\(viewModel.database.items.count))").tag(VaultFilter.all)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }

                List(selection: $viewModel.selectedItemID) {
                    ForEach(viewModel.filteredItems) { item in
                        NavigationLink(value: item.id) {
                            VaultItemRow(item: item, classicVaultMode: viewModel.classicVaultMode)
                        }
                        .tag(item.id)
                    }
                    .onDelete { offsets in
                        viewModel.deleteItems(at: offsets)
                    }
                }
                #if os(macOS)
                .listStyle(.sidebar)
                #else
                .listStyle(.insetGrouped)
                #endif
                .searchable(text: $viewModel.searchText, prompt: "Search")
            }
        }
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Spacer()

            DocumentMarkView(size: 80)

            VStack(spacing: 10) {
                Text("No credentials yet.")
                    .font(.title3.weight(.semibold))
                    .italic()

                Text("Open your current password manager, tap **Export Data to Another App**, and select **Just a File** to complete the mandatory ceremonial handoff.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            Button {
                viewModel.generateTestPasskey()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.body.weight(.semibold))
                    Text("Generate Test Passkey")
                        .font(.body.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: 260)
                .frame(height: 50)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(JAFPressButtonStyle())

            Spacer()

            Text("Offline · AES-256-GCM · Zero Networking")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(JAFTheme.surfaceBackground.ignoresSafeArea())
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showingInfoSheet = true
            } label: {
                Image(systemName: "questionmark.circle")
            }
            .accessibilityLabel("How Your Passkeys Actually Work")
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            if !viewModel.database.items.isEmpty && !viewModel.classicVaultMode {
                Menu {
                    Button("Standard FIDO CXF (.json)") {
                        triggerDirectExport(item: nil, format: .cxfJSON)
                    }
                    Button("Vault-Compatible JSON (.json)") {
                        triggerDirectExport(item: nil, format: .vaultCompatibleJSON)
                    }
                    if viewModel.passkeyCount > 0 {
                        Button("PKCS#8 Private Keys (.pem)") {
                            triggerDirectExport(item: nil, format: .pkcs8PEM)
                        }
                    }
                    Divider()
                    Button {
                        Task {
                            await viewModel.exportViaCXP(
                                items: viewModel.database.items,
                                exportManager: credentialExportManager
                            )
                        }
                    } label: {
                        Label("Transfer to Another App (CXP)", systemImage: "arrow.left.arrow.right")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Export")
            }

            Menu {
                Button {
                    viewModel.generateTestPasskey()
                } label: {
                    Label("Generate Test Passkey", systemImage: "key.fill")
                }

                Button {
                    showingAddSheet = true
                } label: {
                    Label("New Credential…", systemImage: "plus.rectangle.on.rectangle")
                }

                Divider()

                Button {
                    showingFileImporter = true
                } label: {
                    Label("Import .json File…", systemImage: "square.and.arrow.down")
                }
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Add")

            Button {
                showingSettingsSheet = true
            } label: {
                Image(systemName: "gearshape")
            }
            .accessibilityLabel("Settings")
        }
        #else
        if !viewModel.database.items.isEmpty && !viewModel.classicVaultMode {
            ToolbarItem(placement: .automatic) {
                Menu {
                    Button("Standard FIDO CXF (.json)") {
                        triggerDirectExport(item: nil, format: .cxfJSON)
                    }
                    Button("Vault-Compatible JSON (.json)") {
                        triggerDirectExport(item: nil, format: .vaultCompatibleJSON)
                    }
                    if viewModel.passkeyCount > 0 {
                        Button("PKCS#8 Private Keys (.pem)") {
                            triggerDirectExport(item: nil, format: .pkcs8PEM)
                        }
                    }
                    Divider()
                    Button("Transfer to Another App (CXP)") {
                        Task {
                            await viewModel.exportViaCXP(
                                items: viewModel.database.items,
                                exportManager: credentialExportManager
                            )
                        }
                    }
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
            }
        }

        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Generate Test Passkey") {
                    viewModel.generateTestPasskey()
                }
                Button("New Credential…") {
                    showingAddSheet = true
                }
                Divider()
                Button("Import .json File…") {
                    showingFileImporter = true
                }
            } label: {
                Label("Add", systemImage: "plus")
            }
        }

        ToolbarItem(placement: .automatic) {
            Button {
                showingInfoSheet = true
            } label: {
                Label("How Your Passkeys Actually Work", systemImage: "questionmark.circle")
            }
        }

        ToolbarItem(placement: .automatic) {
            Button {
                showingSettingsSheet = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
        }
        #endif
    }

    private func triggerDirectExport(item: VaultItem?, format: CredentialExportFormat) {
        do {
            let artifact = try viewModel.makeExportArtifact(for: item, format: format)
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

private struct VaultItemRow: View {
    let item: VaultItem
    let classicVaultMode: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(item.hasPasskey ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.10))
                    .frame(width: 34, height: 34)
                Image(systemName: item.hasPasskey ? "person.badge.key.fill" : "key.horizontal.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(item.hasPasskey ? Color.accentColor : .secondary)
            }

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

            Spacer(minLength: 8)

            if let passkey = item.passkey, !classicVaultMode {
                let curve = PKCS8Inspector.inspect(pkcs8DER: passkey.privateKeyPKCS8).algorithm.keyCurveName
                Text(curve)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.10), in: Capsule())
            }
        }
        .padding(.vertical, 3)
    }
}
