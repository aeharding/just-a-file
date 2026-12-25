import AuthenticationServices
import SwiftUI

struct LockScreenView: View {
    @Bindable var viewModel: VaultViewModel
    @Environment(\.credentialImportManager) private var credentialImportManager

    private var authAvailability: AuthenticationAvailability {
        BiometricGate.currentAvailability()
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.secondary.opacity(0.12))
                        .frame(width: 88, height: 88)
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 38, weight: .regular))
                        .foregroundStyle(.primary)
                }

                Text("Just a File")
                    .font(.largeTitle.weight(.bold))

                Text("Offline Passkey Vault & Export")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if viewModel.pendingImportToken != nil {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.doc.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("Incoming Credential Exchange handoff waiting for unlock.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button {
                Task {
                    await viewModel.unlock(using: credentialImportManager)
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: authAvailability.symbolName)
                    Text("Unlock with \(authAvailability.label)")
                        .fontWeight(.semibold)
                }
                .frame(minWidth: 230)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.isAuthenticating)

            VStack(spacing: 4) {
                Text("Encrypted locally with AES-256-GCM.")
                Text("Zero networking. Zero cloud sync. Zero accounts.")
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)

            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            if !viewModel.isUnlocked {
                await viewModel.unlock(using: credentialImportManager)
            }
        }
    }
}
