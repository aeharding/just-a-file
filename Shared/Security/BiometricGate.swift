import Foundation
import LocalAuthentication

public enum AuthenticationAvailability: Sendable {
    case faceID
    case touchID
    case opticID
    case devicePasscode
    case unavailable

    public var label: String {
        switch self {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        case .devicePasscode: return "Device Passcode"
        case .unavailable: return "Unlock Vault"
        }
    }

    public var symbolName: String {
        switch self {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        case .devicePasscode: return "lock.open.fill"
        case .unavailable: return "lock.open.fill"
        }
    }
}

public enum AutoLockTimeout: Int, CaseIterable, Identifiable, Sendable {
    case immediate = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .immediate: return "Immediately"
        case .oneMinute: return "After 1 Minute"
        case .fiveMinutes: return "After 5 Minutes"
        case .fifteenMinutes: return "After 15 Minutes"
        }
    }
}

public enum BiometricGate {
    public static func currentAvailability() -> AuthenticationAvailability {
        let context = LAContext()
        var error: NSError?
        let canEvaluate = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        guard canEvaluate else {
            return .unavailable
        }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        case .none: return .devicePasscode
        @unknown default: return .devicePasscode
        }
    }

    public static func authenticate(reason: String) async throws -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            if let laError = error as? LAError,
               laError.code == .passcodeNotSet || laError.code == .biometryNotAvailable || laError.code == .biometryNotEnrolled {
                // Allow access when the host environment (such as a simulator) has no passcode configured.
                return true
            }
            if let error {
                throw error
            }
            return true
        }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }
}
