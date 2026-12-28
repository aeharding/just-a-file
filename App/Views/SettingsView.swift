import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: VaultViewModel
    let onRequestVaultExport: (CredentialExportFormat) -> Void
    let onRequestJSONImport: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.credentialExportManager) private var credentialExportManager

    @State private var showingClearConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $viewModel.classicVaultMode) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Classic Vault Mode")
                            Text("Hides your private keys, disables file export, and shows only a creation date.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink {
                        BinaryIntegrityView {
                            viewModel.showToast("Thank you for your blind faith.")
                        }
                    } label: {
                        HStack {
                            Label("Verify Binary Integrity", systemImage: "checkmark.seal")
                            Spacer()
                            Text("Verified*")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    }
                } header: {
                    Text("Copium")
                } footer: {
                    Text("Everything you need to feel safe, supervised, and right at home.")
                }

                Section {
                    HStack {
                        Text("AutoFill Credential Provider")
                        Spacer()
                        Text(viewModel.isAutoFillEnabled ? "Enabled" : "Not Enabled")
                            .foregroundStyle(viewModel.isAutoFillEnabled ? .green : .secondary)
                    }

                    Button {
                        Task { await viewModel.syncAutoFillNow() }
                    } label: {
                        Label("Sync AutoFill Identities", systemImage: "arrow.triangle.2.circlepath")
                    }

                    Picker("Auto-Lock Local Data", selection: $viewModel.autoLockTimeout) {
                        ForEach(AutoLockTimeout.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }

                    if !viewModel.database.items.isEmpty {
                        Button {
                            dismiss()
                            viewModel.lock()
                        } label: {
                            Label("Lock Now", systemImage: "lock.fill")
                        }

                        Button(role: .destructive) {
                            showingClearConfirm = true
                        } label: {
                            Label("Clear Local Data", systemImage: "trash")
                        }
                    }
                } header: {
                    Text("Local Storage & AutoFill")
                } footer: {
                    Text("Incoming exports are never saved on this device unless you choose to save them for AutoFill.")
                }

                Section {
                    if !viewModel.database.items.isEmpty {
                        Menu {
                            Button("Standard FIDO CXF (.json)") {
                                onRequestVaultExport(.cxfJSON)
                            }
                            Button("Vault-Compatible JSON (.json)") {
                                onRequestVaultExport(.vaultCompatibleJSON)
                            }
                            if viewModel.passkeyCount > 0 {
                                Button("PKCS#8 Private Keys (.pem)") {
                                    onRequestVaultExport(.pkcs8PEM)
                                }
                            }
                        } label: {
                            Label("Export Local Items to File…", systemImage: "square.and.arrow.up")
                        }

                        Button {
                            Task {
                                await viewModel.exportViaCXP(
                                    items: viewModel.database.items,
                                    exportManager: credentialExportManager
                                )
                            }
                        } label: {
                            Label("Transfer to Another App (CXP)…", systemImage: "arrow.left.arrow.right")
                        }
                    }

                    Button {
                        onRequestJSONImport()
                    } label: {
                        Label("Import .json File…", systemImage: "square.and.arrow.down")
                    }

                    Button {
                        viewModel.generateTestPasskey()
                        dismiss()
                    } label: {
                        Label("Generate Test Passkey", systemImage: "key.fill")
                    }
                } header: {
                    Text("Exchange & Testing")
                }

                Section {
                    NavigationLink {
                        HowPasskeysWorkView(embeddedInNavigationStack: true)
                    } label: {
                        Label("How Your Passkeys Actually Work", systemImage: "questionmark.circle")
                    }

                    Button {
                        openURL(AppConfiguration.sourceRepositoryURL)
                    } label: {
                        HStack {
                            Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("GitHub")
                                .foregroundStyle(.secondary)
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }

                    LabeledContent("Encryption", value: "AES-256-GCM (Local)")
                    LabeledContent("Network Access", value: "None (Zero Networking)")
                    LabeledContent("Cloud Sync", value: "Disabled (Offline Only)")
                    LabeledContent("Version", value: appVersionString)
                } header: {
                    Text("Reality")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Clear Local Data?",
                isPresented: $showingClearConfirm,
                titleVisibility: .visible
            ) {
                Button("Clear All Local Items", role: .destructive) {
                    viewModel.clearLocalVault()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes all locally stored passkeys and passwords from this device and clears AutoFill.")
            }
            .task {
                await viewModel.refreshAutoFillStatus()
            }
        }
        .jafToast(viewModel.toastMessage)
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 540)
        #endif
    }

    private var appVersionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
