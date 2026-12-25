import AuthenticationServices
import CryptoKit
import Foundation
import Security
import XCTest

final class JustAFileTests: XCTestCase {

    // MARK: - Encrypted Vault Store (AES-256-GCM)

    func testEncryptedVaultRoundTripAndTamperDetection() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JustAFileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vaultURL = tempDir.appendingPathComponent("vault.jaf")
        let keyProvider = EphemeralMasterKeyProvider()
        let store = try EncryptedVaultStore(fileURL: vaultURL, keyProvider: keyProvider)

        let item = try WebAuthnEngine.generateTestPasskeyItem(sequenceNumber: 0)
        var db = VaultDatabase(items: [item])
        db.items.append(
            VaultItem(
                title: "Example Login",
                urls: ["https://login.example"],
                password: VaultPassword(username: "alice", password: "correct-horse-battery-staple")
            )
        )

        try store.save(db)

        // Verify file on disk is actually encrypted (no plaintext rpId or password leakage).
        let rawOnDisk = try Data(contentsOf: vaultURL)
        XCTAssertTrue(rawOnDisk.starts(with: Data("JAF1".utf8)))
        XCTAssertNil(String(data: rawOnDisk, encoding: .utf8)?.range(of: "correct-horse-battery-staple"))
        XCTAssertNil(rawOnDisk.range(of: Data("correct-horse-battery-staple".utf8)))
        XCTAssertNil(rawOnDisk.range(of: Data("demo.example".utf8)))

        // Verify decryption round-trip matches exactly.
        let reloaded = try store.load()
        XCTAssertEqual(reloaded.items.count, 2)
        XCTAssertEqual(reloaded.items[0].passkey?.credentialID, item.passkey?.credentialID)
        XCTAssertEqual(reloaded.items[0].passkey?.privateKeyPKCS8, item.passkey?.privateKeyPKCS8)
        XCTAssertEqual(reloaded.items[1].password?.password, "correct-horse-battery-staple")

        // Verify tampering a single ciphertext byte fails GCM authentication.
        var tampered = rawOnDisk
        tampered[tampered.count - 1] ^= 0xFF
        try tampered.write(to: vaultURL)
        XCTAssertThrowsError(try store.load())

