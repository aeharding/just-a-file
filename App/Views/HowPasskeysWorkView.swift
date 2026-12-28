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
                        Text("A plain-English explainer on why you needed a whole app just to save a file.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    InfoSectionCard(
                        badge: "SYNCED KEYS · BE = 1",
                        badgeColor: .accentColor,
                        title: "They're Just Files (Not Magic Silicon)",
                        bodyText: "Synced passkeys are ordinary software keys that your password manager already copies across your devices. Face ID unlocks the vault—it does not weld your key into tamper-proof hardware. Treating your own private key like radioactive material you aren't qualified to see is pure theater."
                    )

                    InfoSectionCard(
                        badge: "CREDENTIAL EXCHANGE",
                        badgeColor: .secondary,
                        title: "The Mandatory Ceremonial Handoff",
                        bodyText: "Many password managers won't let you export a single passkey to disk, apparently because saving a JSON file without supervision is too risky for adults. Instead, they offer an official system handoff that transfers the exact same private key bytes to another approved app. Good news: Just a File is an approved app."
                    )

                    InfoSectionCard(
                        badge: "HARDWARE KEYS · BE = 0",
                        badgeColor: .green,
                        title: "Real Hardware Keys Don't Play Along",
                        bodyText: "If you want a passkey that genuinely cannot be exported, use a dedicated FIDO2 hardware security key. Those keys are generated inside a physical security chip and never leave it—not for cloud backups, not for Credential Exchange, and not for this app."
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
            .navigationTitle("Why This App Exists")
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
