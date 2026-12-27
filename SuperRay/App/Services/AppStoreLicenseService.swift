import CryptoKit
import Foundation
import Observation
import Security
import StoreKit

// MARK: - StoreKit 2 Periodic Silent Verification, Seat-Limit & Anti-Tamper License Service

public enum AppStorePurchaseAuthorizationState: Equatable, Sendable {
    /// Checking StoreKit 2 JWS receipt & runtime integrity.
    case checking
    /// Cryptographically verified by Apple Root CA (`StoreKit.AppTransaction.shared` == `.verified`) for `com.superray.app`.
    case verifiedPaidPurchase(
        environmentLabel: String,
        originalVersion: String,
        originalPurchaseDate: Date,
        signedDate: Date
    )
    /// Running in authorized local owner development/debug build (when `simulateUnlicensed` is OFF).
    case developerBuildAuthorized(note: String)
    /// Receipt signature failed, binary/dylib/code-signature was tampered, or purchase exceeded max device seats.
    case invalidOrTamperedReceipt(reason: String)
    /// No valid App Store purchase receipt found (or purchase was refunded / iCloud account drifted without renewal).
    case unpurchased(reason: String)

    public var isAuthorizedToUseCore: Bool {
        switch self {
        case .verifiedPaidPurchase, .developerBuildAuthorized:
            return true
        case .checking, .invalidOrTamperedReceipt, .unpurchased:
            return false
        }
    }

    public var isVerifiedAppStoreReceipt: Bool {
        if case .verifiedPaidPurchase = self { return true }
        return false
    }
}

@MainActor
@Observable
public final class AppStoreLicenseManager {
    /// Silent background heartbeat cadence (every 4 hours while app or resident menu bar is alive).
    public static let silentPeriodicCheckIntervalSeconds: TimeInterval = 4 * 3600
    /// Foreground resume silent re-verification threshold (every 30 minutes).
    public static let foregroundRecheckThresholdSeconds: TimeInterval = 30 * 60
    /// Pre-connect freshness threshold (re-verifies before starting a tunnel if last check > 1 hour ago).
    public static let preConnectFreshnessSeconds: TimeInterval = 3600
    /// Offline cloud-seat lease grace period (72 hours) so flights/offline networks never interrupt normal users.
    private static let cloudSeatOfflineGraceSeconds: TimeInterval = 72 * 3600

    public private(set) var state: AppStorePurchaseAuthorizationState = .checking
    public private(set) var isRefreshingReceipt: Bool = false
    public private(set) var lastVerificationErrorText: String? = nil
    public private(set) var lastVerifiedAt: Date? = nil

    /// Invoked whenever a periodic silent check, refund notification, tampering scan, or seat-limit breach invalidates authorization.
    public var onAuthorizationRevoked: ((String) -> Void)?

    /// Allows the developer to simulate the exact unlicensed App Store paywall/block experience in local builds.
    public var simulateUnlicensedInDevMode: Bool = false {
        didSet {
            UserDefaults.standard.set(simulateUnlicensedInDevMode, forKey: Self.simulateDefaultsKey)
            if simulateUnlicensedInDevMode {
                SuperRaySecuritySeal.clearAuthorizationLease()
            }
            Task { await verifyLocalAppTransaction(interactiveRefresh: false) }
        }
    }

    private static let simulateDefaultsKey = "superray.license.simulate_unlicensed_dev"
    private static let boundICloudHashKey = "superray.license.bound_icloud_hash.v1"
    private static let lastCloudSeatOKKey = "superray.license.cloud_seat_verified_at.v1"
    private static let cloudSeatBlockedReasonKey = "superray.license.cloud_seat_blocked_reason.v1"

    private var periodicHeartbeatTask: Task<Void, Never>?
    private var transactionUpdatesTask: Task<Void, Never>?

    public init() {
        SuperRaySecuritySeal.armAntiDebuggerIfDistribution()
        self.simulateUnlicensedInDevMode = UserDefaults.standard.bool(forKey: Self.simulateDefaultsKey)
        startContinuousBackgroundWatchers()
    }

