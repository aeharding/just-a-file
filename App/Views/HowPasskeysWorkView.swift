import SwiftUI

struct HowPasskeysWorkView: View {
    var embeddedInNavigationStack: Bool = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if embeddedInNavigationStack {
            content
        } else {
            NavigationStack {
                content
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { dismiss() }
                        }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 520, minHeight: 540)
            #endif
        }
    }

    private var content: some View {
        ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How Your Passkeys Actually Work")
                            .font(.title2.weight(.bold))
                        Text("A brief technical note on backup-eligible passkeys, hardware keys, and Credential Exchange.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    InfoSectionCard(
                        badge: "BE = 1",
                        badgeColor: .accentColor,
                        title: "Synced Passkeys Are Extractable Software Keys",
                        bodyText: "When a passkey is created with the Backup Eligibility flag set to 1 (BE = 1), its private key is an extractable software key by design—typically an ECDSA P-256 key encoded in standard PKCS#8 format. Biometrics (Face ID, Touch ID, or your device passcode) guard access to the vault itself; they do not trap the private key inside tamper-resistant hardware silicon."
                    )

                    InfoSectionCard(
                        badge: "CXP / CXF",
                        badgeColor: .secondary,
                        title: "What Credential Exchange Transfers",
                        bodyText: "Any CXP-compatible credential manager can request and receive the exact private key bytes for every synced passkey in your vault through the operating system's Credential Exchange Protocol. Just a File receives those same standard CXF records, stores them encrypted locally, and lets you inspect or save them without ceremony."
                    )

                    InfoSectionCard(
                        badge: "BE = 0",
                        badgeColor: .green,
                        title: "Hardware-Bound Passkeys Cannot Be Exported",
                        bodyText: "Truly non-extractable passkeys (BE = 0, BS = 0) are generated inside dedicated FIDO2 hardware security keys. The private key never leaves the physical security chip, cannot be copied by any app, and cannot be exported through Credential Exchange or any file format."
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(Color.accentColor)
                            Text("The Takeaway")
                                .font(.headline)
                        }

                        Text("Hiding an already-extractable key behind a creation timestamp doesn't turn it into a hardware key. It just stops you from backing up your own credentials.")
                            .font(.callout.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(20)
            }
            .navigationTitle("Passkey Architecture")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}

private struct InfoSectionCard: View {
    let badge: String
    let badgeColor: Color
    let title: String
    let bodyText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(badge)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(badgeColor.opacity(0.15), in: Capsule())
                .foregroundStyle(badgeColor)

            Text(title)
                .font(.headline)

            Text(bodyText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
