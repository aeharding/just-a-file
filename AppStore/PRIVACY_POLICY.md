# Privacy Policy — Just a File

**Effective Date:** December 25, 2026

## The Short Version

**Just a File collects zero data.** It has no servers, no cloud sync, no user accounts, no analytics, no telemetry, no crash reporters, and no network access of any kind.

## Local-Only Storage

All passkeys, passwords, notes, and metadata you import or create in Just a File remain exclusively on your device:

- Credentials are stored in an encrypted local vault file protected with AES-256-GCM.
- The 256-bit vault encryption key is generated on-device and stored in your device's Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).
- Access to the vault and AutoFill signing operations is gated by Face ID, Touch ID, or your device passcode.

## Credential Exchange & File Exports

- **App-to-App Exchange (CXP):** When you explicitly initiate an import or export through the operating system's Credential Exchange Protocol, credentials are transferred directly on-device between the selected credential managers through Apple's `AuthenticationServices` framework.
- **File Exports:** When you explicitly export a single passkey or your full vault as a `.json` or `.pem` file, the file is written only to the destination you select via the system Files picker or Share Sheet. You control where exported files are stored and backed up.

## Zero Third-Party Code or Services

Just a File is built strictly with first-party Apple system frameworks. It contains no third-party SDKs, advertising frameworks, tracking pixels, or network libraries. On macOS, the app runs inside the App Sandbox with no network client or server entitlements.

## Contact

Because Just a File is open source and operates entirely offline without accounts, questions or security reports can be opened directly on the public GitHub repository.