    /// True ONLY for local owner Xcode Debug / Simulator / explicit `SUPERRAY_LOCAL_DEV_PREVIEW` test builds.
    /// NEVER true on App Store archives, TestFlight builds, or ad-hoc re-signed (`codesign -fs -`) cracked binaries!
    public var isOwnerDevelopmentBuild: Bool {
        guard Bundle.main.bundleIdentifier == SuperRayConstants.appBundleID else {
            return false
        }
        if ProcessInfo.processInfo.environment["SUPERRAY_FORCE_STRICT_APPSTORE_CHECK"] == "1" {
            return false
        }

        #if targetEnvironment(simulator)
        return true
        #elseif DEBUG
        return isSignedByOwnerOrAdHocLocal()
        #elseif SUPERRAY_LOCAL_DEV_PREVIEW
        return isLocalOwnerUnsignedOrDevelopmentSignedPreview()
        #else
        // Official Release / App Store / Mac App Store Archive:
        // Ad-hoc unsigned (`teamID == nil`) or foreign Team ID re-signed cracks ALWAYS return FALSE!
        return isStrictlyOwnerDevelopmentSignedWithGetTaskAllow()
        #endif
    }

    // MARK: - Continuous Silent Background Periodic Heartbeat & StoreKit Refund Watcher

