import Darwin
import Foundation
import Network
import NetworkExtension
#if os(macOS) && canImport(CoreWLAN)
import CoreWLAN
#endif

// MARK: - Smart Network Scene Automation & Always-On Smart Keeper Models

public enum NetworkAutomationExecutionStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Optimal Recommended Mode: Keeps the VPN daemon / PacketTunnel resident 24/7.
    /// On networks configured as Direct/Bypass, hot-switches Xray-core into 100% zero-overhead `directAll` standby,
    /// enabling <100ms instant hot-swap to any Single or Load-Balancer node upon Wi-Fi / Cellular / Ethernet transitions.
    case alwaysOnSmartKeeper
    /// Classic System On-Demand Mode: Uses `NEOnDemandRuleConnect` / `NEOnDemandRuleDisconnect`
    /// (or starts/stops desktop proxy) to tear down the tunnel completely when entering a direct network.
    case systemOnDemand

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .alwaysOnSmartKeeper:
            return "常驻智能守护（推荐）"
        case .systemOnDemand:
            return "系统按需启停"
        }
    }

    public var shortTitle: String {
        switch self {
        case .alwaysOnSmartKeeper:
            return "常驻守护"
        case .systemOnDemand:
            return "按需启停"
        }
    }

    public var subtitle: String {
        switch self {
        case .alwaysOnSmartKeeper:
            return "后台常驻隧道守护引擎：在无需代理的 Wi-Fi 或有线网下自动切为「100% 流量纯直连待命」，网络切换瞬间毫秒级无缝热切至目标单节点或负载均衡，长期稳定不断流。"
        case .systemOnDemand:
            return "由系统网络守护进程按网络条件自动拉起或彻底关闭 VPN 虚拟网卡；直连场景下完全断开隧道。"
        }
    }
}

public enum NetworkSceneActionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case keepCurrent
    case connectDefaultNode
    case connectSpecificNode
    case directBypass

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .keepCurrent:
            return "保持当前状态"
        case .connectDefaultNode:
            return "连接默认已选节点"
        case .connectSpecificNode:
            return "连接指定专属节点"
        case .directBypass:
            return "不连接代理（直连）"
        }
    }

    public var shortBadgeTitle: String {
        switch self {
        case .keepCurrent:
            return "保持不变"
        case .connectDefaultNode:
            return "默认节点"
        case .connectSpecificNode:
            return "指定节点"
        case .directBypass:
            return "直连不代理"
        }
    }
}

public struct NetworkScenePolicy: Codable, Equatable, Sendable {
    public var action: NetworkSceneActionKind
    /// Can reference either a single direct outbound `ServerNode` OR a `.loadBalancer` `ServerNode`.
    public var specificNodeID: UUID?

    public init(action: NetworkSceneActionKind = .keepCurrent, specificNodeID: UUID? = nil) {
        self.action = action
        self.specificNodeID = specificNodeID
    }
}

public struct WiFiSSIDSceneRule: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var isEnabled: Bool
    public var remark: String
    /// Supports a single SSID (e.g. `"Home-5G"`), comma-separated multiple SSIDs (`"Home-5G, Home-2.4G"`),
    /// or `*` wildcard prefix/suffix (`"Office-*"`).
    public var ssidPattern: String
    public var policy: NetworkScenePolicy

    public init(
        id: UUID = UUID(),
        isEnabled: Bool = true,
        remark: String = "",
        ssidPattern: String,
        policy: NetworkScenePolicy
    ) {
        self.id = id
        self.isEnabled = isEnabled
        self.remark = remark
        self.ssidPattern = ssidPattern
        self.policy = policy
    }

    public var parsedPatterns: [String] {
        ssidPattern
            .split(whereSeparator: { $0 == "," || $0 == "，" || $0 == ";" || $0 == "；" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Exact literal SSIDs without `*` wildcards, eligible for kernel `NEOnDemandRule.ssidMatch`.
    public var exactLiteralsForSystemOnDemand: [String] {
        parsedPatterns.filter { !$0.contains("*") }
    }

    public func matches(ssid: String) -> Bool {
        let candidate = ssid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return false }
        for pattern in parsedPatterns {
            if Self.wildcardMatch(pattern: pattern, text: candidate) {
                return true
            }
        }
        return false
    }

    private static func wildcardMatch(pattern: String, text: String) -> Bool {
        if pattern == "*" { return true }
        if !pattern.contains("*") {
            return pattern.caseInsensitiveCompare(text) == .orderedSame
        }
        let lowerPattern = pattern.lowercased()
        let lowerText = text.lowercased()
        let parts = lowerPattern.split(separator: "*", omittingEmptySubsequences: false).map(String.init)
        var searchIndex = lowerText.startIndex

        for (idx, part) in parts.enumerated() {
            if part.isEmpty { continue }
            if idx == 0 {
                guard lowerText.hasPrefix(part) else { return false }
                searchIndex = lowerText.index(lowerText.startIndex, offsetBy: part.count)
            } else if idx == parts.count - 1 {
                guard lowerText[searchIndex...].hasSuffix(part) else { return false }
                searchIndex = lowerText.endIndex
            } else {
                guard let found = lowerText[searchIndex...].range(of: part) else { return false }
                searchIndex = found.upperBound
            }
        }
        return true
    }
}

public struct SmartNetworkAutomationConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var strategy: NetworkAutomationExecutionStrategy
    public var ssidRules: [WiFiSSIDSceneRule]
    public var defaultWiFiPolicy: NetworkScenePolicy
    public var cellularPolicy: NetworkScenePolicy
    public var ethernetPolicy: NetworkScenePolicy

    public init(
        isEnabled: Bool = false,
        strategy: NetworkAutomationExecutionStrategy = .alwaysOnSmartKeeper,
        ssidRules: [WiFiSSIDSceneRule] = [],
        defaultWiFiPolicy: NetworkScenePolicy = NetworkScenePolicy(action: .keepCurrent),
        cellularPolicy: NetworkScenePolicy = NetworkScenePolicy(action: .connectDefaultNode),
        ethernetPolicy: NetworkScenePolicy = NetworkScenePolicy(action: .directBypass)
    ) {
        self.isEnabled = isEnabled
        self.strategy = strategy
        self.ssidRules = ssidRules
        self.defaultWiFiPolicy = defaultWiFiPolicy
        self.cellularPolicy = cellularPolicy
        self.ethernetPolicy = ethernetPolicy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        self.strategy = try c.decodeIfPresent(NetworkAutomationExecutionStrategy.self, forKey: .strategy) ?? .alwaysOnSmartKeeper
        self.ssidRules = try c.decodeIfPresent([WiFiSSIDSceneRule].self, forKey: .ssidRules) ?? []
        self.defaultWiFiPolicy = try c.decodeIfPresent(NetworkScenePolicy.self, forKey: .defaultWiFiPolicy) ?? NetworkScenePolicy(action: .keepCurrent)
        self.cellularPolicy = try c.decodeIfPresent(NetworkScenePolicy.self, forKey: .cellularPolicy) ?? NetworkScenePolicy(action: .connectDefaultNode)
        self.ethernetPolicy = try c.decodeIfPresent(NetworkScenePolicy.self, forKey: .ethernetPolicy) ?? NetworkScenePolicy(action: .directBypass)
    }

    /// Every distinct `specificNodeID` referenced across all enabled policies/rules so the main app can pre-compile them.
    public var referencedSpecificNodeIDs: [UUID] {
        var set: [UUID] = []
        func collect(_ policy: NetworkScenePolicy) {
            if policy.action == .connectSpecificNode,
               let id = policy.specificNodeID,
               !set.contains(id) {
                set.append(id)
            }
        }
        for rule in ssidRules where rule.isEnabled {
            collect(rule.policy)
        }
        collect(defaultWiFiPolicy)
        collect(cellularPolicy)
        collect(ethernetPolicy)
        return set
    }
}

