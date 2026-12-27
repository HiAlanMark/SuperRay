import Foundation
import LocalAuthentication

@MainActor
public final class BiometricPrivacyService {
    public static let shared = BiometricPrivacyService()

    private var unlockedUntil: Date?
    private let graceWindowSeconds: TimeInterval = 60

    private init() {}

    public func invalidateGraceSession() {
        unlockedUntil = nil
    }

    public var biometryDisplayName: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return tr("面容 ID")
        case .touchID:
            return tr("触控 ID")
        case .opticID:
            return "Optic ID"
        case .none:
            #if os(macOS)
            return tr("触控 ID / 系统密码")
            #else
            return tr("面容 ID / 触控 ID")
            #endif
        @unknown default:
            return tr("生物识别")
        }
    }

    public var biometrySymbolName: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .opticID:
            return "opticid"
        case .none:
            #if os(macOS)
            return "touchid"
            #else
            return "faceid"
            #endif
        @unknown default:
            return "lock.shield"
        }
    }

    public func canEvaluateOwnerAuthentication() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    public func authenticate(reason: String, bypassGraceWindow: Bool = false) async -> Bool {
        if !bypassGraceWindow, let until = unlockedUntil, Date() < until {
            return true
        }

        let context = LAContext()
        context.localizedCancelTitle = tr("取消")

        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            return false
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: reason
            )
            if success {
                unlockedUntil = Date().addingTimeInterval(graceWindowSeconds)
            }
            return success
        } catch {
            return false
        }
    }
}
