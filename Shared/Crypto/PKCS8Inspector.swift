import CryptoKit
import Foundation
import Security

public enum PasskeyAlgorithm: Equatable, Hashable, Sendable {
    case es256
    case es384
    case es512
    case edDSA
    case rs256(bitSize: Int?)
    case unknown(oid: String?)

    public var coseAlgorithmIdentifier: Int {
        switch self {
        case .es256: return -7
        case .es384: return -35
        case .es512: return -36
        case .edDSA: return -8
        case .rs256: return -257
        case .unknown: return 0
        }
    }

    public var displayName: String {
        switch self {
        case .es256: return "ES256 (ECDSA / P-256)"
        case .es384: return "ES384 (ECDSA / P-384)"
        case .es512: return "ES512 (ECDSA / P-521)"
        case .edDSA: return "EdDSA (Ed25519)"
        case .rs256(let bits):
            if let bits { return "RS256 (RSA \(bits)-bit)" }
            return "RS256 (RSA)"
        case .unknown(let oid):
            if let oid { return "Unknown (OID \(oid))" }
            return "Unknown"
        }
    }

    public var keyAlgorithmName: String {
        switch self {
        case .es256, .es384, .es512: return "ECDSA"
        case .edDSA: return "EdDSA"
        case .rs256: return "RSA"
        case .unknown: return "ECDSA"
        }
    }

    public var keyCurveName: String {
        switch self {
        case .es256: return "P-256"
        case .es384: return "P-384"
        case .es512: return "P-521"
        case .edDSA: return "Ed25519"
        case .rs256(let bits): return bits.map { "\($0)" } ?? "RSA"
        case .unknown: return "Unknown"
        }
    }
}

public struct PasskeyKeyInspection: Equatable, Sendable {
    public let algorithm: PasskeyAlgorithm
    public let pkcs8DER: Data
    public let privateKeyPEM: String
    public let privateKeyBase64URL: String
    public let publicKeySPKIPEM: String?
    public let publicKeyFingerprintSHA256: String?
    public let rawKeyByteCount: Int

    public var coseLabel: String {
        let alg = algorithm.coseAlgorithmIdentifier
        return alg == 0 ? "Unrecognized" : "COSE \(alg)"
    }
}

public enum PKCS8Inspector {
    private static let oidECPublicKey = "1.2.840.10045.2.1"
    private static let oidP256 = "1.2.840.10045.3.1.7"
    private static let oidP384 = "1.3.132.0.34"
    private static let oidP521 = "1.3.132.0.35"
    private static let oidEd25519 = "1.3.101.112"
    private static let oidRSA = "1.2.840.113549.1.1.1"

    /// RFC 8410 fixed 16-byte PKCS#8 header preceding a 32-byte Ed25519 seed.
    private static let ed25519PKCS8Prefix = Data([
        0x30, 0x2E, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06,
        0x03, 0x2B, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20
    ])

    /// RFC 8410 fixed 12-byte SPKI header preceding a 32-byte Ed25519 public key.
    private static let ed25519SPKIPrefix = Data([
        0x30, 0x2A, 0x30, 0x05, 0x06, 0x03, 0x2B, 0x65,
        0x70, 0x03, 0x21, 0x00
    ])

    public static func wrapEd25519SeedAsPKCS8(_ rawSeed: Data) -> Data {
        var out = ed25519PKCS8Prefix
        out.append(rawSeed)
        return out
    }

    public static func inspect(pkcs8DER: Data) -> PasskeyKeyInspection {
        let parsed = parsePKCS8Structure(pkcs8DER)
        let algorithm = detectAlgorithm(parsed: parsed, pkcs8DER: pkcs8DER)
        let spkiDER = derivePublicKeySPKIDER(algorithm: algorithm, parsed: parsed, pkcs8DER: pkcs8DER)
        let spkiPEM = spkiDER?.pemEncoded(label: "PUBLIC KEY")
        let fingerprint = spkiDER.map { Data(SHA256.hash(data: $0)).colonSeparatedHexFingerprint }

        return PasskeyKeyInspection(
            algorithm: algorithm,
            pkcs8DER: pkcs8DER,
            privateKeyPEM: pkcs8DER.pemEncoded(label: "PRIVATE KEY"),
            privateKeyBase64URL: pkcs8DER.base64URLEncodedString,
            publicKeySPKIPEM: spkiPEM,
            publicKeyFingerprintSHA256: fingerprint,
            rawKeyByteCount: pkcs8DER.count
        )
    }

    /// Extracts an inner `RSAPrivateKey` PKCS#1 DER blob from a PKCS#8 RSA key.
    public static func extractRSAPKCS1PrivateKey(from pkcs8DER: Data) -> Data? {
        guard let parsed = parsePKCS8Structure(pkcs8DER),
              parsed.algorithmOID == oidRSA else {
            return nil
        }
        return parsed.privateKeyOctets
    }