public enum DetectedPhysicalInterfaceKind: String, Codable, Sendable, Equatable {
    case wiredEthernet
    case wiFi
    case cellular
    case other
    case offline

    public var title: String {
        switch self {
        case .wiredEthernet: return "有线以太网"
        case .wiFi: return "Wi-Fi 无线网络"
        case .cellular: return "蜂窝移动网络"
        case .other: return "其他网络接口"
        case .offline: return "未连接网络"
        }
    }

    public var symbolName: String {
        switch self {
        case .wiredEthernet: return "cable.connector.horizontal"
        case .wiFi: return "wifi"
        case .cellular: return "antenna.radiowaves.left.and.right"
        case .other: return "network"
        case .offline: return "wifi.slash"
        }
    }
}

public struct PhysicalNetworkObservation: Codable, Equatable, Sendable {
    public var interfaceKind: DetectedPhysicalInterfaceKind
    public var interfaceBSDName: String?
    public var wifiSSID: String?

    public init(
        interfaceKind: DetectedPhysicalInterfaceKind = .other,
        interfaceBSDName: String? = nil,
        wifiSSID: String? = nil
    ) {
        self.interfaceKind = interfaceKind
        self.interfaceBSDName = interfaceBSDName
        self.wifiSSID = Self.sanitizeSSID(wifiSSID)
    }

    public static func sanitizeSSID(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let lower = trimmed.lowercased()
        if lower == "<redacted>" || lower == "redacted" || lower == "<unknown ssid>" || lower == "unknown" {
            return nil
        }
        return trimmed
    }
}

public struct ResolvedNetworkSceneDecision: Equatable, Sendable {
    public enum RuntimeTarget: Equatable, Sendable {
        case keepCurrent
        case directBypass
        case defaultNode
        case specificNode(UUID)

        public var runtimeKey: String? {
            switch self {
            case .keepCurrent:
                return nil
            case .directBypass:
                return "direct-standby"
            case .defaultNode:
                return "default-node"
            case let .specificNode(id):
                return "node:\(id.uuidString)"
            }
        }
    }

    public var matchedRuleLabel: String
    public var policy: NetworkScenePolicy
    public var target: RuntimeTarget

    public init(matchedRuleLabel: String, policy: NetworkScenePolicy, target: RuntimeTarget) {
        self.matchedRuleLabel = matchedRuleLabel
        self.policy = policy
        self.target = target
    }
}

public enum SmartNetworkSceneEvaluator {
    public static func evaluate(
        observation: PhysicalNetworkObservation,
        config: SmartNetworkAutomationConfig
    ) -> ResolvedNetworkSceneDecision {
        guard config.isEnabled else {
            return ResolvedNetworkSceneDecision(
                matchedRuleLabel: "未启用场景自动化",
                policy: NetworkScenePolicy(action: .keepCurrent),
                target: .keepCurrent
            )
        }

        switch observation.interfaceKind {
        case .offline:
            return ResolvedNetworkSceneDecision(
                matchedRuleLabel: "当前无可用网络连接",
                policy: NetworkScenePolicy(action: .keepCurrent),
                target: .keepCurrent
            )

        case .wiredEthernet:
            return makeDecision(label: "有线以太网规则", policy: config.ethernetPolicy)

        case .wiFi:
            if let ssid = observation.wifiSSID {
                for rule in config.ssidRules where rule.isEnabled {
                    if rule.matches(ssid: ssid) {
                        let cleanRemark = rule.remark.trimmingCharacters(in: .whitespacesAndNewlines)
                        let label = cleanRemark.isEmpty ? "Wi-Fi (\(ssid))" : "\(cleanRemark) (\(ssid))"
                        return makeDecision(label: label, policy: rule.policy)
                    }
                }
            }
            return makeDecision(label: "通用 Wi-Fi 规则", policy: config.defaultWiFiPolicy)

        case .cellular:
            return makeDecision(label: "蜂窝移动网络规则", policy: config.cellularPolicy)

        case .other:
            return ResolvedNetworkSceneDecision(
                matchedRuleLabel: "保持当前连接状态",
                policy: NetworkScenePolicy(action: .keepCurrent),
                target: .keepCurrent
            )
        }
    }

