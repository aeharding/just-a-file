# Just a File

**Offline Passkey Vault & Export** for iOS 26, iPadOS 26, and macOS 26.

> *A local passkey manager for adults who have survived saving a file to disk before.*

Synced passkeys (`BE = 1`) are extractable software keys by design—standard cryptographic private keys serialized as PKCS#8 bytes whenever transferred through the FIDO Credential Exchange Protocol (CXP). Yet many credential managers refuse to show you your own private key or let you export a single passkey to a file.

*Instead, you are thoughtfully offered a read-only creation date and the privilege of transferring it exclusively to another approved app. **Just a File** is an approved app.*

---

## What It Does

- **Direct-to-File Credential Exchange (CXP / CXF):** Implements `ASCredentialImportManager` (`ASCredentialExchangeActivity`) and `ASCredentialExportManager` so **Just a File** appears directly in the OS *Export Data to Another App* picker. Incoming handoffs open a single **Save as File** sheet without writing anything to disk unless you opt in to **Also save for AutoFill**.
- **Real Local Encrypted Vault:** Optional on-device vault encrypted with **AES-256-GCM** using a 256-bit key stored in the Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), gated by Face ID, Touch ID, or device passcode.
- **Working AutoFill Credential Provider Extension:** Full passkey (WebAuthn assertion & registration) and password AutoFill on iOS 26 and macOS 26.
- **Full Passkey Inspection & Live File Preview:** Displays `rpId`, `credentialId`, `userHandle`, algorithm/curve (ES256 / ES384 / ES512 / EdDSA / RS256), one-tap **Copy Private Key**, and a live `.json`/`.pem` export preview.
- **Single-Item & Whole-Vault Export:** Save one passkey at a time—or the entire vault—to Files or via the Share Sheet in:
  1. **Standard FIDO CXF (`.json`)** — conforming to `ASExportedCredentialData` / CXF v1.0
  2. **PKCS#8 Private Key (`.pem`)** — RFC 5958 private key material readable by OpenSSL and standard crypto tooling
  3. **Vault-Compatible JSON (`.json`)** — portable JSON schema with `fido2Credentials`
- **One-Tap Test Passkey Generator:** Generate a real P-256 passkey (`demo.example`) locally to test inspection, AutoFill, and export without importing personal credentials.
- **Copium (Settings):** Toggle **Classic Vault Mode** to hide your private keys, disable file export, and show only a creation date—just as the FIDO Alliance intended—or open **Verify Binary Integrity** (`Trust Me, Bro v1.0`).
- **Hard Constraints:** First-party Apple frameworks only. Zero networking, zero cloud sync, zero accounts, zero analytics, zero third-party packages.

---

## How Your Passkeys Actually Work

- **Synced Passkeys (`BE = 1`):** Extractable software keys by design. Biometrics guard *access to the vault*, not the cryptographic key itself. Any CXP-compatible credential manager can request and receive the exact PKCS#8 private key bytes.
- **Hardware-Bound Passkeys (`BE = 0`):** Truly non-extractable keys require dedicated FIDO2 hardware security keys. No software protocol can export them.

*Hiding an already-extractable key behind a creation timestamp doesn't turn it into a hardware key. It just stops you from backing up your own credentials.*

---

## Open Source — Source: Trust Me, Bro

Store-distributed binaries are encrypted and re-signed after upload, so you cannot independently prove that a store build matches this public source repository—just like every other "open-source" password manager on your phone.

That gives you two honest options:

- **Option A (Industry Standard):** Trust me, bro.
- **Option B (Actual Verification):** Read the Swift source code in this repository and compile it yourself in Xcode.

---

## Building from Source

### Requirements
- Xcode 26+ (iOS 26 SDK & macOS 26 SDK)
- Zero external Swift packages or build-time network downloads

### Quick Start
1. Clone this repository and open `JustAFile.xcodeproj` in Xcode (or regenerate it with `xcodegen generate` from `project.yml`).
2. Copy `Config/LocalSigning.xcconfig.example` to `Config/LocalSigning.xcconfig` (gitignored) and set your own `DEVELOPMENT_TEAM`, bundle identifiers, and App Group identifier—or select your signing team in Xcode's *Signing & Capabilities* tab.
3. Build and run the **JustAFile** scheme on iOS 26+ or macOS 26+.

### Running the Test Suite
```bash
xcodebuild test -project JustAFile.xcodeproj -scheme JustAFile -destination "platform=macOS"
```

---

## Repository Structure

```text
├── Shared/
│   ├── Models/          # VaultDatabase, VaultItem, VaultPasskey, Base64URL
│   ├── Crypto/          # AES-256-GCM vault store, Keychain key, PKCS#8 ASN.1 inspector, CBOR, WebAuthn engine
│   ├── Exchange/        # Lossless CXP/CXF mapper, PEM & Vault-Compatible JSON exporters/importers
│   └── Security/        # LAContext biometric/passcode gate, ASCredentialIdentityStore sync
├── App/                 # SwiftUI multiplatform app (iOS 26 & macOS 26)
├── AutoFillExtension/   # Cross-platform ASCredentialProviderViewController (passkeys + passwords)
├── AppStore/            # Store description, review notes, privacy policy
├── Config/              # Base xcconfig & LocalSigning example (no personal Team IDs committed)
├── Scripts/             # Reproducible CoreGraphics AppIcon generator
└── Tests/               # Crypto, WebAuthn, CXF, PEM, Vault JSON, and guardrail unit tests
```

## License

MIT — see [LICENSE](LICENSE).