    /// Extracts the 32-byte raw seed from an Ed25519 PKCS#8 DER key.
    public static func extractEd25519Seed(from pkcs8DER: Data) -> Data? {
        guard let parsed = parsePKCS8Structure(pkcs8DER),
              parsed.algorithmOID == oidEd25519 else {
            return nil
        }
        var inner = DERReader(parsed.privateKeyOctets)
        if let innerOctets = try? inner.readTLV(expectedTag: 0x04), innerOctets.count == 32 {
            return innerOctets
        }
        if parsed.privateKeyOctets.count == 32 {
            return parsed.privateKeyOctets
        }
        return nil
    }

    /// Extracts the raw private scalar from an EC `ECPrivateKey` (RFC 5915) inside PKCS#8.
    public static func extractECPrivateScalar(from pkcs8DER: Data) -> Data? {
        guard let parsed = parsePKCS8Structure(pkcs8DER),
              parsed.algorithmOID == oidECPublicKey else {
            return nil
        }
        var ecReader = DERReader(parsed.privateKeyOctets)
        guard let seq = try? ecReader.readTLV(expectedTag: 0x30) else { return nil }
        var body = DERReader(seq)
        guard (try? body.readTLV(expectedTag: 0x02)) != nil, // version
              let scalar = try? body.readTLV(expectedTag: 0x04) else {
            return nil
        }
        return scalar
    }

    // MARK: - Internal Parsing

    private struct ParsedPKCS8 {
        let algorithmOID: String
        let parameterOID: String?
        let privateKeyOctets: Data
    }

    private static func parsePKCS8Structure(_ der: Data) -> ParsedPKCS8? {
        var top = DERReader(der)
        guard let rootContent = try? top.readTLV(expectedTag: 0x30) else { return nil }
        var root = DERReader(rootContent)

        // version INTEGER
        guard (try? root.readTLV(expectedTag: 0x02)) != nil else { return nil }
        // privateKeyAlgorithm SEQUENCE
        guard let algSeqData = try? root.readTLV(expectedTag: 0x30) else { return nil }
        var algSeq = DERReader(algSeqData)
        guard let algOIDBytes = try? algSeq.readTLV(expectedTag: 0x06),
              let algOID = decodeOID(algOIDBytes) else {
            return nil
        }

        var paramOID: String?
        if !algSeq.isAtEnd, let (tag, value) = try? algSeq.readAnyTLV(), tag == 0x06 {
            paramOID = decodeOID(value)
        }

        // privateKey OCTET STRING
        guard let privateKeyOctets = try? root.readTLV(expectedTag: 0x04) else { return nil }

        return ParsedPKCS8(
            algorithmOID: algOID,
            parameterOID: paramOID,
            privateKeyOctets: privateKeyOctets
        )
    }

    private static func detectAlgorithm(parsed: ParsedPKCS8?, pkcs8DER: Data) -> PasskeyAlgorithm {
        if let parsed {
            switch parsed.algorithmOID {
            case oidECPublicKey:
                switch parsed.parameterOID {
                case oidP256: return .es256
                case oidP384: return .es384
                case oidP521: return .es512
                default: return .unknown(oid: parsed.parameterOID ?? parsed.algorithmOID)
                }
            case oidEd25519:
                return .edDSA
            case oidRSA:
                let bitSize = rsaKeyBitSize(pkcs1: parsed.privateKeyOctets)
                return .rs256(bitSize: bitSize)
            default:
                return .unknown(oid: parsed.algorithmOID)
            }
        }

        // Fallback CryptoKit probing if ASN.1 wrapper differs slightly.
        if (try? P256.Signing.PrivateKey(derRepresentation: pkcs8DER)) != nil { return .es256 }
        if (try? P384.Signing.PrivateKey(derRepresentation: pkcs8DER)) != nil { return .es384 }
        if (try? P521.Signing.PrivateKey(derRepresentation: pkcs8DER)) != nil { return .es512 }
        return .unknown(oid: nil)
    }