    private static func makeDecision(label: String, policy: NetworkScenePolicy) -> ResolvedNetworkSceneDecision {
        switch policy.action {
        case .keepCurrent:
            return ResolvedNetworkSceneDecision(matchedRuleLabel: label, policy: policy, target: .keepCurrent)
        case .directBypass:
            return ResolvedNetworkSceneDecision(matchedRuleLabel: label, policy: policy, target: .directBypass)
        case .connectDefaultNode:
            return ResolvedNetworkSceneDecision(matchedRuleLabel: label, policy: policy, target: .defaultNode)
        case .connectSpecificNode:
            if let id = policy.specificNodeID {
                return ResolvedNetworkSceneDecision(matchedRuleLabel: label, policy: policy, target: .specificNode(id))
            }
            return ResolvedNetworkSceneDecision(matchedRuleLabel: label, policy: policy, target: .defaultNode)
        }
    }
}

public struct PrecompiledSceneRuntimeCatalog: Codable, Sendable {
    public var automation: SmartNetworkAutomationConfig
    public var defaultNodeID: String?
    public var defaultNodeSnapshot: StartTunnelSnapshot
    public var directStandbySnapshot: StartTunnelSnapshot
    public var specificNodeSnapshots: [String: StartTunnelSnapshot]
    public var updatedAt: Date

    public init(
        automation: SmartNetworkAutomationConfig,
        defaultNodeID: String?,
        defaultNodeSnapshot: StartTunnelSnapshot,
        directStandbySnapshot: StartTunnelSnapshot,
        specificNodeSnapshots: [String: StartTunnelSnapshot] = [:],
        updatedAt: Date = Date()
    ) {
        self.automation = automation
        self.defaultNodeID = defaultNodeID
        self.defaultNodeSnapshot = defaultNodeSnapshot
        self.directStandbySnapshot = directStandbySnapshot
        self.specificNodeSnapshots = specificNodeSnapshots
        self.updatedAt = updatedAt
    }

    public static var catalogFileURL: URL {
        SuperRayConstants.sharedContainerURL()
            .appendingPathComponent(SuperRayConstants.sceneAutomationCatalogRelativePath)
    }

    public func saveToSharedContainer() throws {
        let url = Self.catalogFileURL
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(self)
        try data.write(to: url, options: .atomic)
    }

    public static func loadFromSharedContainer() -> PrecompiledSceneRuntimeCatalog? {
        guard let data = try? Data(contentsOf: catalogFileURL) else { return nil }
        return try? JSONDecoder().decode(PrecompiledSceneRuntimeCatalog.self, from: data)
    }

    public func resolveSnapshot(
        for decision: ResolvedNetworkSceneDecision
    ) -> (runtimeKey: String, snapshot: StartTunnelSnapshot, isDirectStandby: Bool)? {
        switch decision.target {
        case .keepCurrent:
            return nil
        case .directBypass:
            return ("direct-standby", directStandbySnapshot, true)
        case .defaultNode:
            return ("default-node", defaultNodeSnapshot, false)
        case let .specificNode(nodeID):
            if let specific = specificNodeSnapshots[nodeID.uuidString] {
                return ("node:\(nodeID.uuidString)", specific, false)
            }
            return ("default-node", defaultNodeSnapshot, false)
        }
    }
}

/// Event-driven physical uplink & Wi-Fi SSID observer shared by both `SuperRay` and `SuperRayTunnel`.
/// Consumes 0.0% CPU while idle — wakes purely on kernel `NWPathMonitor` callbacks.
public final class PhysicalNetworkObserver: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.superray.app.network.scene.observer", qos: .utility)
    private var debounceItem: DispatchWorkItem?
    private var lastObservation: PhysicalNetworkObservation?
    private var isCancelled = false

    public init() {}

    public func start(onChange: @escaping @Sendable (PhysicalNetworkObservation) -> Void) {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.scheduleEvaluation(path: path, forceNotify: false, onChange: onChange)
        }
        monitor.start(queue: queue)
    }

    public func triggerImmediateRefresh(onChange: @escaping @Sendable (PhysicalNetworkObservation) -> Void) {
        queue.async { [weak self] in
            guard let self, !self.isCancelled else { return }
            self.scheduleEvaluation(path: self.monitor.currentPath, forceNotify: true, onChange: onChange)
        }
    }

    public func cancel() {
        monitor.cancel()
        queue.async {
            self.isCancelled = true
            self.debounceItem?.cancel()
            self.debounceItem = nil
        }
    }

    private func scheduleEvaluation(
        path: Network.NWPath,
        forceNotify: Bool,
        onChange: @escaping @Sendable (PhysicalNetworkObservation) -> Void
    ) {
        debounceItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isCancelled else { return }
            Self.inspect(path: path) { observation in
                self.queue.async {
                    guard !self.isCancelled else { return }
                    if forceNotify || self.lastObservation != observation {
                        self.lastObservation = observation
                        onChange(observation)
                    }
                }
            }
        }
        debounceItem = work
        if forceNotify || lastObservation == nil {
            queue.async(execute: work)
        } else {
            queue.asyncAfter(deadline: .now() + .milliseconds(320), execute: work)
        }
    }

    public static func inspectCurrentNow() async -> PhysicalNetworkObservation {
        await withCheckedContinuation { continuation in
            let tempMonitor = NWPathMonitor()
            let tempQueue = DispatchQueue(label: "com.superray.app.network.scene.oneshot")
            final class OnceGate: @unchecked Sendable {
                let lock = NSLock()
                var fired = false
            }
            let gate = OnceGate()
            tempMonitor.pathUpdateHandler = { path in
                gate.lock.lock()
                let already = gate.fired
                gate.fired = true
                gate.lock.unlock()
                guard !already else { return }
                tempMonitor.cancel()
                inspect(path: path) { obs in
                    continuation.resume(returning: obs)
                }
            }
            tempMonitor.start(queue: tempQueue)
        }
    }

    public static func inspect(
        path: Network.NWPath,
        completion: @escaping @Sendable (PhysicalNetworkObservation) -> Void
    ) {
        guard path.status == .satisfied else {
            completion(PhysicalNetworkObservation(interfaceKind: .offline))
            return
        }

        let physicalTypes: [Network.NWInterface.InterfaceType] = [.wiredEthernet, .wifi, .cellular]
        guard let primary = path.availableInterfaces.first(where: { physicalTypes.contains($0.type) }) else {
            let fallbackName = path.availableInterfaces.first?.name
            completion(PhysicalNetworkObservation(interfaceKind: .other, interfaceBSDName: fallbackName))
            return
        }

        switch primary.type {
        case .wiredEthernet:
            completion(PhysicalNetworkObservation(interfaceKind: .wiredEthernet, interfaceBSDName: primary.name))
        case .cellular:
            completion(PhysicalNetworkObservation(interfaceKind: .cellular, interfaceBSDName: primary.name))
        case .wifi:
            fetchCurrentWiFiSSID { ssid in
                completion(
                    PhysicalNetworkObservation(
                        interfaceKind: .wiFi,
                        interfaceBSDName: primary.name,
                        wifiSSID: ssid
                    )
                )
            }
        default:
            completion(PhysicalNetworkObservation(interfaceKind: .other, interfaceBSDName: primary.name))
        }
    }

    public static func fetchCurrentWiFiSSID(completion: @escaping @Sendable (String?) -> Void) {
        #if os(iOS)
        NEHotspotNetwork.fetchCurrent { network in
            completion(PhysicalNetworkObservation.sanitizeSSID(network?.ssid))
        }
        #elseif os(macOS) && canImport(CoreWLAN)
        let rawSSID = CWWiFiClient.shared().interface()?.ssid()
        completion(PhysicalNetworkObservation.sanitizeSSID(rawSSID))
        #else
        completion(nil)
        #endif
    }
}

