# Review Notes — Just a File

## App Overview

**Just a File** is a standalone, offline-first passkey and password vault for iOS 26, iPadOS 26, and macOS 26 built exclusively with first-party Apple frameworks (`SwiftUI`, `AuthenticationServices`, `CryptoKit`, `LocalAuthentication`, `Security`, `UniformTypeIdentifiers`).

It implements:
1. **Local AES-256-GCM Encrypted Vault:** Credentials are stored locally in an encrypted file (`vault.jaf`) inside the shared App Group container, encrypted with a 256-bit key stored in the Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), and gated behind Face ID / Touch ID / device passcode via `LAContext`.
2. **Working AutoFill Credential Provider Extension:** Supports both passkey (WebAuthn assertion & registration) and password AutoFill, updating `ASCredentialIdentityStore.shared` automatically.
3. **Bidirectional Credential Exchange (CXP / CXF):** Implements `ASCredentialImportManager` (`ASCredentialExchangeActivity`) to receive credentials from any CXP-compatible credential manager, and `ASCredentialExportManager` to transfer credentials back out.
4. **Full Passkey Inspection & Multi-Format Export:** Displays WebAuthn metadata (`rpId`, `credentialId`, `userHandle`, algorithm/curve, PKCS#8 key material) and exports single passkeys or the full vault via the native Files picker or Share Sheet in FIDO CXF (`.json`), PKCS#8 (`.pem`), or Vault-Compatible JSON (`.json`).

## Zero-Account / Zero-Network Testing Guide

No login, demo account, or internet connection is required to review any feature.

### 1. Unlock & Generate a Test Passkey (No Personal Credentials Needed)
1. Launch **Just a File** and unlock the vault with Face ID, Touch ID, or device passcode.
2. On the empty state screen (or from the `+` toolbar menu), tap **Generate Test Passkey**.
3. A real, cryptographically valid P-256 (ES256) WebAuthn passkey for `demo.example` is generated locally using `CryptoKit` and saved to the encrypted vault.

### 2. Inspect Passkey Metadata & Test Single-Item Export
1. Select the newly generated **Demo Passkey**.
2. Inspect the displayed WebAuthn metadata (`rpId`, `credentialId`, `userHandle`, algorithm/curve) and live file preview (`CXF .json`, `PKCS#8 .pem`, or `Vault .json`).
3. Tap **Copy Private Key** or **Export This Single Passkey** to save or share via the native Share Sheet / Files picker.

### 3. Test Classic Vault Mode & Info Screens
1. Tap the **`?`** button in the navigation bar to view **How Your Passkeys Actually Work**.
2. Tap the **Settings** gear icon:
   - Under **Copium**, toggle **Classic Vault Mode** on and return to the passkey detail view to verify that private keys and file export buttons are hidden, leaving only the creation date.
   - Tap **Verify Binary Integrity** to view the transparency screen.

### 4. Test AutoFill Credential Provider Extension
1. Enable **Just a File** in System Settings → AutoFill & Passwords.
2. Return to **Just a File** → Settings → **Sync AutoFill Identities** (or create/add a new password or passkey, which triggers automatic sync).
3. In Safari or any app login field, choose **Just a File** from AutoFill to fill a saved password, sign in with a passkey, or register a new passkey.

### 5. Test Bidirectional Credential Exchange (CXP)
- **Import:** From any CXP-compatible credential manager, choose **Export Data to Another App** and select **Just a File**. The app launches via `ASCredentialExchangeActivity`, receives the `ASExportedCredentialData` payload via `ASCredentialImportManager`, and presents a single-screen **Save as File** sheet where the user can immediately save/share the file (leaving nothing stored locally), inspect or export a single passkey, or enable **Also save for AutoFill** (with either **Export File & Save Copy** or **Save for AutoFill Only**) to store the credentials in the local AES-256-GCM encrypted vault.
- **Export:** From Settings or the Export button (or any item's `…` menu), choose **Transfer to Another App (CXP)** to invoke `ASCredentialExportManager.requestExport()` and transfer locally stored credentials to another CXP-compatible credential manager.

## Encryption & Networking Declaration

- **Network Access:** None. The app makes zero network connections, links zero networking libraries, and declares no network sandbox entitlements.
- **Encryption:** Uses standard Apple-provided `CryptoKit` (`AES.GCM`, `P256`/`P384`/`P521`/`Curve25519`, `SHA256`) and `Security` (`SecKey`, Keychain) exclusively for local credential encryption at rest and WebAuthn authentication (`ITSAppUsesNonExemptEncryption = false`).
