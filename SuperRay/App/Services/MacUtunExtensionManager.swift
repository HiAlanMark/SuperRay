import Darwin
import Foundation
import NetworkExtension
#if os(macOS)
import Security
import SystemExtensions
#endif

public struct UtunPermissionSnapshot: Equatable, Sendable {
    public var tunnelPluginEmbedded: Bool
    public var hasNetworkExtensionEntitlement: Bool
    public var hasSystemExtensionEntitlement: Bool
    public var hasAppGroupContainer: Bool
    public var systemVPNProfileInstalled: Bool
    public var systemVPNProfileEnabled: Bool
    public var activeUtunInterfaceName: String?

    public init(
        tunnelPluginEmbedded: Bool = false,
        hasNetworkExtensionEntitlement: Bool = false,
        hasSystemExtensionEntitlement: Bool = false,
        hasAppGroupContainer: Bool = false,
        systemVPNProfileInstalled: Bool = false,
        systemVPNProfileEnabled: Bool = false,
        activeUtunInterfaceName: String? = nil
    ) {
        self.tunnelPluginEmbedded = tunnelPluginEmbedded
        self.hasNetworkExtensionEntitlement = hasNetworkExtensionEntitlement
        self.hasSystemExtensionEntitlement = hasSystemExtensionEntitlement
        self.hasAppGroupContainer = hasAppGroupContainer
        self.systemVPNProfileInstalled = systemVPNProfileInstalled
        self.systemVPNProfileEnabled = systemVPNProfileEnabled
        self.activeUtunInterfaceName = activeUtunInterfaceName
    }

    public var isReadyForKernelUtun: Bool {
        tunnelPluginEmbedded && hasNetworkExtensionEntitlement
    }
}

public enum UtunPermissionError: LocalizedError {
    case missingEntitlementInLocalUnsignedBuild
    case extensionPluginMissing
    case systemExtensionApprovalRequired
    case activationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingEntitlementInLocalUnsignedBuild:
            return tr("当前运行包为本地免签构建，尚未注入 Apple NetworkExtension (packet-tunnel-provider) 描述文件授权；请使用 ./scripts/build_ipa.sh signed-utun 签名构建以激活内核级 utun 虚拟网卡，或使用系统全局代理模式。")
        case .extensionPluginMissing:
            return tr("未在应用包 PlugIns 目录中找到 SuperRayTunnel.appex 虚拟网卡扩展组件。")
        case .systemExtensionApprovalRequired:
            return tr("需要在「系统设置 → 通用 → 登录项与扩展 → 网络扩展」中批准 SuperRay 虚拟网卡权限。")
        case let .activationFailed(reason):
            return "\(tr("虚拟网卡权限激活失败"))：\(reason)"
        }
    }
}

@MainActor
public enum MacUtunExtensionManager {
    /// Verifies whether `SuperRayTunnel.appex` (or `.systemextension`) is embedded inside the app bundle.
    public static func isTunnelExtensionEmbedded() -> Bool {
        if let plugInsURL = Bundle.main.builtInPlugInsURL {
            let appex = plugInsURL.appendingPathComponent("SuperRayTunnel.appex")
            if FileManager.default.fileExists(atPath: appex.path) {
                return true
            }
        }
        let sysExt = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/SystemExtensions/\(SuperRayConstants.tunnelBundleID).systemextension")
        return FileManager.default.fileExists(atPath: sysExt.path)
    }