public enum TunnelWorkMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case vpnTUN
    case systemProxy

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .vpnTUN: return "VPN 模式"
        case .systemProxy: return "代理模式"
        }
    }

    public var subtitle: String {
        switch self {
        case .vpnTUN:
            return "虚拟网卡接管系统全部应用与底层 TCP/UDP 流量（推荐）"
        case .systemProxy:
            return "仅通过 HTTP / SOCKS5 系统代理转发浏览器与常规应用流量，更轻量省电"
        }
    }
}

public enum OnDemandRuleAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case ignore
    case connect
    case disconnect

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ignore: return "保持当前状态"
        case .connect: return "自动开启保护"
        case .disconnect: return "自动断开隧道"
        }
    }
}

public struct SuperRayTunnelOptions: Codable, Equatable, Sendable {
    public var workMode: TunnelWorkMode
    public var tunIPv4: String
    public var tunDnsIPv4: String
    public var enableIPv6: Bool
    public var tunDnsIPv6: String
    public var enableDoT: Bool
    public var dotServerName: String
    public var includeAllNetworks: Bool
    public var excludeLocalNetworks: Bool
    public var excludeAPNs: Bool
    public var excludeCellularServices: Bool
    public var hideVpnIcon: Bool
    public var excludedRoutes: [String]
    public var onDemandEnabled: Bool
    public var onDemandWiFiPolicy: OnDemandRuleAction
    public var onDemandCellularPolicy: OnDemandRuleAction
    public var trustedWiFiSSIDs: [String]
    public var protectUntrustedWiFiAutomatically: Bool
    public var automation: SmartNetworkAutomationConfig

