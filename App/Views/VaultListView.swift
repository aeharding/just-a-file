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
            if let banner = viewModel.importBannerText {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(banner)
                        .font(.footnote.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        viewModel.importBannerText = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.green.opacity(0.10))
            }

            if viewModel.classicVaultMode {
                HStack(spacing: 8) {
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

            if showFilterBar {
                Picker("Filter", selection: $viewModel.selectedFilter) {
                    Text("Passkeys (\(viewModel.passkeyCount))").tag(VaultFilter.passkeys)
                    Text("Passwords (\(viewModel.passwordCount))").tag(VaultFilter.passwords)
                    Text("All (\(viewModel.database.items.count))").tag(VaultFilter.all)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            if isCompact {
                List {
                    ForEach(viewModel.filteredItems) { item in
                        NavigationLink(value: item.id) {
                            VaultItemRow(item: item)
                        }
                    }
                    .onDelete { offsets in
                        viewModel.deleteItems(at: offsets)
                    }
                }
                #if os(iOS)
                .listStyle(.insetGrouped)
                #endif
                .searchable(text: $viewModel.searchText, prompt: "Search")
            } else {
                List(selection: $viewModel.selectedItemID) {
                    ForEach(viewModel.filteredItems) { item in
                        NavigationLink(value: item.id) {
                            VaultItemRow(item: item)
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

    private var emptyStateView: some View {
        VStack(spacing: 22) {
            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "doc.text")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.secondary)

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
                Label("Generate Test Passkey", systemImage: "key.fill")
                    .fontWeight(.semibold)
                    .frame(maxWidth: 250)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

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

        if !viewModel.database.items.isEmpty && !viewModel.classicVaultMode {
            ToolbarItem(placement: .bottomBar) {
                HStack {
                    Text(bottomBarSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        showingVaultExportSheet = true
                    } label: {
                        Label("Export Vault", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        #else
        if !viewModel.database.items.isEmpty && !viewModel.classicVaultMode {
            ToolbarItem(placement: .automatic) {
                Button {
                    showingVaultExportSheet = true
                } label: {
                    Label("Export Vault", systemImage: "square.and.arrow.up")
                }
            }
        }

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
                    Label("New Credential…", systemImage: "plus.rectangle.on.rectangle")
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

    private var bottomBarSummary: String {
        let count = viewModel.filteredItems.count
        switch viewModel.selectedFilter {
        case .passkeys:
            return count == 1 ? "1 Passkey" : "\(count) Passkeys"
        case .passwords:
            return count == 1 ? "1 Password" : "\(count) Passwords"
        case .all:
            return count == 1 ? "1 Item" : "\(count) Items"
        }
    }
}

private struct VaultItemRow: View {
    let item: VaultItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.hasPasskey ? "person.badge.key.fill" : "key.horizontal.fill")
                .font(.body)
                .foregroundStyle(item.hasPasskey ? Color.accentColor : .secondary)
                .frame(width: 24)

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
        }
        .padding(.vertical, 2)
    }
}