        // Verify wrong key fails authentication.
        try rawOnDisk.write(to: vaultURL)
        let wrongKeyStore = try EncryptedVaultStore(fileURL: vaultURL, keyProvider: EphemeralMasterKeyProvider())
        XCTAssertThrowsError(try wrongKeyStore.load())
    }

    // MARK: - PKCS#8 Inspector (P-256, P-384, P-521, Ed25519)

    func testPKCS8InspectionAllCurves() throws {
        let p256 = P256.Signing.PrivateKey()
        let i256 = PKCS8Inspector.inspect(pkcs8DER: p256.derRepresentation)
        XCTAssertEqual(i256.algorithm, .es256)
        XCTAssertEqual(i256.algorithm.coseAlgorithmIdentifier, -7)
        XCTAssertTrue(i256.privateKeyPEM.hasPrefix("-----BEGIN PRIVATE KEY-----\n"))
        XCTAssertNotNil(i256.publicKeySPKIPEM)
        XCTAssertNotNil(i256.publicKeyFingerprintSHA256)

        let p384 = P384.Signing.PrivateKey()
        let i384 = PKCS8Inspector.inspect(pkcs8DER: p384.derRepresentation)
        XCTAssertEqual(i384.algorithm, .es384)
        XCTAssertEqual(i384.algorithm.coseAlgorithmIdentifier, -35)

        let p521 = P521.Signing.PrivateKey()
        let i521 = PKCS8Inspector.inspect(pkcs8DER: p521.derRepresentation)
        XCTAssertEqual(i521.algorithm, .es512)
        XCTAssertEqual(i521.algorithm.coseAlgorithmIdentifier, -36)

        let ed = Curve25519.Signing.PrivateKey()
        let edPKCS8 = PKCS8Inspector.wrapEd25519SeedAsPKCS8(ed.rawRepresentation)
        let iEd = PKCS8Inspector.inspect(pkcs8DER: edPKCS8)
        XCTAssertEqual(iEd.algorithm, .edDSA)
        XCTAssertEqual(iEd.algorithm.coseAlgorithmIdentifier, -8)
        XCTAssertEqual(PKCS8Inspector.extractEd25519Seed(from: edPKCS8), ed.rawRepresentation)
        XCTAssertNotNil(iEd.publicKeyFingerprintSHA256)
    }

    // MARK: - WebAuthn Assertion & Registration Cryptography

    func testWebAuthnP256AssertionCryptographicallyVerifies() throws {
        let passkey = try WebAuthnEngine.generatePasskey(
            relyingPartyIdentifier: "demo.example",
            userName: "alice@demo.example",
            userDisplayName: "Alice"
        )
        let clientDataHash = Data(SHA256.hash(data: Data("{\"type\":\"webauthn.get\"}".utf8)))
        let result = try WebAuthnEngine.createAssertion(
            for: passkey,
            clientDataHash: clientDataHash,
            userVerified: true
        )

        // authenticatorData must be 37 bytes: 32B rpIdHash + 1B flags + 4B signCount
        XCTAssertEqual(result.authenticatorData.count, 37)
        let expectedRpHash = Data(SHA256.hash(data: Data("demo.example".utf8)))
        XCTAssertEqual(result.authenticatorData.prefix(32), expectedRpHash)
        // Flags: UP(0x01) | UV(0x04) | BE(0x08) = 0x0D
        XCTAssertEqual(result.authenticatorData[32], 0x0D)

        // Verify ECDSA DER signature with public key!
        let privKey = try P256.Signing.PrivateKey(derRepresentation: passkey.privateKeyPKCS8)
        let sig = try P256.Signing.ECDSASignature(derRepresentation: result.signature)
        let signedPayload = result.authenticatorData + clientDataHash
        XCTAssertTrue(privKey.publicKey.isValidSignature(sig, for: signedPayload))
    }

    func testWebAuthnEd25519AssertionCryptographicallyVerifies() throws {
        let passkey = try WebAuthnEngine.generatePasskey(
            relyingPartyIdentifier: "ed.example",
            userName: "ed@ed.example",
            useEd25519: true
        )
        let clientDataHash = Data(SHA256.hash(data: Data("challenge-ed25519".utf8)))
        let result = try WebAuthnEngine.createAssertion(for: passkey, clientDataHash: clientDataHash)
        let seed = try XCTUnwrap(PKCS8Inspector.extractEd25519Seed(from: passkey.privateKeyPKCS8))
        let privKey = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
        XCTAssertTrue(privKey.publicKey.isValidSignature(result.signature, for: result.authenticatorData + clientDataHash))
    }

    func testWebAuthnRegistrationProducesValidAttestationAndSignableKey() throws {
        let reg = try WebAuthnEngine.createRegistration(
            relyingPartyIdentifier: "register.example",
            userName: "bob@register.example",
            userDisplayName: "Bob",
            userHandle: Data("bob-handle".utf8),
            supportedCOSEAlgorithms: [-7],
            userVerified: true
        )

        // authData flags: UP(0x01) | UV(0x04) | BE(0x08) | AT(0x40) = 0x4D
        XCTAssertEqual(reg.authenticatorData[32], 0x4D)
        // attestationObject must be a CBOR map containing "fmt", "none", "attStmt", "authData"
        XCTAssertEqual(reg.attestationObject[0], 0xA3) // CBOR map(3)
        XCTAssertNotNil(reg.attestationObject.range(of: Data("none".utf8)))
        XCTAssertNotNil(reg.attestationObject.range(of: reg.authenticatorData))

        // Immediately sign an assertion with the registered passkey and verify it.
        let challenge = Data(SHA256.hash(data: Data("post-registration-auth".utf8)))
        let assertion = try WebAuthnEngine.createAssertion(for: reg.passkey, clientDataHash: challenge)
        let privKey = try P256.Signing.PrivateKey(derRepresentation: reg.passkey.privateKeyPKCS8)
        let sig = try P256.Signing.ECDSASignature(derRepresentation: assertion.signature)
        XCTAssertTrue(privKey.publicKey.isValidSignature(sig, for: assertion.authenticatorData + challenge))
    }

    // MARK: - Bidirectional CXP / CXF & All Three Export Formats

    func testFidoCXFRoundTripAndASExportedCredentialDataConformance() throws {
        let passkeyItem = try WebAuthnEngine.generateTestPasskeyItem(sequenceNumber: 0)
        let passwordItem = VaultItem(
            title: "Mail",
            urls: ["https://mail.example"],
            password: VaultPassword(username: "u@mail.example", password: "s3cr3t!"),
            notes: "Backup note"
        )
        let db = VaultDatabase(items: [passkeyItem, passwordItem])

        // 1. Export via CXF JSON formatter
        let artifact = try ExportFormatter.exportWholeVault(database: db, format: .cxfJSON)
        XCTAssertEqual(artifact.format, .cxfJSON)
        XCTAssertTrue(artifact.filename.hasSuffix(".json"))

        // 2. Decode directly with Apple's ASExportedCredentialData
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decodedCXF = try decoder.decode(ASExportedCredentialData.self, from: artifact.data)
        XCTAssertEqual(decodedCXF.exporterDisplayName, "Just a File")
        XCTAssertEqual(decodedCXF.accounts.count, 1)
        XCTAssertEqual(decodedCXF.accounts[0].items.count, 2)

        // 3. Import back into an empty VaultDatabase and verify deduplication on re-import
        let importedItems = try ExportFormatter.importFromJSONData(artifact.data)
        var targetDB = VaultDatabase()
        let firstSummary = CXFMapper.merge(importedItems: importedItems, into: &targetDB, sourceDescription: "Test")
        XCTAssertEqual(firstSummary.addedPasskeys, 1)
        XCTAssertEqual(firstSummary.addedPasswords, 1)
        XCTAssertEqual(firstSummary.skippedDuplicates, 0)

        let secondSummary = CXFMapper.merge(importedItems: importedItems, into: &targetDB, sourceDescription: "Test")
        XCTAssertEqual(secondSummary.addedPasskeys, 0)
        XCTAssertEqual(secondSummary.addedPasswords, 0)
        XCTAssertEqual(secondSummary.skippedDuplicates, 2)
    }

    func testSinglePasskeyPKCS8PEMAndVaultCompatibleJSONExports() throws {
        let item = try WebAuthnEngine.generateTestPasskeyItem(sequenceNumber: 1)
        let db = VaultDatabase(items: [item])

        // PKCS#8 PEM single-item export
        let pemArtifact = try ExportFormatter.exportSingleItem(item, database: db, format: .pkcs8PEM)
        let pemText = try XCTUnwrap(String(data: pemArtifact.data, encoding: .utf8))
        XCTAssertTrue(pemText.hasPrefix("-----BEGIN PRIVATE KEY-----\n"))
        XCTAssertTrue(pemText.hasSuffix("-----END PRIVATE KEY-----\n"))
        // Verify CryptoKit parses the exported PEM cleanly!
        let parsedKey = try P256.Signing.PrivateKey(pemRepresentation: pemText)
        XCTAssertEqual(parsedKey.derRepresentation, item.passkey?.privateKeyPKCS8)

        // Vault-Compatible JSON with fido2Credentials
        let vaultJSONArtifact = try ExportFormatter.exportSingleItem(item, database: db, format: .vaultCompatibleJSON)
        let jsonText = try XCTUnwrap(String(data: vaultJSONArtifact.data, encoding: .utf8))
        XCTAssertTrue(jsonText.contains("\"fido2Credentials\""))
        XCTAssertTrue(jsonText.contains("\"keyAlgorithm\" : \"ECDSA\""))
        XCTAssertTrue(jsonText.contains("\"keyCurve\" : \"P-256\""))

        // Re-import the Vault-Compatible JSON and verify exact private key & credentialID preservation!
        let reimported = try ExportFormatter.importFromJSONData(vaultJSONArtifact.data)
        XCTAssertEqual(reimported.count, 1)
        XCTAssertEqual(reimported[0].passkey?.credentialID, item.passkey?.credentialID)
        XCTAssertEqual(reimported[0].passkey?.privateKeyPKCS8, item.passkey?.privateKeyPKCS8)
        XCTAssertEqual(reimported[0].passkey?.relyingPartyIdentifier, item.passkey?.relyingPartyIdentifier)
    }

    func testBase64URLRoundTrip() {
        let sample = Data([0x00, 0xFF, 0xFE, 0x3E, 0x3F, 0xFB, 0xEF, 0xBE])
        let encoded = Base64URL.encode(sample)
        XCTAssertFalse(encoded.contains("+"))
        XCTAssertFalse(encoded.contains("/"))
        XCTAssertFalse(encoded.contains("="))
        XCTAssertEqual(Base64URL.decode(encoded), sample)
    }
}
