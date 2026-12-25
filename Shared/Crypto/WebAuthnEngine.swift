import CryptoKit
import Foundation
import Security

public enum WebAuthnError: LocalizedError, Sendable {
    case unsupportedKeyAlgorithm(String)
    case invalidPrivateKey
    case signingFailed(String)
    case randomGenerationFailed

    public var errorDescription: String? {
        switch self {
        case .unsupportedKeyAlgorithm(let name):
            return "Unsupported passkey signing algorithm: \(name)."
        case .invalidPrivateKey:
            return "The stored PKCS#8 private key could not be decoded for signing."
        case .signingFailed(let detail):
            return "WebAuthn signing failed: \(detail)."
        case .randomGenerationFailed:
            return "Failed to generate cryptographically secure random bytes."
        }
    }
}

public struct WebAuthnAssertionResult: Sendable {
    public let authenticatorData: Data
    public let signature: Data
    public let userHandle: Data
    public let credentialID: Data
    public let relyingPartyIdentifier: String
}

public struct WebAuthnRegistrationResult: Sendable {
    public let passkey: VaultPasskey
    public let attestationObject: Data
    public let authenticatorData: Data
}

public enum WebAuthnEngine {
    /// WebAuthn authenticator data flags (W3C WebAuthn Level 2/3).
    /// Bit 0 (0x01): UP - User Present
    /// Bit 2 (0x04): UV - User Verified
    /// Bit 3 (0x08): BE - Backup Eligibility (1 = exportable software key)
    /// Bit 4 (0x10): BS - Backup State (0 = local-only, not cloud-synced)
    /// Bit 6 (0x40): AT - Attested Credential Data included
    public static func makeFlags(userVerified: Bool, includeAttestedData: Bool) -> UInt8 {
        var flags: UInt8 = 0x01 | 0x08 // UP = 1, BE = 1, BS = 0
        if userVerified {
            flags |= 0x04 // UV = 1
        }
        if includeAttestedData {
            flags |= 0x40 // AT = 1
        }
        return flags
    }