    public init(
        workMode: TunnelWorkMode = .vpnTUN,
        tunIPv4: String = "198.18.0.1",
        tunDnsIPv4: String = "1.1.1.1",
        enableIPv6: Bool = false,
        tunDnsIPv6: String = "2606:4700:4700::1111",
        enableDoT: Bool = false,
        dotServerName: String = "cloudflare-dns.com",
        includeAllNetworks: Bool = false,
        excludeLocalNetworks: Bool = true,
        excludeAPNs: Bool = true,
        excludeCellularServices: Bool = true,
        hideVpnIcon: Bool = false,
        excludedRoutes: [String] = [
            "10.0.0.0/8",
            "172.16.0.0/12",
            "192.168.0.0/16",
            "127.0.0.0/8"
        ],
        onDemandEnabled: Bool = false,
        onDemandWiFiPolicy: OnDemandRuleAction = .ignore,
        onDemandCellularPolicy: OnDemandRuleAction = .ignore,
        trustedWiFiSSIDs: [String] = [],
        protectUntrustedWiFiAutomatically: Bool = false,
        automation: SmartNetworkAutomationConfig = SmartNetworkAutomationConfig()
    ) {
        self.workMode = workMode
        self.tunIPv4 = tunIPv4
        self.tunDnsIPv4 = tunDnsIPv4
        self.enableIPv6 = enableIPv6
        self.tunDnsIPv6 = tunDnsIPv6
        self.enableDoT = enableDoT
        self.dotServerName = dotServerName
        self.includeAllNetworks = includeAllNetworks
        self.excludeLocalNetworks = excludeLocalNetworks
        self.excludeAPNs = excludeAPNs
        self.excludeCellularServices = excludeCellularServices
        self.hideVpnIcon = hideVpnIcon
        self.excludedRoutes = excludedRoutes
        self.onDemandEnabled = onDemandEnabled
        self.onDemandWiFiPolicy = onDemandWiFiPolicy
        self.onDemandCellularPolicy = onDemandCellularPolicy
        self.trustedWiFiSSIDs = trustedWiFiSSIDs
        self.protectUntrustedWiFiAutomatically = protectUntrustedWiFiAutomatically
        self.automation = automation
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.workMode = try container.decodeIfPresent(TunnelWorkMode.self, forKey: .workMode) ?? .vpnTUN
        self.tunIPv4 = try container.decodeIfPresent(String.self, forKey: .tunIPv4) ?? "198.18.0.1"
        self.tunDnsIPv4 = try container.decodeIfPresent(String.self, forKey: .tunDnsIPv4) ?? "1.1.1.1"
        self.enableIPv6 = try container.decodeIfPresent(Bool.self, forKey: .enableIPv6) ?? false
        self.tunDnsIPv6 = try container.decodeIfPresent(String.self, forKey: .tunDnsIPv6) ?? "2606:4700:4700::1111"
        self.enableDoT = try container.decodeIfPresent(Bool.self, forKey: .enableDoT) ?? false
        self.dotServerName = try container.decodeIfPresent(String.self, forKey: .dotServerName) ?? "cloudflare-dns.com"
        self.includeAllNetworks = try container.decodeIfPresent(Bool.self, forKey: .includeAllNetworks) ?? false
        self.excludeLocalNetworks = try container.decodeIfPresent(Bool.self, forKey: .excludeLocalNetworks) ?? true
        self.excludeAPNs = try container.decodeIfPresent(Bool.self, forKey: .excludeAPNs) ?? true
        self.excludeCellularServices = try container.decodeIfPresent(Bool.self, forKey: .excludeCellularServices) ?? true
        self.hideVpnIcon = try container.decodeIfPresent(Bool.self, forKey: .hideVpnIcon) ?? false
        self.excludedRoutes = try container.decodeIfPresent([String].self, forKey: .excludedRoutes) ?? [
            "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8"
        ]
        let legacyEnabled = try container.decodeIfPresent(Bool.self, forKey: .onDemandEnabled) ?? false
        let legacyWiFi = try container.decodeIfPresent(OnDemandRuleAction.self, forKey: .onDemandWiFiPolicy) ?? .ignore
        let legacyCell = try container.decodeIfPresent(OnDemandRuleAction.self, forKey: .onDemandCellularPolicy) ?? .ignore
        let legacyTrusted = try container.decodeIfPresent([String].self, forKey: .trustedWiFiSSIDs) ?? []
        let legacyProtectUntrusted = try container.decodeIfPresent(Bool.self, forKey: .protectUntrustedWiFiAutomatically) ?? false

        self.onDemandEnabled = legacyEnabled
        self.onDemandWiFiPolicy = legacyWiFi
        self.onDemandCellularPolicy = legacyCell
        self.trustedWiFiSSIDs = legacyTrusted
        self.protectUntrustedWiFiAutomatically = legacyProtectUntrusted

        if let decodedAutomation = try container.decodeIfPresent(SmartNetworkAutomationConfig.self, forKey: .automation) {
            self.automation = decodedAutomation
        } else {
            // Seamless upgrade from legacy 3-row On-Demand settings
            func mapLegacy(_ action: OnDemandRuleAction) -> NetworkScenePolicy {
                switch action {
                case .ignore: return NetworkScenePolicy(action: .keepCurrent)
                case .connect: return NetworkScenePolicy(action: .connectDefaultNode)
                case .disconnect: return NetworkScenePolicy(action: .directBypass)
                }
            }
            var migratedRules: [WiFiSSIDSceneRule] = []
            let cleanTrusted = legacyTrusted
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !cleanTrusted.isEmpty {
                migratedRules.append(
                    WiFiSSIDSceneRule(
                        remark: "信任 Wi-Fi",
                        ssidPattern: cleanTrusted.joined(separator: ", "),
                        policy: NetworkScenePolicy(action: .directBypass)
                    )
                )
            }
            let effectiveLegacyWiFi: OnDemandRuleAction = legacyProtectUntrusted ? .connect : legacyWiFi
            self.automation = SmartNetworkAutomationConfig(
                isEnabled: legacyEnabled,
                strategy: .alwaysOnSmartKeeper,
                ssidRules: migratedRules,
                defaultWiFiPolicy: mapLegacy(effectiveLegacyWiFi),
                cellularPolicy: mapLegacy(legacyCell),
                ethernetPolicy: NetworkScenePolicy(action: .directBypass)
            )
        }
    }
}

public struct StartTunnelSnapshot: Codable, Sendable {
    public var tunnel: SuperRayTunnelOptions
    public var socksPort: Int
    public var httpProxyPort: Int
    public var metricsPort: Int
    public var concurrentDispatcherPort: Int?
    public var concurrentMemberPorts: [Int]
    public var concurrentFanout: Int
    public var extraCoreSidecars: [ExtraCoreSidecarPlan]
    public var torSidecar: TorSidecarPlan?
    public var openVPNProfileJSON: String?
    public var coreInvokeText: String
    public var xrayConfigJson: String
    public var serverName: String
    public var serverProtocol: String
    public var routingModeTitle: String
    public var createdAt: Date

