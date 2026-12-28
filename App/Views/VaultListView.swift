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
    @State private var showingVaultExportSheet = false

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
                        ContentUnavailableView(
                            "Select a Credential",
                            systemImage: "doc.plaintext",
                            description: Text("Choose a passkey or password to inspect or export.")
                        )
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
                onRequestVaultExport: {
                    showingSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showingVaultExportSheet = true
                    }
                },
                onRequestJSONImport: {
                    showingSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showingFileImporter = true
                    }
                }
            )
        }
        .sheet(isPresented: $showingAddSheet) {
            AddCredentialSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showingVaultExportSheet) {
            ExportOptionsSheet(targetItem: nil, viewModel: viewModel)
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
        VStack(spacing: 0) {
            if showFilterBar {
                Picker("Filter", selection: $viewModel.selectedFilter) {
                    ForEach(VaultFilter.allCases) { filter in
                        Text(filterLabel(filter)).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            if viewModel.classicVaultMode {
                HStack(spacing: 6) {
                    Image(systemName: "eye.slash")
                        .font(.caption)
                    Text("Classic Vault Mode is on")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Button("Turn Off") {
                        viewModel.classicVaultMode = false
                    }
                    .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.08))
            }

            if isCompact {
                List {
                    Section {
                        ForEach(viewModel.filteredItems) { item in
                            NavigationLink(value: item.id) {
                                VaultItemRow(item: item)
                            }
                        }
                        .onDelete { offsets in
                            viewModel.deleteItems(at: offsets)
                        }
                    } header: {
                        Text(vaultCountHeader)
                    }

                    if !viewModel.classicVaultMode {
                        Section {
                            Button {
                                showingVaultExportSheet = true
                            } label: {
                                Label("Export Whole Vault to File…", systemImage: "square.and.arrow.up")
                            }

                            Button {
                                Task {
                                    await viewModel.exportViaCXP(
                                        items: viewModel.database.items,
                                        exportManager: credentialExportManager
                                    )
                                }
                            } label: {
                                Label("Transfer Vault to Another App…", systemImage: "arrow.left.arrow.right")
                            }
                        }
                    }
                }
                #if os(iOS)
                .listStyle(.insetGrouped)
                #endif
                .searchable(text: $viewModel.searchText, prompt: "Search passkeys and passwords")
            } else {
                List(selection: $viewModel.selectedItemID) {
                    Section {
                        ForEach(viewModel.filteredItems) { item in
                            NavigationLink(value: item.id) {
                                VaultItemRow(item: item)
                            }
                            .tag(item.id)
                        }
                        .onDelete { offsets in
                            viewModel.deleteItems(at: offsets)
                        }
                    } header: {
                        Text(vaultCountHeader)
                    }
                }
                #if os(macOS)
                .listStyle(.sidebar)
                #else
                .listStyle(.insetGrouped)
                #endif
                .searchable(text: $viewModel.searchText, prompt: "Search vault")
                .safeAreaInset(edge: .bottom) {
                    if !viewModel.classicVaultMode {
                        HStack {
                            Button {
                                showingVaultExportSheet = true
                            } label: {
                                Label("Export Vault…", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(12)
                        .background(.bar)
                    }
                }
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 14) {
                Image(systemName: "doc.text")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(.secondary)

                Text("No credentials yet.")
                    .font(.title3.weight(.semibold))
                    .italic()

                Text("Open your current password manager, tap **Export Data to Another App**, and select **Just a File** to complete the mandatory ceremonial handoff.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
            }

            VStack(spacing: 14) {
                Button {
                    viewModel.generateTestPasskey()
                } label: {
                    Label("Generate Test Passkey", systemImage: "key.fill")
                        .fontWeight(.semibold)
                        .frame(maxWidth: 260)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                HStack(spacing: 16) {
                    Button("Import .json File") {
                        showingFileImporter = true
                    }
                    Text("·")
                        .foregroundStyle(.quaternary)
                    Button("Add Manually") {
                        showingAddSheet = true
                    }
                }
                .font(.subheadline)
            }

            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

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
            Menu {
                Button {
                    viewModel.generateTestPasskey()
                } label: {
                    Label("Generate Test Passkey", systemImage: "key.fill")
                }

                Button {
                    showingAddSheet = true
                } label: {
                    Label("New Password or Passkey…", systemImage: "plus.rectangle.on.rectangle")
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
            .accessibilityLabel("Add Credential")

            Button {
                showingSettingsSheet = true
            } label: {
                Image(systemName: "gearshape")
            }
            .accessibilityLabel("Settings")
        }
        #else
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button {
                    viewModel.generateTestPasskey()
                } label: {
                    Label("Generate Test Passkey", systemImage: "key.fill")
                }

                Button {
                    showingAddSheet = true
                } label: {
                    Label("New Password or Passkey…", systemImage: "plus.rectangle.on.rectangle")
                }

                Divider()

                Button {
                    showingFileImporter = true
                } label: {
                    Label("Import .json File…", systemImage: "square.and.arrow.down")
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

    private var vaultCountHeader: String {
        let count = viewModel.filteredItems.count
        return count == 1 ? "1 Credential" : "\(count) Credentials"
    }

    private func filterLabel(_ filter: VaultFilter) -> String {
        switch filter {
        case .all: return "All (\(viewModel.database.items.count))"
        case .passkeys: return "Passkeys (\(viewModel.passkeyCount))"
        case .passwords: return "Passwords (\(viewModel.passwordCount))"
        }
    }
}

private struct VaultItemRow: View {
    let item: VaultItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.hasPasskey ? "person.badge.key.fill" : "key.horizontal.fill")
                .font(.body.weight(.medium))
                .foregroundStyle(item.hasPasskey ? Color.accentColor : .secondary)
                .frame(width: 28, height: 28)
                .background(
                    (item.hasPasskey ? Color.accentColor : Color.secondary).opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if !item.displayAccountLabel.isEmpty {
                        Text(item.displayAccountLabel)
                            .lineLimit(1)
                    }
                    if item.hasPasskey && item.hasPassword {
                        Text("· Passkey & Password")
                    } else if item.hasPasskey {
                        Text("· Passkey")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