    private func startContinuousBackgroundWatchers() {
        if periodicHeartbeatTask == nil {
            periodicHeartbeatTask = Task { [weak self] in
                let intervalNs = UInt64(Self.silentPeriodicCheckIntervalSeconds * 1_000_000_000)
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: intervalNs)
                    guard !Task.isCancelled, let self else { break }
                    let ok = await self.verifyLocalAppTransaction(interactiveRefresh: false)
                    if !ok {
                        self.onAuthorizationRevoked?(self.lastVerificationErrorText ?? tr("正版授权复核未通过"))
                    }
                }
            }
        }

        if transactionUpdatesTask == nil {
            transactionUpdatesTask = Task { [weak self] in
                for await update in StoreKit.Transaction.updates {
                    guard !Task.isCancelled, let self else { break }
                    if case let .verified(tx) = update, tx.revocationDate != nil {
                        SuperRaySecuritySeal.clearAuthorizationLease()
                        let reason = tr("检测到该笔 App Store 购买已发生退款或被 Apple 吊销，正版授权已自动失效。")
                        self.state = .unpurchased(reason: reason)
                        self.lastVerificationErrorText = reason
                        self.onAuthorizationRevoked?(reason)
                        await tx.finish()
                    } else {
                        _ = await self.verifyLocalAppTransaction(interactiveRefresh: false)
                    }
                }
            }
        }
    }

    /// Silent re-check called on foreground resume so long-running sessions cannot bypass periodic verification.
    public func silentReverifyOnForegroundIfNeeded() async {
        if let tamper = SuperRaySecuritySeal.detectRuntimeTampering(expectedBundleID: SuperRayConstants.appBundleID) {
            invalidateImmediately(tamperReason: tamper)
            return
        }
        if let last = lastVerifiedAt,
           Date().timeIntervalSince(last) < Self.foregroundRecheckThresholdSeconds,
           state.isAuthorizedToUseCore,
           SuperRaySecuritySeal.verifyActiveAuthorizationLease() {
            return
        }
        let ok = await verifyLocalAppTransaction(interactiveRefresh: false)
        if !ok {
            onAuthorizationRevoked?(lastVerificationErrorText ?? tr("正版授权复核未通过"))
        }
    }

    /// Evaluates StoreKit 2 JWS signature, runtime anti-crack integrity, iCloud account consistency, and cloud device-seat limit.
    @discardableResult
    public func verifyLocalAppTransaction(interactiveRefresh: Bool = false) async -> Bool {
        // 0. Runtime Anti-Tamper, Anti-Dylib-Injection, Anti-Debugger & Code Signature Check
        if let tamper = SuperRaySecuritySeal.detectRuntimeTampering(expectedBundleID: SuperRayConstants.appBundleID) {
            invalidateImmediately(tamperReason: tamper)
            return false
        }

        // 1. Developer simulation switch (for previewing the unlicensed gate screen locally)
        if isOwnerDevelopmentBuild && simulateUnlicensedInDevMode && !interactiveRefresh {
            SuperRaySecuritySeal.clearAuthorizationLease()
            let reason = tr("当前处于「未购买拦截状态」模拟预览模式，所有代理连接已锁定。")
            state = .unpurchased(reason: reason)
            lastVerificationErrorText = nil
            return false
        }

        if interactiveRefresh {
            isRefreshingReceipt = true
        }
        defer {
            if interactiveRefresh {
                isRefreshingReceipt = false
            }
        }

        // 2. StoreKit 2 Cryptographic JWS + Hardware Device GUID Verification
        do {
            let verificationResult: VerificationResult<StoreKit.AppTransaction>
            if interactiveRefresh {
                verificationResult = try await StoreKit.AppTransaction.refresh()
            } else {
                verificationResult = try await Self.fetchSharedAppTransactionWithTimeout(seconds: 3.5)
            }

            switch verificationResult {
            case let .verified(appTx):
                guard appTx.bundleID == SuperRayConstants.appBundleID else {
                    SuperRaySecuritySeal.clearAuthorizationLease()
                    let msg = trFormat("购买凭证所属应用不匹配（%@），无法通过正版授权核验。", appTx.bundleID)
                    state = .invalidOrTamperedReceipt(reason: msg)
                    lastVerificationErrorText = msg
                    return false
                }

                // 3. Detect iCloud account swap after borrowing someone else's Apple ID (requires interactive App Store refresh if iCloud identity changed!)
                let currentICloudHash = Self.currentICloudIdentityFingerprint()
                if interactiveRefresh {
                    Self.bindICloudIdentityFingerprint(currentICloudHash)
                    UserDefaults.standard.removeObject(forKey: Self.cloudSeatBlockedReasonKey)
                } else if let previousHash = UserDefaults.standard.string(forKey: Self.boundICloudHashKey),
                          !previousHash.isEmpty,
                          let currentICloudHash,
                          previousHash != currentICloudHash {
                    SuperRaySecuritySeal.clearAuthorizationLease()
                    let msg = tr("检测到当前设备的 Apple 账号状态已变更，请点击「刷新并验证购买凭证」重新核验正版归属。")
                    state = .unpurchased(reason: msg)
                    lastVerificationErrorText = msg
                    return false
                } else if UserDefaults.standard.string(forKey: Self.boundICloudHashKey) == nil,
                          let currentICloudHash {
                    Self.bindICloudIdentityFingerprint(currentICloudHash)
                }

                // 4. Silent Cloud Device-Seat Heartbeat (Enforces Max 5 Hardware Devices per Apple `appTransactionID` against 10~20 person account sharing!)
                let rawJWS = verificationResult.jwsRepresentation
                let txID = appTx.appTransactionID
                let seatOutcome = await verifyCloudDeviceSeatHeartbeat(
                    appTransactionID: txID,
                    rawJWS: rawJWS,
                    environmentRaw: appTx.environment.rawValue
                )
                if case let .rejectedSeatLimitOrRevoked(seatReason) = seatOutcome {
                    SuperRaySecuritySeal.clearAuthorizationLease()
                    UserDefaults.standard.set(seatReason, forKey: Self.cloudSeatBlockedReasonKey)
                    state = .unpurchased(reason: seatReason)
                    lastVerificationErrorText = seatReason
                    return false
                }

                if simulateUnlicensedInDevMode {
                    simulateUnlicensedInDevMode = false
                }

                // 5. Issue fresh 12-hour hardware-bound HMAC lease for dual-process Tunnel verification
                SuperRaySecuritySeal.writeAuthorizationLease(transactionRef: txID)
                lastVerifiedAt = Date()

                let envText = Self.describeEnvironment(appTx.environment)
                state = .verifiedPaidPurchase(
                    environmentLabel: envText,
                    originalVersion: appTx.originalAppVersion,
                    originalPurchaseDate: appTx.originalPurchaseDate,
                    signedDate: appTx.signedDate
                )
                lastVerificationErrorText = nil
                return true

            case let .unverified(unverifiedTx, verificationError):
                SuperRaySecuritySeal.clearAuthorizationLease()
                let detail: String
                if unverifiedTx.bundleID != SuperRayConstants.appBundleID {
                    detail = tr("购买凭证包名与本应用不一致")
                } else {
                    detail = Self.describeVerificationError(verificationError)
                }
                state = .invalidOrTamperedReceipt(reason: detail)
                lastVerificationErrorText = detail
                return false
            }
        } catch {
            if isOwnerDevelopmentBuild && !simulateUnlicensedInDevMode {
                SuperRaySecuritySeal.writeAuthorizationLease(transactionRef: "owner-dev-preview")
                lastVerifiedAt = Date()
                state = .developerBuildAuthorized(
                    note: tr("本地开发测试构建（正式上架归档包将自动强制要求 App Store 购买凭证）")
                )
                if interactiveRefresh {
                    lastVerificationErrorText = tr("当前为本地开发构建且未启用 StoreKit 测试配置，未从 App Store 获取到线上收据。")
                }
                return true
            }

            SuperRaySecuritySeal.clearAuthorizationLease()
            let errMsg = tr("未在本设备检测到当前 Apple ID 的 App Store 有效购买记录。请使用已购买 SuperRay 的 Apple ID 登录 App Store 后点击「刷新并验证购买凭证」，或前往 App Store 购买正版。")
            state = .unpurchased(reason: errMsg)
            lastVerificationErrorText = error.localizedDescription
            return false
        }
    }

    /// Gatekeeper called before starting any VPN / System Proxy / Tunnel connection.
    /// Re-verifies automatically if runtime integrity fails, cryptographic lease expired, or last check > 1 hour ago.
    @inline(__always)
    public func ensureAuthorizedForConnection() async -> Bool {
        if let tamper = SuperRaySecuritySeal.detectRuntimeTampering(expectedBundleID: SuperRayConstants.appBundleID) {
            invalidateImmediately(tamperReason: tamper)
            return false
        }
        if isOwnerDevelopmentBuild && simulateUnlicensedInDevMode {
            return false
        }
        if state.isAuthorizedToUseCore,
           let last = lastVerifiedAt,
           Date().timeIntervalSince(last) < Self.preConnectFreshnessSeconds,
           SuperRaySecuritySeal.verifyActiveAuthorizationLease() {
            return true
        }
        return await verifyLocalAppTransaction(interactiveRefresh: false)
    }

    private func invalidateImmediately(tamperReason: String) {
        SuperRaySecuritySeal.clearAuthorizationLease()
        let msg = trFormat("检测到客户端签名或运行环境异常（%@），请从 Apple App Store 下载官方正版 SuperRay。", tamperReason)
        state = .invalidOrTamperedReceipt(reason: msg)
        lastVerificationErrorText = msg
        onAuthorizationRevoked?(msg)
    }

    // MARK: - Cloud Device-Seat Limit Heartbeat (`appTransactionID` -> Max 5 Hardware Devices)

    private enum CloudSeatOutcome {
        case authorized
        case offlineOrEndpointNotLiveGrace
        case rejectedSeatLimitOrRevoked(String)
    }

    private struct SeatHeartbeatRequest: Encodable {
        let bundleID: String
        let appTransactionID: String
        let deviceFingerprint: String
        let platform: String
        let appVersion: String
        let environment: String
        let maxSeats: Int
        let jwsTransaction: String
    }

    private struct SeatHeartbeatResponse: Decodable {
        let allowed: Bool
        let activeDevices: Int?
        let maxDevices: Int?
        let code: String?
        let message: String?
    }

    private func verifyCloudDeviceSeatHeartbeat(
        appTransactionID: String,
        rawJWS: String,
        environmentRaw: String
    ) async -> CloudSeatOutcome {
        guard let url = URL(string: SuperRayConstants.licenseSeatHeartbeatURLString) else {
            return .offlineOrEndpointNotLiveGrace
        }

        #if os(macOS)
        let platformName = "macOS"
        #else
        let platformName = "iOS"
        #endif

        let payload = SeatHeartbeatRequest(
            bundleID: SuperRayConstants.appBundleID,
            appTransactionID: appTransactionID,
            deviceFingerprint: SuperRaySecuritySeal.hardwareDeviceFingerprint(),
            platform: platformName,
            appVersion: SuperRayConstants.appVersion,
            environment: environmentRaw,
            maxSeats: SuperRayConstants.maxDevicesPerPurchase,
            jwsTransaction: rawJWS
        )

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 4.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("SuperRay/\(SuperRayConstants.appVersion)", forHTTPHeaderField: "User-Agent")
        req.httpBody = try? JSONEncoder().encode(payload)

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return evaluateSeatOfflineGrace()
            }

            if (200...299).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(SeatHeartbeatResponse.self, from: data) {
                if decoded.allowed {
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCloudSeatOKKey)
                    UserDefaults.standard.removeObject(forKey: Self.cloudSeatBlockedReasonKey)
                    return .authorized
                } else {
                    let maxN = decoded.maxDevices ?? SuperRayConstants.maxDevicesPerPurchase
                    let msg = trFormat(
                        "该 App Store 购买账号绑定的设备数量已超出上限（最多支持 %lld 台个人设备），禁止多人共享账号使用。请使用您本人的 Apple ID 独立购买正版。",
                        maxN
                    )
                    return .rejectedSeatLimitOrRevoked(msg)
                }
            } else if http.statusCode == 403 || http.statusCode == 429 {
                if let decoded = try? JSONDecoder().decode(SeatHeartbeatResponse.self, from: data),
                   decoded.allowed == false {
                    let maxN = decoded.maxDevices ?? SuperRayConstants.maxDevicesPerPurchase
                    let msg = trFormat(
                        "该 App Store 购买账号绑定的设备数量已超出上限（最多支持 %lld 台个人设备），禁止多人共享账号使用。请使用您本人的 Apple ID 独立购买正版。",
                        maxN
                    )
                    return .rejectedSeatLimitOrRevoked(msg)
                }
            }
            // Endpoint not deployed yet (404 / 502) or transient network error -> honor local Apple Root CA JWS
            return evaluateSeatOfflineGrace()
        } catch {
            return evaluateSeatOfflineGrace()
        }
    }

    private func evaluateSeatOfflineGrace() -> CloudSeatOutcome {
        // If this device was previously explicitly blocked for exceeding the 5-device seat cap, do not allow airplane-mode bypass!
        if let blocked = UserDefaults.standard.string(forKey: Self.cloudSeatBlockedReasonKey), !blocked.isEmpty {
            let lastOK = UserDefaults.standard.double(forKey: Self.lastCloudSeatOKKey)
            if lastOK == 0 || Date().timeIntervalSince1970 - lastOK > Self.cloudSeatOfflineGraceSeconds {
                return .rejectedSeatLimitOrRevoked(blocked)
            }
        }
        return .offlineOrEndpointNotLiveGrace
    }

    // MARK: - iCloud Ubiquity Identity Drift Helpers

    private static func currentICloudIdentityFingerprint() -> String? {
        guard let token = FileManager.default.ubiquityIdentityToken else { return nil }
        guard let archived = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) else {
            return nil
        }
        let digest = SHA256.hash(data: archived)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func bindICloudIdentityFingerprint(_ hash: String?) {
        if let hash, !hash.isEmpty {
            UserDefaults.standard.set(hash, forKey: boundICloudHashKey)
        }
    }

    // MARK: - Timeout & Environment Helpers

    private enum FetchTimeoutError: Error {
        case timedOut
    }

    private static func fetchSharedAppTransactionWithTimeout(seconds: Double) async throws -> VerificationResult<StoreKit.AppTransaction> {
        try await withThrowingTaskGroup(of: VerificationResult<StoreKit.AppTransaction>.self) { group in
            group.addTask {
                try await StoreKit.AppTransaction.shared
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw FetchTimeoutError.timedOut
            }
            guard let first = try await group.next() else {
                throw FetchTimeoutError.timedOut
            }
            group.cancelAll()
            return first
        }
    }

    private static func describeEnvironment(_ env: StoreKit.AppStore.Environment) -> String {
        if env == .production {
            return tr("App Store 正式版")
        } else if env == .sandbox {
            return tr("App Store 沙盒 / TestFlight")
        } else if env == .xcode {
            return tr("Xcode StoreKit 测试环境")
        }
        return env.rawValue
    }

    private static func describeVerificationError(_ error: VerificationResult<StoreKit.AppTransaction>.VerificationError) -> String {
        switch error {
        case .revokedCertificate:
            return tr("购买签发证书已被吊销，请重新从 App Store 下载")
        case .invalidCertificateChain:
            return tr("购买凭证证书链校验失败，非 Apple 官方签发")
        case .invalidDeviceVerification:
            return tr("购买凭证与当前苹果设备硬件标识不匹配，禁止跨机拷贝安装包")
        case .invalidEncoding:
            return tr("购买凭证数据编码损坏")
        case .invalidSignature:
            return tr("购买凭证数字签名无效（疑似被篡改）")
        case .missingRequiredProperties:
            return tr("购买凭证缺少必要的授权字段")
        @unknown default:
            return tr("购买凭证未通过 Apple 安全校验")
        }
    }

    // MARK: - Code Signature Provenance Inspection

    private func isSignedByOwnerOrAdHocLocal() -> Bool {
        #if os(macOS)
        let info = inspectMacCodeSignature()
        if let team = info.teamID {
            return team == SuperRayConstants.officialDeveloperTeamID && info.hasGetTaskAllow
        }
        return true
        #else
        return inspectIOSDevelopmentProvisioning(requireOwnerTeam: true)
        #endif
    }

    private func isLocalOwnerUnsignedOrDevelopmentSignedPreview() -> Bool {
        #if os(macOS)
        let masReceiptURL = Bundle.main.bundleURL
            .appendingPathComponent("Contents/_MASReceipt/receipt", isDirectory: false)
        if FileManager.default.fileExists(atPath: masReceiptURL.path) {
            return false
        }
        let info = inspectMacCodeSignature()
        if let team = info.teamID {
            return team == SuperRayConstants.officialDeveloperTeamID && info.hasGetTaskAllow
        }
        return true
        #else
        return inspectIOSDevelopmentProvisioning(requireOwnerTeam: true)
        #endif
    }

    private func isStrictlyOwnerDevelopmentSignedWithGetTaskAllow() -> Bool {
        #if os(macOS)
        let masReceiptURL = Bundle.main.bundleURL
            .appendingPathComponent("Contents/_MASReceipt/receipt", isDirectory: false)
        if FileManager.default.fileExists(atPath: masReceiptURL.path) {
            return false
        }
        let info = inspectMacCodeSignature()
        // NEVER accept `teamID == nil` (ad-hoc re-signed crack) in production Release builds!
        guard let team = info.teamID else { return false }
        return team == SuperRayConstants.officialDeveloperTeamID && info.hasGetTaskAllow
        #else
        return inspectIOSDevelopmentProvisioning(requireOwnerTeam: true)
        #endif
    }

    #if os(macOS)
    private func inspectMacCodeSignature() -> (teamID: String?, hasGetTaskAllow: Bool) {
        var selfCode: SecCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode else {
            return (nil, false)
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, [], &staticCode) == errSecSuccess, let staticCode else {
            return (nil, false)
        }
        var cfInfo: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &cfInfo) == errSecSuccess,
              let dict = cfInfo as? [String: Any] else {
            return (nil, false)
        }
        let teamID = dict[kSecCodeInfoTeamIdentifier as String] as? String
        let entitlements = dict[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        let getTaskAllow = (entitlements?["com.apple.security.get-task-allow"] as? Bool) ?? false
        return (teamID, getTaskAllow)
    }
    #else
    private func inspectIOSDevelopmentProvisioning(requireOwnerTeam: Bool) -> Bool {
        guard let provPath = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let rawData = try? Data(contentsOf: URL(fileURLWithPath: provPath)),
              let latin = String(data: rawData, encoding: .isoLatin1),
              let plistStart = latin.range(of: "<?xml"),
              let plistEnd = latin.range(of: "</plist>") else {
            return false
        }
        let xmlSlice = String(latin[plistStart.lowerBound..<plistEnd.upperBound])
        guard let xmlData = xmlSlice.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: xmlData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else {
            return false
        }
        let getTaskAllow = (entitlements["get-task-allow"] as? Bool) ?? false
        guard getTaskAllow else { return false }

        if requireOwnerTeam {
            let teams = plist["TeamIdentifier"] as? [String] ?? []
            return teams.contains(SuperRayConstants.officialDeveloperTeamID)
        }
        return true
    }
    #endif
}
