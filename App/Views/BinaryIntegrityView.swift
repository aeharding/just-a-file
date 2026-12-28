import SwiftUI

struct BinaryIntegrityView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 76, weight: .regular))
                        .foregroundStyle(.green)
                        .accessibilityLabel("Verified Seal")

                    Text("Binary Integrity Audit")
                        .font(.title2.weight(.bold))
                }
                .padding(.top, 12)

                VStack(spacing: 0) {
                    AuditRow(label: "Source Code:", value: "Public on GitHub")
                    Divider()
                    AuditRow(label: "Attestation Protocol:", value: "Trust Me, Bro (v1.0)")
                    Divider()
                    AuditRow(label: "Installed Store Binary:", value: "Encrypted / Unverifiable")
                    Divider()
                    AuditRow(label: "Independent Proof:", value: "None (just vibes)")
                }
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                Text("Store-distributed binaries are encrypted and re-signed after upload, so you cannot independently prove this build matches the public source code—just like every other \"open-source\" password manager on your phone. Pinky promise this matches main. If you prefer math over promises, read the code and compile it yourself in Xcode.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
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
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Verify Binary Integrity")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

private struct AuditRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .monospaced).weight(.medium))
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}
