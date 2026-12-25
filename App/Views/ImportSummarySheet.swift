import SwiftUI

struct ImportSummarySheet: View {
    let summary: VaultImportSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.green)
                    .padding(.top, 12)

                VStack(spacing: 6) {
                    Text("Ceremonial Handoff Complete")
                        .font(.title3.weight(.bold))
                    Text("Source: \(summary.sourceDescription)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 0) {
                    SummaryRow(label: "Passkeys Imported", value: "\(summary.addedPasskeys)")
                    Divider()
                    SummaryRow(label: "Passwords Imported", value: "\(summary.addedPasswords)")
                    if summary.updatedItems > 0 {
                        Divider()
                        SummaryRow(label: "Existing Items Updated", value: "\(summary.updatedItems)")
                    }
                    if summary.skippedDuplicates > 0 {
                        Divider()
                        SummaryRow(label: "Duplicates Skipped", value: "\(summary.skippedDuplicates)")
                    }
                }
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                Text("All imported credentials are stored locally in your AES-256-GCM encrypted vault and ready to inspect, AutoFill, or export as a file.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Text("View Vault")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(24)
            .navigationTitle("Import Summary")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 380)
        #endif
    }
}

private struct SummaryRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced).weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
