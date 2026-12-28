import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: VaultViewModel
    let onRequestVaultExport: () -> Void
    let onRequestJSONImport: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.credentialExportManager) private var credentialExportManager

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Classic Vault Mode", isOn: $viewModel.classicVaultMode)
                } header: {
                    Text("Display")
                } footer: {
                    Text("Hides your private keys, disables single-item export, and displays only a creation date so you feel right at home.")
                }

                Section {
                    Picker("Auto-Lock Vault", selection: $viewModel.autoLockTimeout) {
                        ForEach(AutoLockTimeout.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }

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

                    Button {
                        dismiss()
                        viewModel.lock()
                    } label: {
                        Label("Lock Vault Now", systemImage: "lock.fill")
                    }
                } header: {
                    Text("Security & AutoFill")
                } footer: {
                    Text("Enable Just a File under System Settings → AutoFill & Passwords to sign in with saved passkeys and passwords.")
                }

                Section {
                    Button {
                        onRequestVaultExport()
                    } label: {
                        Label("Export Whole Vault to File…", systemImage: "square.and.arrow.up")
                    }
                    .disabled(viewModel.database.items.isEmpty)

                    Button {
                        Task {
                            await viewModel.exportViaCXP(
                                items: viewModel.database.items,
                                exportManager: credentialExportManager
                            )
                        }
                    } label: {
                        Label("Transfer Vault to Another App (CXP)…", systemImage: "arrow.left.arrow.right")
                    }
                    .disabled(viewModel.database.items.isEmpty)

                    Button {
                        onRequestJSONImport()
                    } label: {
                        Label("Import JSON File…", systemImage: "square.and.arrow.down")
                    }

                    Button {
                        viewModel.generateTestPasskey()
                        dismiss()
                    } label: {
                        Label("Generate Test Passkey", systemImage: "key.fill")
                    }
                } header: {
                    Text("Credential Exchange & Files")
                }

                Section {
                    NavigationLink {
                        BinaryIntegrityView()
                    } label: {
                        Label("Verify Binary Integrity", systemImage: "checkmark.seal")
                    }

                    NavigationLink {
                        HowPasskeysWorkView(embeddedInNavigationStack: true)
                    } label: {
                        Label("How Your Passkeys Actually Work", systemImage: "questionmark.circle")
                    }
                } header: {
                    Text("Transparency")
                }

                Section {
                    LabeledContent("Encryption", value: "AES-256-GCM (Local)")
                    LabeledContent("Network Access", value: "None (Zero Networking)")
                    LabeledContent("Cloud Sync", value: "Disabled (Offline Only)")
                    LabeledContent("Version", value: appVersionString)
                } header: {
                    Text("Vault Architecture")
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
            .task {
                await viewModel.refreshAutoFillStatus()
            }
        }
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