    public static func randomBytes(count: Int) throws -> Data {
        var bytes = Data(count: count)
        let status = bytes.withUnsafeMutableBytes { ptr in
            SecRandomCopyBytes(kSecRandomDefault, count, ptr.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw WebAuthnError.randomGenerationFailed
        }
        return bytes
    }

    /// Generates a genuine P-256 (ES256) software passkey with a real PKCS#8 private key.
    public static func generatePasskey(
        relyingPartyIdentifier: String,
        userName: String,
        userDisplayName: String? = nil,
        userHandle: Data? = nil,
        useEd25519: Bool = false
    ) throws -> VaultPasskey {
        let credentialID = try randomBytes(count: 32)
        let resolvedUserHandle = try userHandle ?? randomBytes(count: 16)
        let pkcs8DER: Data
        if useEd25519 {
            let key = Curve25519.Signing.PrivateKey()
            pkcs8DER = PKCS8Inspector.wrapEd25519SeedAsPKCS8(key.rawRepresentation)
        } else {
            let key = P256.Signing.PrivateKey()
            pkcs8DER = key.derRepresentation
        }

        return VaultPasskey(
            credentialID: credentialID,
            relyingPartyIdentifier: relyingPartyIdentifier,
            userName: userName,
            userDisplayName: userDisplayName?.isEmpty == false ? userDisplayName! : userName,
            userHandle: resolvedUserHandle,
            privateKeyPKCS8: pkcs8DER,
            signCount: 0,
            createdAt: Date()
        )
    }

    /// One-tap dummy P-256 passkey generator for immediate inspection, AutoFill, and export testing.
    /// Uses RFC 2606 reserved `.example` domains only.
    public static func generateTestPasskeyItem(sequenceNumber: Int) throws -> VaultItem {
        let presets: [(title: String, rpId: String, user: String, display: String)] = [
            ("Demo Passkey", "demo.example", "reviewer@demo.example", "Demo User"),
            ("Vault Check", "vault-test.example", "test-account@vault-test.example", "Test Account"),
            ("Ceremony Sandbox", "sandbox.example", "adult-user@sandbox.example", "Sandbox User")
        ]
        let preset = presets[sequenceNumber % presets.count]
        let suffix = sequenceNumber >= presets.count ? " #\(sequenceNumber + 1)" : ""
        let passkey = try generatePasskey(
            relyingPartyIdentifier: preset.rpId,
            userName: preset.user,
            userDisplayName: preset.display
        )
        let now = Date()
        return VaultItem(
            title: "\(preset.title)\(suffix)",
            subtitle: preset.user,
            tags: ["test-passkey"],
            createdAt: now,
            modifiedAt: now,
            urls: ["https://\(preset.rpId)"],
            passkey: passkey,
            notes: "Generated locally using CryptoKit P-256 (ES256) for testing inspection, AutoFill, and export."
        )
    }

    /// Signs a WebAuthn assertion using the passkey's stored PKCS#8 private key.
    public static func createAssertion(
        for passkey: VaultPasskey,
        clientDataHash: Data,
        userVerified: Bool = true
    ) throws -> WebAuthnAssertionResult {
        let rpIdHash = Data(SHA256.hash(data: Data(passkey.relyingPartyIdentifier.utf8)))
        var authData = Data(capacity: 37)
        authData.append(rpIdHash)
        authData.append(makeFlags(userVerified: userVerified, includeAttestedData: false))
        var signCountBE = passkey.signCount.bigEndian
        withUnsafeBytes(of: &signCountBE) { authData.append(contentsOf: $0) }

        var signedPayload = Data(capacity: authData.count + clientDataHash.count)
        signedPayload.append(authData)
        signedPayload.append(clientDataHash)

        let signature = try sign(payload: signedPayload, pkcs8DER: passkey.privateKeyPKCS8)

        return WebAuthnAssertionResult(
            authenticatorData: authData,
            signature: signature,
            userHandle: passkey.userHandle,
            credentialID: passkey.credentialID,
            relyingPartyIdentifier: passkey.relyingPartyIdentifier
        )
    }

    /// Registers a brand-new passkey and produces a valid WebAuthn `none`-attestation CBOR attestationObject.
    public static func createRegistration(
        relyingPartyIdentifier: String,
        userName: String,
        userDisplayName: String,
        userHandle: Data,
        supportedCOSEAlgorithms: [Int] = [-7],
        userVerified: Bool = true
    ) throws -> WebAuthnRegistrationResult {
        let preferEdDSA = !supportedCOSEAlgorithms.isEmpty && !supportedCOSEAlgorithms.contains(-7) && supportedCOSEAlgorithms.contains(-8)
        let credentialID = try randomBytes(count: 32)
        let pkcs8DER: Data
        let cosePublicKeyCBOR: Data

        if preferEdDSA {
            let privateKey = Curve25519.Signing.PrivateKey()
            pkcs8DER = PKCS8Inspector.wrapEd25519SeedAsPKCS8(privateKey.rawRepresentation)
            // COSE_Key for OKP Ed25519: {1: 1 (OKP), 3: -8 (EdDSA), -1: 6 (Ed25519), -2: x}
            cosePublicKeyCBOR = CBORValue.map([
                (.int(1), .int(1)),
                (.int(3), .int(-8)),
                (.int(-1), .int(6)),
                (.int(-2), .bytes(privateKey.publicKey.rawRepresentation))
            ]).encode()
        } else {
            let privateKey = P256.Signing.PrivateKey()
            pkcs8DER = privateKey.derRepresentation
            let rawPub = privateKey.publicKey.rawRepresentation // 64 bytes: x (32) || y (32)
            let x = Data(rawPub.prefix(32))
            let y = Data(rawPub.suffix(32))
            // COSE_Key for EC2 P-256: {1: 2 (EC2), 3: -7 (ES256), -1: 1 (P-256), -2: x, -3: y}
            cosePublicKeyCBOR = CBORValue.map([
                (.int(1), .int(2)),
                (.int(3), .int(-7)),
                (.int(-1), .int(1)),
                (.int(-2), .bytes(x)),
                (.int(-3), .bytes(y))
            ]).encode()
        }

        let rpIdHash = Data(SHA256.hash(data: Data(relyingPartyIdentifier.utf8)))
        var authData = Data()
        authData.append(rpIdHash)
        authData.append(makeFlags(userVerified: userVerified, includeAttestedData: true))
        authData.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // signCount = 0
        authData.append(Data(repeating: 0, count: 16)) // AAGUID = all zeros (self/none attestation)
        var credIDLenBE = UInt16(credentialID.count).bigEndian
        withUnsafeBytes(of: &credIDLenBE) { authData.append(contentsOf: $0) }
        authData.append(credentialID)
        authData.append(cosePublicKeyCBOR)

        let attestationObject = CBORValue.map([
            (.text("fmt"), .text("none")),
            (.text("attStmt"), .map([])),
            (.text("authData"), .bytes(authData))
        ]).encode()

        let passkey = VaultPasskey(
            credentialID: credentialID,
            relyingPartyIdentifier: relyingPartyIdentifier,
            userName: userName,
            userDisplayName: userDisplayName.isEmpty ? userName : userDisplayName,
            userHandle: userHandle,
            privateKeyPKCS8: pkcs8DER,
            signCount: 0,
            createdAt: Date()
        )

        return WebAuthnRegistrationResult(
            passkey: passkey,
            attestationObject: attestationObject,
            authenticatorData: authData
        )
    }

    // MARK: - Signing Implementation

    private static func sign(payload: Data, pkcs8DER: Data) throws -> Data {
        let inspection = PKCS8Inspector.inspect(pkcs8DER: pkcs8DER)
        switch inspection.algorithm {
        case .es256:
            let key: P256.Signing.PrivateKey
            if let direct = try? P256.Signing.PrivateKey(derRepresentation: pkcs8DER) {
                key = direct
            } else if let scalar = PKCS8Inspector.extractECPrivateScalar(from: pkcs8DER) {
                key = try P256.Signing.PrivateKey(rawRepresentation: PKCS8Inspector.leftPad(scalar, to: 32))
            } else {
                throw WebAuthnError.invalidPrivateKey
            }
            return try key.signature(for: payload).derRepresentation

        case .es384:
            let key: P384.Signing.PrivateKey
            if let direct = try? P384.Signing.PrivateKey(derRepresentation: pkcs8DER) {
                key = direct
            } else if let scalar = PKCS8Inspector.extractECPrivateScalar(from: pkcs8DER) {
                key = try P384.Signing.PrivateKey(rawRepresentation: PKCS8Inspector.leftPad(scalar, to: 48))
            } else {
                throw WebAuthnError.invalidPrivateKey
            }
            return try key.signature(for: payload).derRepresentation

        case .es512:
            let key: P521.Signing.PrivateKey
            if let direct = try? P521.Signing.PrivateKey(derRepresentation: pkcs8DER) {
                key = direct
            } else if let scalar = PKCS8Inspector.extractECPrivateScalar(from: pkcs8DER) {
                key = try P521.Signing.PrivateKey(rawRepresentation: PKCS8Inspector.leftPad(scalar, to: 66))
            } else {
                throw WebAuthnError.invalidPrivateKey
            }
            return try key.signature(for: payload).derRepresentation

        case .edDSA:
            guard let seed = PKCS8Inspector.extractEd25519Seed(from: pkcs8DER) else {
                throw WebAuthnError.invalidPrivateKey
            }
            let key = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
            return try key.signature(for: payload)

        case .rs256:
            guard let pkcs1 = PKCS8Inspector.extractRSAPKCS1PrivateKey(from: pkcs8DER) else {
                throw WebAuthnError.invalidPrivateKey
            }
            let attrs: [String: Any] = [
                kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
            ]
            var cfError: Unmanaged<CFError>?
            guard let secKey = SecKeyCreateWithData(pkcs1 as CFData, attrs as CFDictionary, &cfError) else {
                throw WebAuthnError.signingFailed(cfError?.takeRetainedValue().localizedDescription ?? "SecKey creation failed")
            }
            guard let sig = SecKeyCreateSignature(secKey, .rsaSignatureMessagePKCS1v15SHA256, payload as CFData, &cfError) as Data? else {
                throw WebAuthnError.signingFailed(cfError?.takeRetainedValue().localizedDescription ?? "RSA signing failed")
            }
            return sig

        case .unknown(let oid):
            throw WebAuthnError.unsupportedKeyAlgorithm(oid ?? "unknown")
        }
    }
}
