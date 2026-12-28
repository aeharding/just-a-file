Review Notes — Just a File

OVERVIEW
Just a File is a standalone, offline-first passkey and password vault for iOS 26 and iPadOS 26 built exclusively with first-party Apple frameworks (SwiftUI, AuthenticationServices, CryptoKit, LocalAuthentication, Security, UniformTypeIdentifiers).

It implements:
1. Local AES-256-GCM Encrypted Vault: Stored locally in vault.jaf inside the shared App Group container using a Keychain-backed 256-bit key (kSecAttrAccessibleWhenUnlockedThisDeviceOnly), gated by Face ID / Touch ID / device passcode via LAContext.
2. Working AutoFill Credential Provider Extension: Supports both passkey (WebAuthn assertion & registration) and password AutoFill, synced via ASCredentialIdentityStore.shared.
3. Bidirectional Credential Exchange (CXP / CXF): Implements ASCredentialImportManager (ASCredentialExchangeActivity) to receive credentials from any CXP-compatible credential manager and ASCredentialExportManager to transfer credentials back out.
4. Full Passkey Inspection & Export: Shows WebAuthn metadata (rpId, credentialId, userHandle, algorithm/curve) with live preview and exports single passkeys or the full vault via Files / Share Sheet in FIDO CXF (.json), PKCS#8 (.pem), or Vault-Compatible JSON (.json).

ZERO-ACCOUNT / ZERO-NETWORK TESTING GUIDE
No login, demo account, or internet connection is required.

1. Generate a Test Passkey (No Personal Credentials Needed)
- Launch Just a File and tap "Generate Test Passkey" on the empty screen (or via the + menu).
- A valid P-256 (ES256) WebAuthn passkey for demo.example is generated locally via CryptoKit and saved to the encrypted vault.

2. Inspect Metadata & Test Single-Item Export
- Select the Demo Passkey to inspect WebAuthn metadata and the live file preview (CXF .json, PKCS#8 .pem, or Vault .json).
- Tap "Copy Private Key" or "Export This Single Passkey" to save or share via the native Share Sheet / Files picker.

3. Test Classic Vault Mode & Info Screens
- Tap "?" in the navigation bar to view "How Your Passkeys Actually Work".
- Open Settings -> Copium: toggle "Classic Vault Mode" on and return to the passkey detail view to confirm private keys and export buttons are hidden; tap "Verify Binary Integrity" to view the transparency screen.

4. Test AutoFill Credential Provider Extension
- Enable Just a File in iOS Settings -> General -> AutoFill & Passwords.
- Return to Just a File -> Settings -> Sync AutoFill Identities (or add a credential).
- In Safari or any login screen, use Just a File AutoFill to fill a password, sign in with a passkey, or register a new passkey.

5. Test Bidirectional Credential Exchange (CXP)
- Import: From any CXP-compatible credential manager, choose "Export Data to Another App" and select Just a File. The Save as File sheet opens so the user can export directly to a file (leaving nothing stored locally), inspect a single passkey, or turn on "Also save for AutoFill" to store the credentials in the local encrypted vault.
- Export: From the toolbar Export menu, Settings, or an item's "..." menu, choose "Transfer to Another App (CXP)" to invoke ASCredentialExportManager.requestExport().

ENCRYPTION & NETWORKING DECLARATION
- Network Access: None. Zero network requests, zero third-party SDKs, and zero data collection.
- Encryption: Standard Apple CryptoKit (AES.GCM, P256/P384/P521/Curve25519, SHA256) and Security (SecKey, Keychain) exclusively for local storage encryption and WebAuthn (ITSAppUsesNonExemptEncryption = false).
