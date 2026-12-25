import Foundation

public enum Base64URL {
    /// RFC 4648 Section 5 Base64URL encoding without padding.
    public static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Decodes Base64URL (padded or unpadded) and also tolerates standard Base64.
    public static func decode(_ string: String) -> Data? {
        let stripped = string.filter { !$0.isWhitespace }
        var normalized = stripped
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = normalized.count % 4
        if remainder == 1 {
            return nil
        }
        if remainder > 0 {
            normalized.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: normalized)
    }
}

public extension Data {
    var base64URLEncodedString: String {
        Base64URL.encode(self)
    }

    var lowercaseHexString: String {
        map { String(format: "%02x", $0) }.joined()
    }

    var colonSeparatedHexFingerprint: String {
        map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    func pemEncoded(label: String) -> String {
        let base64 = base64EncodedString()
        var lines: [String] = ["-----BEGIN \(label)-----"]
        var index = base64.startIndex
        while index < base64.endIndex {
            let next = base64.index(index, offsetBy: 64, limitedBy: base64.endIndex) ?? base64.endIndex
            lines.append(String(base64[index..<next]))
            index = next
        }
        lines.append("-----END \(label)-----")
        return lines.joined(separator: "\n") + "\n"
    }
}