    private static func derivePublicKeySPKIDER(
        algorithm: PasskeyAlgorithm,
        parsed: ParsedPKCS8?,
        pkcs8DER: Data
    ) -> Data? {
        switch algorithm {
        case .es256:
            if let key = try? P256.Signing.PrivateKey(derRepresentation: pkcs8DER) {
                return key.publicKey.derRepresentation
            }
            if let scalar = extractECPrivateScalar(from: pkcs8DER),
               let key = try? P256.Signing.PrivateKey(rawRepresentation: leftPad(scalar, to: 32)) {
                return key.publicKey.derRepresentation
            }
            return nil
        case .es384:
            if let key = try? P384.Signing.PrivateKey(derRepresentation: pkcs8DER) {
                return key.publicKey.derRepresentation
            }
            if let scalar = extractECPrivateScalar(from: pkcs8DER),
               let key = try? P384.Signing.PrivateKey(rawRepresentation: leftPad(scalar, to: 48)) {
                return key.publicKey.derRepresentation
            }
            return nil
        case .es512:
            if let key = try? P521.Signing.PrivateKey(derRepresentation: pkcs8DER) {
                return key.publicKey.derRepresentation
            }
            if let scalar = extractECPrivateScalar(from: pkcs8DER),
               let key = try? P521.Signing.PrivateKey(rawRepresentation: leftPad(scalar, to: 66)) {
                return key.publicKey.derRepresentation
            }
            return nil
        case .edDSA:
            if let seed = extractEd25519Seed(from: pkcs8DER),
               let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) {
                var spki = ed25519SPKIPrefix
                spki.append(key.publicKey.rawRepresentation)
                return spki
            }
            return nil
        case .rs256:
            guard let pkcs1 = parsed?.privateKeyOctets else { return nil }
            let attrs: [String: Any] = [
                kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
            ]
            guard let priv = SecKeyCreateWithData(pkcs1 as CFData, attrs as CFDictionary, nil),
                  let pub = SecKeyCopyPublicKey(priv),
                  let pubPKCS1 = SecKeyCopyExternalRepresentation(pub, nil) as Data? else {
                return nil
            }
            return wrapRSAPKCS1PublicKeyAsSPKI(pubPKCS1)
        case .unknown:
            return nil
        }
    }

    private static func rsaKeyBitSize(pkcs1: Data) -> Int? {
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
        ]
        guard let priv = SecKeyCreateWithData(pkcs1 as CFData, attrs as CFDictionary, nil) else {
            return nil
        }
        return SecKeyGetBlockSize(priv) * 8
    }

    private static func wrapRSAPKCS1PublicKeyAsSPKI(_ pkcs1PublicKey: Data) -> Data {
        // AlgorithmIdentifier for rsaEncryption with NULL parameter
        let algID = Data([
            0x30, 0x0D, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86,
            0xF7, 0x0D, 0x01, 0x01, 0x01, 0x05, 0x00
        ])
        var bitStringContent = Data([0x00])
        bitStringContent.append(pkcs1PublicKey)
        let bitString = derEncodeTLV(tag: 0x03, content: bitStringContent)
        var seqContent = Data()
        seqContent.append(algID)
        seqContent.append(bitString)
        return derEncodeTLV(tag: 0x30, content: seqContent)
    }

    private static func derEncodeTLV(tag: UInt8, content: Data) -> Data {
        var out = Data([tag])
        let len = content.count
        if len < 0x80 {
            out.append(UInt8(len))
        } else {
            var lengthBytes: [UInt8] = []
            var remaining = len
            while remaining > 0 {
                lengthBytes.insert(UInt8(remaining & 0xFF), at: 0)
                remaining >>= 8
            }
            out.append(0x80 | UInt8(lengthBytes.count))
            out.append(contentsOf: lengthBytes)
        }
        out.append(content)
        return out
    }

    public static func leftPad(_ data: Data, to length: Int) -> Data {
        if data.count == length { return data }
        if data.count > length {
            return Data(data.suffix(length))
        }
        return Data(repeating: 0, count: length - data.count) + data
    }

    private static func decodeOID(_ bytes: Data) -> String? {
        guard let first = bytes.first else { return nil }
        var components: [UInt64] = [UInt64(first / 40), UInt64(first % 40)]
        var current: UInt64 = 0
        var hasContinuation = false
        for byte in bytes.dropFirst() {
            current = (current << 7) | UInt64(byte & 0x7F)
            if (byte & 0x80) == 0 {
                components.append(current)
                current = 0
                hasContinuation = false
            } else {
                hasContinuation = true
            }
        }
        guard !hasContinuation else { return nil }
        return components.map(String.init).joined(separator: ".")
    }
}

private struct DERReader {
    enum Error: Swift.Error {
        case truncated
        case unexpectedTag
        case unsupportedLength
    }

    private let bytes: [UInt8]
    private var offset: Int = 0

    init(_ data: Data) {
        self.bytes = Array(data)
    }

    var isAtEnd: Bool { offset >= bytes.count }

    mutating func readTLV(expectedTag: UInt8) throws -> Data {
        let (tag, content) = try readAnyTLV()
        guard tag == expectedTag else { throw Error.unexpectedTag }
        return content
    }

    mutating func readAnyTLV() throws -> (UInt8, Data) {
        guard offset < bytes.count else { throw Error.truncated }
        let tag = bytes[offset]
        offset += 1

        guard offset < bytes.count else { throw Error.truncated }
        let firstLen = bytes[offset]
        offset += 1

        let length: Int
        if firstLen < 0x80 {
            length = Int(firstLen)
        } else {
            let count = Int(firstLen & 0x7F)
            guard count > 0, count <= 4, offset + count <= bytes.count else {
                throw Error.unsupportedLength
            }
            var acc = 0
            for _ in 0..<count {
                acc = (acc << 8) | Int(bytes[offset])
                offset += 1
            }
            length = acc
        }

        guard offset + length <= bytes.count else { throw Error.truncated }
        let slice = Data(bytes[offset..<(offset + length)])
        offset += length
        return (tag, slice)
    }
}