    public init(
        tunnel: SuperRayTunnelOptions,
        socksPort: Int,
        httpProxyPort: Int = 10810,
        metricsPort: Int,
        concurrentDispatcherPort: Int? = nil,
        concurrentMemberPorts: [Int] = [],
        concurrentFanout: Int = 3,
        extraCoreSidecars: [ExtraCoreSidecarPlan] = [],
        torSidecar: TorSidecarPlan? = nil,
        openVPNProfileJSON: String? = nil,
        coreInvokeText: String,
        xrayConfigJson: String,
        serverName: String,
        serverProtocol: String,
        routingModeTitle: String,
        createdAt: Date = Date()
    ) {
        self.tunnel = tunnel
        self.socksPort = socksPort
        self.httpProxyPort = httpProxyPort
        self.metricsPort = metricsPort
        self.concurrentDispatcherPort = concurrentDispatcherPort
        self.concurrentMemberPorts = concurrentMemberPorts
        self.concurrentFanout = concurrentFanout
        self.extraCoreSidecars = extraCoreSidecars
        self.torSidecar = torSidecar
        self.openVPNProfileJSON = openVPNProfileJSON
        self.coreInvokeText = coreInvokeText
        self.xrayConfigJson = xrayConfigJson
        self.serverName = serverName
        self.serverProtocol = serverProtocol
        self.routingModeTitle = routingModeTitle
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.tunnel = try container.decode(SuperRayTunnelOptions.self, forKey: .tunnel)
        self.socksPort = try container.decode(Int.self, forKey: .socksPort)
        self.httpProxyPort = try container.decodeIfPresent(Int.self, forKey: .httpProxyPort) ?? (socksPort + 1)
        self.metricsPort = try container.decode(Int.self, forKey: .metricsPort)
        self.concurrentDispatcherPort = try container.decodeIfPresent(Int.self, forKey: .concurrentDispatcherPort)
        self.concurrentMemberPorts = try container.decodeIfPresent([Int].self, forKey: .concurrentMemberPorts) ?? []
        self.concurrentFanout = try container.decodeIfPresent(Int.self, forKey: .concurrentFanout) ?? 3
        self.extraCoreSidecars = try container.decodeIfPresent([ExtraCoreSidecarPlan].self, forKey: .extraCoreSidecars) ?? []
        self.torSidecar = try container.decodeIfPresent(TorSidecarPlan.self, forKey: .torSidecar)
        self.openVPNProfileJSON = try container.decodeIfPresent(String.self, forKey: .openVPNProfileJSON)
        self.coreInvokeText = try container.decode(String.self, forKey: .coreInvokeText)
        self.xrayConfigJson = try container.decode(String.self, forKey: .xrayConfigJson)
        self.serverName = try container.decode(String.self, forKey: .serverName)
        self.serverProtocol = try container.decode(String.self, forKey: .serverProtocol)
        self.routingModeTitle = try container.decode(String.self, forKey: .routingModeTitle)
        self.createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    public static var snapshotFileURL: URL {
        SuperRayConstants.sharedContainerURL()
            .appendingPathComponent(SuperRayConstants.startSnapshotRelativePath)
    }

    public func saveToSharedContainer() throws {
        let url = Self.snapshotFileURL
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        try data.write(to: url, options: .atomic)
    }

    public static func loadFromSharedContainer() -> StartTunnelSnapshot? {
        guard let data = try? Data(contentsOf: snapshotFileURL) else { return nil }
        return try? JSONDecoder().decode(StartTunnelSnapshot.self, from: data)
    }
}

/// Synchronizes bundled `geoip.dat` & `geosite.dat` into the shared App Group container
/// so both the main app and PacketTunnel extension read the latest geodata assets.
public enum GeodataSyncService {
    private static let syncedBundleStampFile = "bundled-geodata-stamp.txt"

    @discardableResult
    public static func ensureBundledGeodataSynced() -> URL {
        let destDir = SuperRayConstants.geodataDirectoryURL()
        let fm = FileManager.default
        let onlineManifestURL = destDir.appendingPathComponent("geodata-manifest.json")
        let hasUserOnlineUpdate = fm.fileExists(atPath: onlineManifestURL.path)

        // Build a deterministic stamp from the bundled geoip.dat & geosite.dat byte sizes + modification dates
        var stampParts: [String] = []
        for name in ["geoip", "geosite"] {
            if let bundledURL = Bundle.main.url(forResource: name, withExtension: "dat"),
               let attrs = try? fm.attributesOfItem(atPath: bundledURL.path) {
                let sz = (attrs[.size] as? NSNumber)?.int64Value ?? 0
                let mtime = Int((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)
                stampParts.append("\(name):\(sz):\(mtime)")
            }
        }
        let currentBundleStamp = stampParts.joined(separator: "|")
        let stampURL = destDir.appendingPathComponent(syncedBundleStampFile)
        let previousStamp = (try? String(contentsOf: stampURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bundleWasUpgraded = !currentBundleStamp.isEmpty && currentBundleStamp != previousStamp

        for name in ["geoip", "geosite"] {
            let destURL = destDir.appendingPathComponent("\(name).dat")
            let exists = fm.fileExists(atPath: destURL.path)
            if exists && (!bundleWasUpgraded || hasUserOnlineUpdate) {
                continue
            }
            if let bundledURL = Bundle.main.url(forResource: name, withExtension: "dat") {
                if exists {
                    try? fm.removeItem(at: destURL)
                }
                try? fm.copyItem(at: bundledURL, to: destURL)
            }
        }

        if bundleWasUpgraded {
            try? Data(currentBundleStamp.utf8).write(to: stampURL, options: .atomic)
        }
        return destDir
    }
}

/// Thread-safe generation lifecycle guarding concurrent Xray start/stop operations.
public final class XrayRuntimeLifecycle: @unchecked Sendable {
    private let stateLock = NSLock()
    private let coreQueue = DispatchQueue(label: "com.superray.app.core.lifecycle", qos: .userInitiated)
    private var generation: UInt64 = 0

    public init() {}

    public func beginStart() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        generation &+= 1
        return generation
    }

    public func isCurrent(_ token: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return token == generation
    }

    public func check(_ token: UInt64) throws {
        guard isCurrent(token) else { throw CancellationError() }
    }

    public func start(
        generation token: UInt64,
        operation: @escaping @Sendable () throws -> Void,
        completion: @escaping @Sendable (Error?) -> Void
    ) {
        coreQueue.async {
            do {
                try self.check(token)
                try operation()
                try self.check(token)
                completion(nil)
            } catch {
                completion(error)
            }
        }
    }

    @discardableResult
    public func stop(
        operation: @escaping @Sendable () -> Void,
        completion: @escaping @Sendable (UInt64) -> Void
    ) -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        generation &+= 1
        let token = generation
        coreQueue.async {
            operation()
            completion(token)
        }
        return token
    }
}

public func clearSuperRayRuntimeLogs() {
    let dir = SuperRayConstants.runtimeDirectoryURL()
    let fm = FileManager.default
    for fileName in ["access.log", "error.log"] {
        let url = dir.appendingPathComponent(fileName)
        var info = stat()
        if lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG {
            try? fm.removeItem(at: url)
        }
    }
}

public func patchXrayInvokeTextForRuntime(_ invokeText: String, tunFD: Int32?) throws -> String {
    guard let invokeData = invokeText.data(using: .utf8),
          var invokeObj = try JSONSerialization.jsonObject(with: invokeData) as? [String: Any],
          var payload = invokeObj["payload"] as? [String: Any],
          let xrayJson = payload["xrayJson"] as? String,
          let xrayData = xrayJson.data(using: .utf8),
          var root = try JSONSerialization.jsonObject(with: xrayData) as? [String: Any] else {
        throw LibXrayBridgeError.malformedEnvelope
    }

    var env = (root["env"] as? [String: Any]) ?? [:]
    let datPath = SuperRayConstants.geodataDirectoryURL().path(percentEncoded: false)
    if let tunFD {
        env["xray.tun.fd"] = "\(tunFD)"
    }
    env["xray.location.asset"] = datPath
    env["xray.location.cert"] = datPath
    env["libxray.conntrack"] = "true"
    root["env"] = env

    let updatedXrayData = try JSONSerialization.data(
        withJSONObject: root,
        options: [.withoutEscapingSlashes]
    )
    guard let updatedXrayText = String(data: updatedXrayData, encoding: .utf8) else {
        throw LibXrayBridgeError.invalidUTF8
    }
    payload["xrayJson"] = updatedXrayText
    invokeObj["payload"] = payload
    let updatedInvokeData = try JSONSerialization.data(
        withJSONObject: invokeObj,
        options: [.withoutEscapingSlashes]
    )
    guard let updatedInvokeText = String(data: updatedInvokeData, encoding: .utf8) else {
        throw LibXrayBridgeError.invalidUTF8
    }
    return updatedInvokeText
}

// MARK: - Simultaneous Multi-Node Hedged Request Racer & Bandwidth Aggregator

public final class ConcurrentBalancerDispatcher: @unchecked Sendable {
    private let listenPort: UInt16
    private let memberPorts: [UInt16]
    private let fanout: Int
    private var serverFD: Int32 = -1
    private let lock = NSLock()
    private var isStopped = false
    private var streamRotationCounter: Int = 0

