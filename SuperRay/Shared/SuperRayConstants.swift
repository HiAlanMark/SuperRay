import CryptoKit
import Darwin
import Foundation
import MachO
import Security
#if os(macOS)
import IOKit
#elseif canImport(UIKit)
import UIKit
#endif

public enum SuperRayConstants {
    public static let appName = "SuperRay"
    public static let appVersion = "1.0.0"

    public static let appBundleID = "com.superray.app"
    public static let officialDeveloperTeamID = "6VPX28436N"
    /// Fill in the 10-digit numeric Apple ID assigned by App Store Connect (e.g. "6740000000") before submitting to Review.
    public static let appStoreNumericAppID = ""
    public static let officialWebsiteURLString = "https://superray.net"
    /// Cloud device-seat verification endpoint (enforces max `maxDevicesPerPurchase` hardware devices per Apple `appTransactionID`).
    public static let licenseSeatHeartbeatURLString = "https://superray.net/api/v1/license/heartbeat"
    public static let maxDevicesPerPurchase: Int = 10
    public static let tunnelBundleID = "com.superray.app.tun"
    public static let widgetBundleID = "com.superray.app.widget"
    public static let appGroupID = "group.com.superray.app"
    public static let urlScheme = "superray"

    public static let proxyHost = "127.0.0.1"
    public static let tunMTU: NSNumber = 1500
    public static let startSnapshotRelativePath = "run/start.json"
    public static let sceneAutomationCatalogRelativePath = "run/scene-automation-catalog.json"
    public static let widgetSnapshotRelativePath = "run/widget-state.json"
    public static let authorizationLeaseRelativePath = "run/auth-lease.seal"

    public static let widgetKind = "com.superray.app.widget.connection"
    public static let controlWidgetKind = "com.superray.app.widget.control"

