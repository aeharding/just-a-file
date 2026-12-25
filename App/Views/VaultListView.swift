import AuthenticationServices
import SwiftUI
import UniformTypeIdentifiers

struct VaultListView: View {
    @Bindable var viewModel: VaultViewModel
    @Environment(\.credentialExportManager) private var credentialExportManager

    @State private var showingInfoSheet = false
    @State private var showingSettingsSheet = false
    @State private var showingAddSheet = false
    @State private var showingFileImporter = false
    @State private var showingVaultExportSheet = false

    var body: some View {
        NavigationSplitView {
            sidebarContent
                .navigationTitle("Just a File")
                .searchable(text: $viewModel.searchText, prompt: "Filter by domain, user, or title")
                .toolbar {
                    toolbarContent
                }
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
                    description: Text("Choose a passkey or password from your local vault to inspect or export.")
                )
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
    private var sidebarContent: some View {
        if viewModel.database.items.isEmpty {
            emptyStateView
        } else {
            VStack(spacing: 0) {
                Picker("Filter", selection: $viewModel.selectedFilter) {
                    ForEach(VaultFilter.allCases) { filter in
                        Text(filterLabel(filter)).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                if viewModel.classicVaultMode {
                    HStack(spacing: 6) {
                        Image(systemName: "eye.slash")
                            .font(.caption)
                        Text("Classic Vault Mode is active")
                            .font(.caption.weight(.medium))
                        Spacer()
                        Button("Settings") {
                            showingSettingsSheet = true
                        }
                        .font(.caption)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.secondary.opacity(0.08))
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
                #if os(iOS)
                .listStyle(.insetGrouped)
                #else
                .listStyle(.sidebar)
                #endif
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "doc.badge.gearshape")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.secondary)

            VStack(spacing: 10) {
                Text("No credentials yet.")
                    .font(.title3.weight(.semibold))
                    .italic()

                Text("Open your current password manager, tap **Export Data to Another App**, and select **Just a File** to complete the mandatory ceremonial handoff.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            VStack(spacing: 10) {
                Button {
                    viewModel.generateTestPasskey()
                } label: {
                    Label("Generate Test Passkey", systemImage: "key.fill")
                        .frame(minWidth: 230)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                HStack(spacing: 12) {
                    Button {
                        showingFileImporter = true
                    } label: {
                        Label("Import JSON File", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showingAddSheet = true
                    } label: {
                        Label("Add Manually", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.top, 4)

            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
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
                    Label("Import JSON File…", systemImage: "square.and.arrow.down")
                }

                if !viewModel.database.items.isEmpty {
                    Divider()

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
            } label: {
                Label("Add or Exchange", systemImage: "plus")
            }
        }

        ToolbarItem(placement: .automatic) {
            Button {
                showingInfoSheet = true
            } label: {
                Label("How Your Passkeys Actually Work", systemImage: "questionmark.circle")
            }
            .help("How Your Passkeys Actually Work")
        }

        ToolbarItem(placement: .automatic) {
            Button {
                showingSettingsSheet = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings")
        }

        ToolbarItem(placement: .automatic) {
            Button {
                viewModel.lock()
            } label: {
                Label("Lock Vault", systemImage: "lock.fill")
            }
            .help("Lock Vault")
        }
    }

    private func filterLabel(_ filter: VaultFilter) -> String {
        switch filter {
        case .all:
            return "All (\(viewModel.database.items.count))"
        case .passkeys:
            return "Passkeys (\(viewModel.passkeyCount))"
        case .passwords:
            return "Passwords (\(viewModel.passwordCount))"
        }
    }
}

private struct VaultItemRow: View {
    let item: VaultItem
    let classicVaultMode: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.hasPasskey ? "person.badge.key.fill" : "key.horizontal.fill")
                .font(.title3)
                .foregroundStyle(item.hasPasskey ? Color.accentColor : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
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

            HStack(spacing: 4) {
                if item.hasPasskey {
                    Text("Passkey")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                }
                if item.hasPassword {
                    Text("Password")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.14), in: Capsule())
                }
            }
        }
        .padding(.vertical, 2)
    }
}