    public init(listenPort: Int, memberPorts: [Int], fanout: Int) {
        self.listenPort = UInt16(clamping: listenPort)
        self.memberPorts = memberPorts.map { UInt16(clamping: $0) }
        self.fanout = max(2, min(fanout, max(2, memberPorts.count)))
    }

    public func start() throws {
        guard !memberPorts.isEmpty else { return }
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }

        var yes: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = listenPort.bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(fd, 256) == 0 else {
            let code = Int(errno)
            close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: code)
        }

        lock.lock()
        serverFD = fd
        isStopped = false
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.acceptLoop(listenFD: fd)
        }
    }

    public func stop() {
        lock.lock()
        isStopped = true
        let fd = serverFD
        serverFD = -1
        lock.unlock()
        if fd >= 0 {
            shutdown(fd, SHUT_RDWR)
            close(fd)
        }
    }

    deinit {
        stop()
    }

    private func nextCandidatePorts() -> [UInt16] {
        lock.lock()
        let start = streamRotationCounter % memberPorts.count
        streamRotationCounter &+= 1
        lock.unlock()

        let count = min(fanout, memberPorts.count)
        var selected: [UInt16] = []
        selected.reserveCapacity(count)
        for offset in 0..<count {
            selected.append(memberPorts[(start + offset) % memberPorts.count])
        }
        return selected
    }

    private func acceptLoop(listenFD: Int32) {
        while true {
            var clientAddr = sockaddr_in()
            var len = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    accept(listenFD, sockPtr, &len)
                }
            }
            if clientFD < 0 {
                lock.lock()
                let stopped = isStopped
                lock.unlock()
                if stopped { break }
                continue
            }

            Self.configureStreamSocket(clientFD)
            let candidates = nextCandidatePorts()
            DispatchQueue.global(qos: .userInitiated).async {
                Self.handleClient(clientFD: clientFD, candidatePorts: candidates)
            }
        }
    }

    private static func configureStreamSocket(_ fd: Int32) {
        var yes: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        _ = setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &yes, socklen_t(MemoryLayout<Int32>.size))
    }

    private static func handleClient(clientFD: Int32, candidatePorts: [UInt16]) {
        guard let requestBytes = readSOCKS5ConnectRequest(from: clientFD),
              requestBytes.count >= 4 else {
            close(clientFD)
            return
        }

        // Command 0x01 (TCP CONNECT): race multiple member ports concurrently.
        // Command 0x03 (UDP ASSOCIATE) / 0x02 (BIND): bind a single member and return its real bound relay address verbatim!
        let socksCommand = requestBytes[1]
        let effectiveCandidates = socksCommand == 0x01 ? candidatePorts : Array(candidatePorts.prefix(1))

        guard let winner = raceCandidates(ports: effectiveCandidates, requestPacket: requestBytes) else {
            let failReply: [UInt8] = [0x05, 0x05, 0x00, 0x01, 0, 0, 0, 0, 0, 0]
            _ = writeAll(fd: clientFD, bytes: failReply)
            close(clientFD)
            return
        }

        let winnerFD = winner.fd
        guard writeAll(fd: clientFD, bytes: winner.replyBytes) else {
            close(winnerFD)
            close(clientFD)
            return
        }

        // Full-duplex zero-overhead relay
        let doneGroup = DispatchGroup()
        doneGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            pumpHalfDuplex(from: clientFD, to: winnerFD)
            shutdown(winnerFD, SHUT_WR)
            doneGroup.leave()
        }

        pumpHalfDuplex(from: winnerFD, to: clientFD)
        shutdown(clientFD, SHUT_WR)
        doneGroup.wait()

        close(winnerFD)
        close(clientFD)
    }

    private static func readSOCKS5ConnectRequest(from fd: Int32) -> [UInt8]? {
        guard let head = readExact(fd: fd, count: 2), head[0] == 0x05 else { return nil }
        let nMethods = Int(head[1])
        guard nMethods > 0, readExact(fd: fd, count: nMethods) != nil else { return nil }
        guard writeAll(fd: fd, bytes: [0x05, 0x00]) else { return nil }

        guard let reqHead = readExact(fd: fd, count: 4), reqHead[0] == 0x05 else { return nil }
        var packet = reqHead
        switch reqHead[3] {
        case 0x01: // IPv4 (4 + 2)
            guard let tail = readExact(fd: fd, count: 6) else { return nil }
            packet.append(contentsOf: tail)
        case 0x04: // IPv6 (16 + 2)
            guard let tail = readExact(fd: fd, count: 18) else { return nil }
            packet.append(contentsOf: tail)
        case 0x03: // Domain (1 + len + 2)
            guard let lenByte = readExact(fd: fd, count: 1) else { return nil }
            let domainLen = Int(lenByte[0])
            guard let tail = readExact(fd: fd, count: domainLen + 2) else { return nil }
            packet.append(contentsOf: lenByte)
            packet.append(contentsOf: tail)
        default:
            return nil
        }
        return packet
    }

    private static func raceCandidates(ports: [UInt16], requestPacket: [UInt8]) -> (fd: Int32, replyBytes: [UInt8])? {
        final class RaceState: @unchecked Sendable {
            let lock = NSLock()
            let semaphore = DispatchSemaphore(value: 0)
            var winnerFD: Int32 = -1
            var winnerReply: [UInt8] = [0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0]
            var remaining: Int
            init(total: Int) { self.remaining = total }
        }

        let state = RaceState(total: ports.count)
        guard !ports.isEmpty else { return nil }

        for port in ports {
            DispatchQueue.global(qos: .userInitiated).async {
                let dialed = dialLocalSOCKS5Member(port: port, requestPacket: requestPacket)
                let candidateFD = dialed?.fd ?? -1
                var shouldSignal = false
                var closeImmediately = false

                state.lock.lock()
                if candidateFD >= 0 && state.winnerFD == -1 {
                    state.winnerFD = candidateFD
                    if let rep = dialed?.replyBytes {
                        state.winnerReply = rep
                    }
                    shouldSignal = true
                } else {
                    if candidateFD >= 0 {
                        closeImmediately = true
                    }
                    state.remaining -= 1
                    if state.remaining == 0 && state.winnerFD == -1 {
                        shouldSignal = true
                    }
                }
                state.lock.unlock()

                if closeImmediately {
                    close(candidateFD)
                }
                if shouldSignal {
                    state.semaphore.signal()
                }
            }
        }

        _ = state.semaphore.wait(timeout: .now() + 8.0)
        state.lock.lock()
        let resultFD = state.winnerFD
        let resultReply = state.winnerReply
        if resultFD == -1 {
            // Force any late arrivals to close immediately
            state.winnerFD = -2
        }
        state.lock.unlock()
        return resultFD >= 0 ? (resultFD, resultReply) : nil
    }

    private static func dialLocalSOCKS5Member(port: UInt16, requestPacket: [UInt8]) -> (fd: Int32, replyBytes: [UInt8])? {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return nil }
        configureStreamSocket(fd)

        var tv = timeval(tv_sec: 6, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard connected == 0 else {
            close(fd)
            return nil
        }

        guard writeAll(fd: fd, bytes: [0x05, 0x01, 0x00]),
              let authResp = readExact(fd: fd, count: 2),
              authResp[0] == 0x05, authResp[1] == 0x00,
              writeAll(fd: fd, bytes: requestPacket),
              let repHead = readExact(fd: fd, count: 4),
              repHead[0] == 0x05, repHead[1] == 0x00 else {
            close(fd)
            return nil
        }

        // Capture full SOCKS5 bound address reply so UDP ASSOCIATE relays the member's real UDP bind port
        var fullReply = repHead
        let drainOk: Bool
        switch repHead[3] {
        case 0x01:
            if let tail = readExact(fd: fd, count: 6) {
                fullReply.append(contentsOf: tail)
                drainOk = true
            } else {
                drainOk = false
            }
        case 0x04:
            if let tail = readExact(fd: fd, count: 18) {
                fullReply.append(contentsOf: tail)
                drainOk = true
            } else {
                drainOk = false
            }
        case 0x03:
            if let lenB = readExact(fd: fd, count: 1),
               let tail = readExact(fd: fd, count: Int(lenB[0]) + 2) {
                fullReply.append(contentsOf: lenB)
                fullReply.append(contentsOf: tail)
                drainOk = true
            } else {
                drainOk = false
            }
        default:
            drainOk = false
        }

        guard drainOk else {
            close(fd)
            return nil
        }

        // Clear socket timeout for streaming phase
        var zeroTV = timeval(tv_sec: 0, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &zeroTV, socklen_t(MemoryLayout<timeval>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &zeroTV, socklen_t(MemoryLayout<timeval>.size))
        return (fd, fullReply)
    }

    private static func pumpHalfDuplex(from src: Int32, to dst: Int32) {
        var buffer = [UInt8](repeating: 0, count: 32_768)
        while true {
            let n = buffer.withUnsafeMutableBytes { rawBuf in
                recv(src, rawBuf.baseAddress, rawBuf.count, 0)
            }
            if n <= 0 { break }
            let ok = buffer.withUnsafeBytes { rawBuf -> Bool in
                guard let base = rawBuf.baseAddress else { return false }
                var offset = 0
                while offset < n {
                    let written = send(dst, base.advanced(by: offset), n - offset, 0)
                    if written <= 0 { return false }
                    offset += written
                }
                return true
            }
            if !ok { break }
        }
    }

    private static func readExact(fd: Int32, count: Int) -> [UInt8]? {
        var buf = [UInt8](repeating: 0, count: count)
        var offset = 0
        while offset < count {
            let n = buf.withUnsafeMutableBytes { rawBuf in
                recv(fd, rawBuf.baseAddress?.advanced(by: offset), count - offset, 0)
            }
            if n <= 0 { return nil }
            offset += n
        }
        return buf
    }

    private static func writeAll(fd: Int32, bytes: [UInt8]) -> Bool {
        var offset = 0
        while offset < bytes.count {
            let n = bytes.withUnsafeBytes { rawBuf in
                send(fd, rawBuf.baseAddress?.advanced(by: offset), bytes.count - offset, 0)
            }
            if n <= 0 { return false }
            offset += n
        }
        return true
    }
}
