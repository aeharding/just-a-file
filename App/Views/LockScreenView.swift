import AuthenticationServices
import SwiftUI

struct LockScreenView: View {
    @Bindable var viewModel: VaultViewModel
    @Environment(\.credentialImportManager) private var credentialImportManager

    private var authAvailability: AuthenticationAvailability {
        BiometricGate.currentAvailability()
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            VStack(spacing: 16) {
                DocumentMarkView(size: 84)

                VStack(spacing: 4) {
                    Text("Just a File")
                        .font(.title.weight(.bold))

                    Text("Offline Passkey Vault & Export")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if viewModel.pendingImportToken != nil {
                Label("Credential handoff ready after unlock", systemImage: "arrow.down.doc.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(JAFTheme.cardBackground, in: Capsule())
                    .overlay(Capsule().stroke(JAFTheme.hairline, lineWidth: 1))
            }

            Button {
                Task {
                    await viewModel.unlock(using: credentialImportManager)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: authAvailability.symbolName)
                        .font(.body.weight(.semibold))
                    Text("Unlock with \(authAvailability.label)")
                        .font(.body.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: 260)
                .frame(height: 50)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(JAFPressButtonStyle())
            .disabled(viewModel.isAuthenticating)

            Spacer()

            Text("AES-256-GCM · Local Only · Zero Networking")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(JAFTheme.surfaceBackground.ignoresSafeArea())
        .task {
            if !viewModel.isUnlocked {
                await viewModel.unlock(using: credentialImportManager)
            }
        }
    }
}
