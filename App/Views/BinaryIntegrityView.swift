import SwiftUI

struct BinaryIntegrityView: View {
    var onTrusted: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var isAuditing = true
    @State private var auditCycle = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    if isAuditing {
                        VStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.large)
                                .frame(width: 72, height: 72)
                            Text("Checking Vibes…")
                                .font(.title2.weight(.bold))
                            Text("Consulting pinky promise and verifying absolutely nothing.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .transition(.opacity)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 72, weight: .regular))
                                .foregroundStyle(.green)
                                .accessibilityLabel("Verified Seal")

                            Text("Verified*")
                                .font(.title.weight(.bold))

                            Text("*By us. Strictly on the honor system.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }
                }
                .frame(minHeight: 148)
                .padding(.top, 4)
                .animation(.easeInOut(duration: 0.22), value: isAuditing)

                VStack(spacing: 0) {
                    Button {
                        openURL(AppConfiguration.sourceRepositoryURL)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("Source Code")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 8)
                            HStack(spacing: 4) {
                                Text("Public on GitHub")
                                    .font(.subheadline.weight(.medium))
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(Color.accentColor)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider()
                    AuditRow(label: "Protocol", value: "Trust Me, Bro v1.0")
                    Divider()
                    AuditRow(label: "Store Binary", value: "Encrypted / Unverifiable")
                    Divider()
                    AuditRow(label: "Proof", value: "None (just vibes)")
                    Divider()
                    AuditRow(label: "Guarantee", value: "Pinky Promise")
                }
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(isAuditing ? 0.45 : 1.0)
                .animation(.easeOut(duration: 0.2), value: isAuditing)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Store-distributed binaries are encrypted and re-signed after upload, so nobody—not even this app—can independently prove the build on your device matches the public source code.")
                    Text("Every other \"open-source\" password manager on your phone has the exact same problem. They just don't put a screen in Settings admitting it.")
                    Text("Pinky promise this matches main. If you prefer math over promises, read the Swift source and compile it yourself in Xcode.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    onTrusted?()
                    dismiss()
                } label: {
                    Text("I Trust You, Bro")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(JAFPressButtonStyle())
                .disabled(isAuditing)
                .opacity(isAuditing ? 0.55 : 1.0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Verify Binary Integrity")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Re-Audit") {
                    isAuditing = true
                    auditCycle += 1
                }
                .disabled(isAuditing)
            }
        }
        .task(id: auditCycle) {
            try? await Task.sleep(for: .milliseconds(750))
            withAnimation(.easeInOut(duration: 0.22)) {
                isAuditing = false
            }
        }
    }
}

private struct AuditRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
