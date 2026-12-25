import Foundation

/// Minimal deterministic RFC 8949 CBOR encoder used for WebAuthn COSE_Key
/// and attestationObject serialization with zero third-party dependencies.
public enum CBORValue: Sendable {
    case unsigned(UInt64)
    case negative(Int64) // negative integer value (must be < 0)
    case bytes(Data)
    case text(String)
    case array([CBORValue])
    case map([(CBORValue, CBORValue)])

    public static func int(_ value: Int) -> CBORValue {
        if value >= 0 {
            return .unsigned(UInt64(value))
        } else {
            return .negative(Int64(value))
        }
    }

    public func encode() -> Data {
        var out = Data()
        encode(into: &out)
        return out
    }

    private func encode(into out: inout Data) {
        switch self {
        case .unsigned(let value):
            Self.writeHeader(majorType: 0, argument: value, into: &out)
        case .negative(let value):
            precondition(value < 0, "CBOR negative value must be < 0")
            let encoded = UInt64(-(value + 1))
            Self.writeHeader(majorType: 1, argument: encoded, into: &out)
        case .bytes(let data):
            Self.writeHeader(majorType: 2, argument: UInt64(data.count), into: &out)
            out.append(data)
        case .text(let string):
            let utf8 = Data(string.utf8)
            Self.writeHeader(majorType: 3, argument: UInt64(utf8.count), into: &out)
            out.append(utf8)
        case .array(let elements):
            Self.writeHeader(majorType: 4, argument: UInt64(elements.count), into: &out)
            for element in elements {
                element.encode(into: &out)
            }
        case .map(let pairs):
            // RFC 8949 Section 4.2.1 canonical ordering: sort keys by encoded byte representation.
            let encodedPairs = pairs.map { ($0.0.encode(), $0.1.encode()) }
                .sorted { lhs, rhs in
                    if lhs.0.count != rhs.0.count {
                        return lhs.0.count < rhs.0.count
                    }
                    return lhs.0.lexicographicallyPrecedes(rhs.0)
                }
            Self.writeHeader(majorType: 5, argument: UInt64(encodedPairs.count), into: &out)
            for (k, v) in encodedPairs {
                out.append(k)
                out.append(v)
            }
        }
    }

    private static func writeHeader(majorType: UInt8, argument: UInt64, into out: inout Data) {
        let prefix = majorType << 5
        if argument < 24 {
            out.append(prefix | UInt8(argument))
        } else if argument <= UInt64(UInt8.max) {
            out.append(prefix | 24)
            out.append(UInt8(argument))
        } else if argument <= UInt64(UInt16.max) {
            out.append(prefix | 25)
            var be = UInt16(argument).bigEndian
            withUnsafeBytes(of: &be) { out.append(contentsOf: $0) }
        } else if argument <= UInt64(UInt32.max) {
            out.append(prefix | 26)
            var be = UInt32(argument).bigEndian
            withUnsafeBytes(of: &be) { out.append(contentsOf: $0) }
        } else {
            out.append(prefix | 27)
            var be = argument.bigEndian
            withUnsafeBytes(of: &be) { out.append(contentsOf: $0) }
        }
    }
}