    #if os(macOS)
    private static let hasSignedMacAppGroupEntitlement: Bool = {
        guard let task = SecTaskCreateFromSelf(nil),
              let raw = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil) as? [String] else {
            return false
        }
        return raw.contains(where: { $0 == appGroupID || $0.hasSuffix(".\(appGroupID)") })
    }()
    #endif

    private static let cachedContainerResolution: (url: URL, isAppGroup: Bool) = {
        var allowAppGroupLookup = true
        #if os(macOS)
        allowAppGroupLookup = hasSignedMacAppGroupEntitlement
        #endif
        if allowAppGroupLookup,
           let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            try? FileManager.default.createDirectory(at: groupURL, withIntermediateDirectories: true)
            if FileManager.default.isWritableFile(atPath: groupURL.path) {
                return (groupURL, true)
            }
        }
        let fallbackBase = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        let fallback = fallbackBase.appendingPathComponent("SuperRayShared", isDirectory: true)
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return (fallback, false)
    }()

    /// Returns the shared App Group container when provisioned and writable, with a safe
    /// Application Support fallback for unsigned Simulator / ad-hoc macOS / local debug runs.
    public static func sharedContainerURL() -> URL {
        try? FileManager.default.createDirectory(at: cachedContainerResolution.url, withIntermediateDirectories: true)
        return cachedContainerResolution.url
    }

    public static func hasAppGroupContainer() -> Bool {
        cachedContainerResolution.isAppGroup
    }

    public static func geodataDirectoryURL() -> URL {
        let dir = sharedContainerURL().appendingPathComponent("dat", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func runtimeDirectoryURL() -> URL {
        let dir = sharedContainerURL().appendingPathComponent("run", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var appStorePurchaseURL: URL {
        let trimmed = appStoreNumericAppID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            #if os(macOS)
            if let url = URL(string: "macappstore://apps.apple.com/app/id\(trimmed)") {
                return url
            }
            #else
            if let url = URL(string: "itms-apps://apps.apple.com/app/id\(trimmed)") {
                return url
            }
            #endif
        }
        #if os(macOS)
        return URL(string: "macappstore://itunes.apple.com/WebObjects/MZStore.woa/wa/search?mt=12&term=SuperRay")
            ?? URL(string: officialWebsiteURLString)!
        #else
        return URL(string: "itms-apps://itunes.apple.com/WebObjects/MZStore.woa/wa/search?term=SuperRay")
            ?? URL(string: officialWebsiteURLString)!
        #endif
    }
}

// MARK: - Cross-Process Anti-Crack Runtime Integrity & Hardware-Bound Cryptographic Lease Seal

public enum SuperRaySecuritySeal {
    /// Rolling cryptographic lease TTL (12 hours). Renewed silently every 4 hours by the background heartbeat monitor.
    public static let leaseValiditySeconds: TimeInterval = 12 * 3600

    private struct LeasePayload: Codable {
        var bundleID: String
        var transactionRef: String
        var deviceHash: String
        var issuedAt: TimeInterval
        var expiresAt: TimeInterval
        var macHex: String
    }

    public static var isDistributionEnforcedBuild: Bool {
        #if DEBUG || targetEnvironment(simulator) || SUPERRAY_LOCAL_DEV_PREVIEW
        return false
        #else
        return true
        #endif
    }

    /// Arms XNU kernel `PT_DENY_ATTACH` dynamically via `dlsym` in distribution builds so `lldb`/`gdb` cannot attach.
    @inline(__always)
    public static func armAntiDebuggerIfDistribution() {
        guard isDistributionEnforcedBuild else { return }
        // Assemble "ptrace" dynamically so static string scanners cannot trivially locate and patch the symbol import.
        let symChars: [UInt8] = [0x70, 0x74, 0x72, 0x61, 0x63, 0x65, 0x00] // "ptrace\0"
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        symChars.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            let cStr = UnsafeRawPointer(base).assumingMemoryBound(to: CChar.self)
            guard let sym = dlsym(rtldDefault, cStr) else { return }
            typealias PtraceFn = @convention(c) (CInt, pid_t, caddr_t?, CInt) -> CInt
            let fn = unsafeBitCast(sym, to: PtraceFn.self)
            _ = fn(31 /* PT_DENY_ATTACH */, 0, nil, 0)
        }
    }

    /// Returns `true` if `P_TRACED` debugger flag is active on the current process in a distribution build.
    @inline(__always)
    public static func isDebuggerAttachedInDistribution() -> Bool {
        guard isDistributionEnforcedBuild else { return false }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let rc = sysctl(&mib, 4, &info, &size, nil, 0)
        guard rc == 0 else { return false }
        return (Int32(info.kp_proc.p_flag) & P_TRACED) != 0
    }

    /// Detects `DYLD_INSERT_LIBRARIES`, hook frameworks (`Frida`, `insert_dylib`, `Substrate`, `ElleKit`), or altered code signatures.
    @inline(__always)
    public static func detectRuntimeTampering(expectedBundleID: String) -> String? {
        let actualID = Bundle.main.bundleIdentifier ?? ""
        if actualID != expectedBundleID {
            return "Bundle identifier mismatch (\(actualID))"
        }

        guard isDistributionEnforcedBuild else { return nil }

        if isDebuggerAttachedInDistribution() {
            return "Runtime debugger attachment detected"
        }

        if let inserted = getenv("DYLD_INSERT_LIBRARIES"), strlen(inserted) > 0 {
            return "Unauthorized DYLD_INSERT_LIBRARIES injection detected"
        }

        let suspiciousTokens = [
            "frida", "cycript", "substrate", "substitute", "ellekit",
            "libhooker", "insert_dylib", "sslkillswitch", "crack",
        ]
        let imageCount = _dyld_image_count()
        for idx in 0..<imageCount {
            guard let rawName = _dyld_get_image_name(idx) else { continue }
            let path = String(cString: rawName).lowercased()
            for token in suspiciousTokens where path.contains(token) {
                return "Unauthorized injected dynamic library detected"
            }
        }

        #if os(macOS)
        if !verifyMacStaticAndDynamicCodeSignature(expectedBundleID: expectedBundleID) {
            return "macOS code signature or Team ID integrity check failed"
        }
        #endif

        return nil
    }

    #if os(macOS)
    @inline(__always)
    private static func verifyMacStaticAndDynamicCodeSignature(expectedBundleID: String) -> Bool {
        // Verify BOTH running process (`SecCodeCopySelf`) AND on-disk bundle (`SecStaticCodeCreateWithPath`)
        // against Apple root anchor + exact Bundle ID (accepts both Mac App Store Apple signature and Developer ID 6VPX28436N).
        let reqString = "identifier \"\(expectedBundleID)\" and (anchor apple or (anchor apple generic and certificate leaf[subject.OU] = \"\(SuperRayConstants.officialDeveloperTeamID)\"))" as CFString
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(reqString, [], &requirement) == errSecSuccess,
              let requirement else {
            return false
        }

        var selfCode: SecCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess,
              let selfCode,
              SecCodeCheckValidity(selfCode, [], requirement) == errSecSuccess else {
            return false
        }

        var diskCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &diskCode) == errSecSuccess,
              let diskCode,
              SecStaticCodeCheckValidity(diskCode, SecCSFlags(rawValue: kSecCSCheckNestedCode), requirement) == errSecSuccess else {
            return false
        }
        return true
    }
    #endif

    /// Stable SHA-256 hardware fingerprint (`IOPlatformUUID` on macOS; Keychain-backed vendor UUID on iOS/iPadOS).
    public static func hardwareDeviceFingerprint() -> String {
        let rawHardwareID: String = {
            #if os(macOS)
            let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
            if service != 0 {
                defer { IOObjectRelease(service) }
                if let uuidCF = IORegistryEntryCreateCFProperty(
                    service,
                    kIOPlatformUUIDKey as CFString,
                    kCFAllocatorDefault,
                    0
                )?.takeRetainedValue() as? String, !uuidCF.isEmpty {
                    return uuidCF
                }
            }
            return "mac-fallback-\(Host.current().localizedName ?? "host")"
            #else
            let defaults = UserDefaults(suiteName: SuperRayConstants.appGroupID) ?? .standard
            if let existing = defaults.string(forKey: "superray.device.hw_seed.v1"), !existing.isEmpty {
                return existing
            }
            #if canImport(UIKit) && !SUPERRAY_TUNNEL_EXTENSION
            let vendor = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
            #else
            let vendor = UUID().uuidString
            #endif
            defaults.set(vendor, forKey: "superray.device.hw_seed.v1")
            return vendor
            #endif
        }()

        let digest = SHA256.hash(data: Data("superray.hw.\(rawHardwareID)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func deriveLeaseKey(deviceHash: String) -> SymmetricKey {
        let seed = "SR27-LEASE-\(SuperRayConstants.appBundleID)-\(SuperRayConstants.officialDeveloperTeamID)-\(deviceHash)"
        let hash = SHA256.hash(data: Data(seed.utf8))
        return SymmetricKey(data: Data(hash))
    }

    private static var leaseFileURL: URL {
        SuperRayConstants.sharedContainerURL()
            .appendingPathComponent(SuperRayConstants.authorizationLeaseRelativePath)
    }

    /// Writes a time-bounded, hardware-bound HMAC-SHA256 authorization seal consumed by both Main App and `SuperRayTunnel`.
    public static func writeAuthorizationLease(transactionRef: String) {
        let devHash = hardwareDeviceFingerprint()
        let now = Date().timeIntervalSince1970
        let exp = now + leaseValiditySeconds
        let message = "\(SuperRayConstants.appBundleID)|\(transactionRef)|\(devHash)|\(Int64(now))|\(Int64(exp))"
        let key = deriveLeaseKey(deviceHash: devHash)
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: key)
        let macHex = Data(mac).map { String(format: "%02x", $0) }.joined()

        let payload = LeasePayload(
            bundleID: SuperRayConstants.appBundleID,
            transactionRef: transactionRef,
            deviceHash: devHash,
            issuedAt: now,
            expiresAt: exp,
            macHex: macHex
        )
        guard let encoded = try? JSONEncoder().encode(payload) else { return }
        let url = leaseFileURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? encoded.write(to: url, options: .atomic)
    }

    public static func clearAuthorizationLease() {
        try? FileManager.default.removeItem(at: leaseFileURL)
    }

    /// Independently verifies the cryptographic lease inside `SuperRay` and `SuperRayTunnel` (rejects expired or copied leases).
    @inline(__always)
    public static func verifyActiveAuthorizationLease() -> Bool {
        if !isDistributionEnforcedBuild {
            // Still enforce lease if simulation block explicitly cleared it
            if UserDefaults.standard.bool(forKey: "superray.license.simulate_unlicensed_dev") {
                return false
            }
            if !FileManager.default.fileExists(atPath: leaseFileURL.path) {
                return true
            }
        }

        guard let data = try? Data(contentsOf: leaseFileURL),
              let payload = try? JSONDecoder().decode(LeasePayload.self, from: data) else {
            return false
        }

        let now = Date().timeIntervalSince1970
        guard payload.bundleID == SuperRayConstants.appBundleID,
              payload.expiresAt > now,
              payload.issuedAt <= now + 300 else {
            return false
        }

        let currentDevHash = hardwareDeviceFingerprint()
        guard payload.deviceHash == currentDevHash else {
            return false
        }

        let message = "\(payload.bundleID)|\(payload.transactionRef)|\(payload.deviceHash)|\(Int64(payload.issuedAt))|\(Int64(payload.expiresAt))"
        let key = deriveLeaseKey(deviceHash: currentDevHash)
        let expectedMac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: key)
        let expectedHex = Data(expectedMac).map { String(format: "%02x", $0) }.joined()
        return payload.macHex == expectedHex
    }
}