    /// Checks at runtime whether the running executable carries `com.apple.developer.networking.networkextension`.
    nonisolated public static func hasNetworkExtensionEntitlement() -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        if let val = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.networking.networkextension" as CFString,
            nil
        ) as? [String] {
            return val.contains("packet-tunnel-provider")
                || val.contains("packet-tunnel-provider-systemextension")
        }
        return false
        #elseif targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    nonisolated public static func hasSystemExtensionInstallEntitlement() -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        if let val = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.system-extension.install" as CFString,
            nil
        ) as? Bool {
            return val
        }
        return false
        #else
        return false
        #endif
    }

    /// Detects the live Darwin `utun*` kernel interface matching the configured tunnel IPv4 address (e.g. `198.18.0.1`).
    nonisolated public static func detectActiveUtunInterface(expectedIPv4: String = "198.18.0.1") -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        let target = expectedIPv4.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "198.18.0.1"
            : expectedIPv4.trimmingCharacters(in: .whitespacesAndNewlines)

        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifName = String(cString: entry.pointee.ifa_name)
            guard ifName.hasPrefix("utun"),
                  let addr = entry.pointee.ifa_addr,
                  Int32(addr.pointee.sa_family) == AF_INET else {
                continue
            }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
            ) == 0 else {
                continue
            }
            let ipStr = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if ipStr == target {
                return "\(ifName) (\(ipStr))"
            }
        }
        return nil
    }

    /// Inspects all 4 layers of `NetworkExtension` `utun` virtual NIC readiness.
    public static func inspectPermissionSnapshot(expectedTunIPv4: String = "198.18.0.1") async -> UtunPermissionSnapshot {
        let embedded = isTunnelExtensionEmbedded()
        let hasNE = hasNetworkExtensionEntitlement()
        let hasSysExt = hasSystemExtensionInstallEntitlement()
        let hasGroup = SuperRayConstants.hasAppGroupContainer()
        let liveUtun = detectActiveUtunInterface(expectedIPv4: expectedTunIPv4)

        var profileInstalled = false
        var profileEnabled = false

        if hasNE {
            if let managers = try? await NETunnelProviderManager.loadAllFromPreferences(),
               let match = managers.first(where: {
                   ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                       == SuperRayConstants.tunnelBundleID
               }) {
                profileInstalled = true
                profileEnabled = match.isEnabled
            }
        }

        return UtunPermissionSnapshot(
            tunnelPluginEmbedded: embedded,
            hasNetworkExtensionEntitlement: hasNE,
            hasSystemExtensionEntitlement: hasSysExt,
            hasAppGroupContainer: hasGroup,
            systemVPNProfileInstalled: profileInstalled,
            systemVPNProfileEnabled: profileEnabled,
            activeUtunInterfaceName: liveUtun
        )
    }

    /// Installs & authorizes the system `NEPacketTunnelProvider` (`utun`) profile (and activates SystemExtension if bundled).
    public static func requestAndInstallUtunPermission(tunnelOptions: SuperRayTunnelOptions) async throws -> UtunPermissionSnapshot {
        guard isTunnelExtensionEmbedded() else {
            throw UtunPermissionError.extensionPluginMissing
        }
        guard hasNetworkExtensionEntitlement() else {
            throw UtunPermissionError.missingEntitlementInLocalUnsignedBuild
        }

        #if os(macOS)
        let sysExtBundle = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/SystemExtensions/\(SuperRayConstants.tunnelBundleID).systemextension")
        if hasSystemExtensionInstallEntitlement(),
           FileManager.default.fileExists(atPath: sysExtBundle.path) {
            try await SystemExtensionActivationCoordinator.activate(identifier: SuperRayConstants.tunnelBundleID)
        }
        #endif

        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let manager = managers.first(where: {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                == SuperRayConstants.tunnelBundleID
        }) ?? NETunnelProviderManager()

        let proto = (manager.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
        proto.providerBundleIdentifier = SuperRayConstants.tunnelBundleID
        proto.serverAddress = SuperRayConstants.appName
        proto.includeAllNetworks = tunnelOptions.includeAllNetworks
        proto.excludeLocalNetworks = tunnelOptions.excludeLocalNetworks
        proto.excludeAPNs = tunnelOptions.excludeAPNs
        proto.excludeCellularServices = tunnelOptions.excludeCellularServices
        manager.protocolConfiguration = proto
        manager.localizedDescription = SuperRayConstants.appName
        manager.isEnabled = true

        try await manager.saveToPreferences()
        try await manager.loadFromPreferences()

        return await inspectPermissionSnapshot(expectedTunIPv4: tunnelOptions.tunIPv4)
    }
}

#if os(macOS)
private final class SystemExtensionActivationCoordinator: NSObject, OSSystemExtensionRequestDelegate {
    private var continuation: CheckedContinuation<Void, Error>?
    private static var activeCoordinators: Set<SystemExtensionActivationCoordinator> = []

    static func activate(identifier: String) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let coordinator = SystemExtensionActivationCoordinator()
            coordinator.continuation = cont
            activeCoordinators.insert(coordinator)
            let req = OSSystemExtensionRequest.activationRequest(
                forExtensionWithIdentifier: identifier,
                queue: .main
            )
            req.delegate = coordinator
            OSSystemExtensionManager.shared.submitRequest(req)
        }
    }

    func request(
        _ request: OSSystemExtensionRequest,
        actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        .replace
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        finish(with: .failure(UtunPermissionError.systemExtensionApprovalRequired))
    }

    func request(
        _ request: OSSystemExtensionRequest,
        didFinishWithResult result: OSSystemExtensionRequest.Result
    ) {
        finish(with: .success(()))
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        finish(with: .failure(UtunPermissionError.activationFailed(error.localizedDescription)))
    }

    private func finish(with result: Result<Void, Error>) {
        guard let cont = continuation else { return }
        continuation = nil
        Self.activeCoordinators.remove(self)
        cont.resume(with: result)
    }
}
#endif
