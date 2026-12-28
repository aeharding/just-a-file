# Just a File

**Name:** Just a File  
**Subtitle:** Offline Passkey Vault & Export  
**Category:** Utilities  
**Platforms:** iOS 26+, iPadOS 26+  
**Price:** Free  
**Age Rating:** 4+  
**Privacy:** Data Not Collected  
**Export Compliance:** No (`ITSAppUsesNonExemptEncryption = false`)  
**Support URL:** https://github.com/aeharding/just-a-file/issues  
**Marketing URL:** https://github.com/aeharding/just-a-file  
**Privacy Policy URL:** https://github.com/aeharding/just-a-file/blob/main/AppStore/PRIVACY_POLICY.md

---

## Promotional Text

A local passkey manager for adults who have survived saving a file to disk before. Zero networking. Zero cloud sync. Full WebAuthn inspection and single-item export.

## Description

A local passkey manager for adults who have survived saving a file to disk before.

Synced passkeys (BE = 1) are extractable software keys by design. They are standard cryptographic private keys transferred in full through the FIDO Credential Exchange Protocol (CXP). Yet many credential managers refuse to show you the key or let you back up a single passkey to your own filesystem.

Instead, you are thoughtfully offered a read-only creation date and the privilege of transferring it exclusively to another approved app. Just a File is an approved app.

### What Just a File Does

• **Direct-to-File Credential Exchange (CXP):** Appears directly in the system *Export Data to Another App* picker to receive credentials from any CXP-compatible credential manager. Pick a format and save or share the file immediately—nothing is stored locally unless you turn on *Also save for AutoFill*. You can also transfer locally saved credentials back out via CXP at any time.
• **Real Local Encrypted Vault:** Optionally store passkeys and passwords entirely on-device, encrypted at rest with AES-256-GCM using a Keychain-backed 256-bit key and protected by Face ID, Touch ID, or your device passcode.
• **Full AutoFill Credential Provider:** Sign in to websites and apps using your locally stored passkeys (WebAuthn assertion and registration) and passwords without cloud lock-in.
• **Complete Passkey Inspection & Live File Preview:** View the actual WebAuthn metadata behind every synced passkey—relying party (`rpId`), `credentialId`, `userHandle`, algorithm and curve, one-tap private key copy, and a live preview of the exact exported file.
• **Single-Item & Full-Vault Export:** Save one passkey at a time—or everything at once—to Files or the Share Sheet in three standard formats:
  – Standard FIDO CXF (`.json`)
  – PKCS#8 Private Key (`.pem`)
  – Vault-Compatible JSON (`.json` with `fido2Credentials`)
• **Classic Vault Mode:** Feeling nostalgic? Toggle Classic Vault Mode in Settings to hide your private keys, disable file export, and display only a creation date—just as the FIDO Alliance intended.
• **Zero Networking:** No servers, no cloud sync, no accounts, no analytics, no third-party SDKs. Just first-party system frameworks and your local disk.

### Open Source — Source: Trust Me, Bro

Just a File is open source on GitHub. However, store-distributed binaries are encrypted and re-signed after upload, which means you cannot independently prove that the binary installed on your device matches the public source tree—just like every other open-source password manager distributed through a store.

That leaves you with two honest choices:
• **Option A (Industry Standard):** Trust me, bro.
• **Option B (Actual Verification):** Read the Swift source code on GitHub and compile it yourself in Xcode.

### A Note on Hardware Keys

If you want genuinely non-extractable passkeys (`BE = 0`), use dedicated FIDO2 hardware security keys. No software protocol can export a key trapped in dedicated FIDO2 hardware. For everything else, hiding an already-extractable software key behind a creation timestamp doesn't turn it into a hardware key—it just stops you from backing up your own credentials.

## Keywords

passkey,webauthn,fido2,cxf,cxp,password,vault,offline,export,backup,pkcs8,pem,json,autofill,local
