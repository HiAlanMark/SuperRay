import Foundation
import UniformTypeIdentifiers
import SwiftUI

public enum NodeConfigKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case outbound
    case rawFullConfig
    case loadBalancer

    public var id: String { rawValue }

    public var badgeTitle: String {
        switch self {
        case .outbound: return tr("单节点")
        case .rawFullConfig: return tr("完整配置")
        case .loadBalancer: return tr("负载均衡")
        }
    }
}

public enum LoadBalancerStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    case roundRobin
    case leastPing
    case leastLoad
    case concurrentRace

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .roundRobin: return tr("多节点顺序轮询")
        case .leastPing: return tr("最低 Ping 延迟优选")
        case .leastLoad: return tr("实际负载动态均衡")
        case .concurrentRace: return tr("多节点同时请求（带宽拉满）")
        }
    }

    public var shortTitle: String {
        switch self {
        case .roundRobin: return tr("顺序轮询")
        case .leastPing: return tr("最低延迟")
        case .leastLoad: return tr("实际负载")
        case .concurrentRace: return tr("并发叠加")
        }
    }

    public var subtitle: String {
        switch self {
        case .roundRobin:
            return tr("按顺序将连接轮流分发至各节点，均匀分摊单机流量")
        case .leastPing:
            return tr("后台实时探测延迟，自动切换至当前响应最快的可用节点")
        case .leastLoad:
            return tr("综合实际吞吐稳定性、延迟抖动与丢包率动态调度，避开拥堵节点")
        case .concurrentRace:
            return tr("同时向多个节点并发请求竞速并在多通道下并行传输，最大化总带宽")
        }
    }

    public var symbolName: String {
        switch self {
        case .roundRobin: return "arrow.triangle.2.circlepath"
        case .leastPing: return "bolt.horizontal"
        case .leastLoad: return "gauge.with.dots.needle.33percent"
        case .concurrentRace: return "point.3.connected.trianglepath.dotted"
        }
    }
}

public struct LoadBalancerConfig: Codable, Equatable, Hashable, Sendable {
    public var memberNodeIDs: [UUID]
    public var strategy: LoadBalancerStrategy
    public var probeURL: String
    public var probeIntervalSeconds: Int
    public var concurrentFanout: Int

    public init(
        memberNodeIDs: [UUID],
        strategy: LoadBalancerStrategy = .concurrentRace,
        probeURL: String = LatencyProbeService.defaultGoogleURLTestAddress,
        probeIntervalSeconds: Int = 30,
        concurrentFanout: Int = 3
    ) {
        self.memberNodeIDs = memberNodeIDs
        self.strategy = strategy
        self.probeURL = probeURL
        self.probeIntervalSeconds = max(10, min(300, probeIntervalSeconds))
        self.concurrentFanout = max(2, min(6, concurrentFanout))
    }
}

public struct ServerNode: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: NodeConfigKind
    public var protocolName: String
    public var address: String
    public var port: Int
    public var transport: String
    public var security: String
    public var jsonText: String
    public var shareLink: String?
    public var subscriptionID: UUID?
    public var groupName: String
    public var isFavorite: Bool
    public var latencyMs: Int?
    public var lastTestError: String?
    public var lastTestedAt: Date?
    public var balancerConfig: LoadBalancerConfig?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        kind: NodeConfigKind = .outbound,
        protocolName: String,
        address: String,
        port: Int,
        transport: String = "TCP",
        security: String = "TLS",
        jsonText: String,
        shareLink: String? = nil,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        isFavorite: Bool = false,
        latencyMs: Int? = nil,
        lastTestError: String? = nil,
        lastTestedAt: Date? = nil,
        balancerConfig: LoadBalancerConfig? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.protocolName = protocolName
        self.address = address
        self.port = port
        self.transport = transport
        self.security = security
        self.jsonText = jsonText
        self.shareLink = shareLink
        self.subscriptionID = subscriptionID
        self.groupName = groupName
        self.isFavorite = isFavorite
        self.latencyMs = latencyMs
        self.lastTestError = lastTestError
        self.lastTestedAt = lastTestedAt
        self.balancerConfig = balancerConfig
        self.createdAt = createdAt
    }

    /// Detects which underlying protocol kernel executes this node (`xray`, `extraCore`, `torOnion`, `openVPN`, `appleIKEv2`, `appleCiscoIPSec`, or `systemL2TP`).
    public var engineKind: SuperRayEngineKind {
        if kind == .loadBalancer || kind == .rawFullConfig {
            return .xray
        }
        return MultiEngineEnvelopeParser.detectEngine(from: jsonText)
    }

    /// Extracts the primary proxy outbound dictionary for single-outbound or raw full-config nodes.
    /// Always returns `nil` for `.loadBalancer` or non-Xray engines.
    public func extractedPrimaryOutboundDictionary() -> [String: Any]? {
        guard kind != .loadBalancer,
              engineKind == .xray,
              let data = jsonText.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        switch kind {
        case .outbound:
            if obj["protocol"] is String {
                return obj
            }
            if let list = obj["outbounds"] as? [[String: Any]] {
                return list.first { dict in
                    let p = ((dict["protocol"] as? String) ?? "").lowercased()
                    return !p.isEmpty && p != "freedom" && p != "blackhole" && p != "dns"
                }
            }
            return nil
        case .rawFullConfig:
            if let list = obj["outbounds"] as? [[String: Any]] {
                return list.first { dict in
                    let p = ((dict["protocol"] as? String) ?? "").lowercased()
                    return !p.isEmpty && p != "freedom" && p != "blackhole" && p != "dns"
                }
            }
            if obj["protocol"] is String {
                return obj
            }
            return nil
        case .loadBalancer:
            return nil
        }
    }

    /// Whether this node is a direct non-balancer node eligible to participate in a Load Balancer.
    public var canJoinLoadBalancer: Bool {
        switch kind {
        case .loadBalancer:
            return false
        case .outbound:
            return engineKind.supportsXrayRoutingAndBalancer
        case .rawFullConfig:
            return extractedPrimaryOutboundDictionary() != nil
        }
    }

    public var endpointSummary: String {
        switch kind {
        case .rawFullConfig:
            return tr("完整 JSON 配置")
        case .loadBalancer:
            let count = balancerConfig?.memberNodeIDs.count ?? 0
            let mode = balancerConfig?.strategy.shortTitle ?? tr("负载均衡")
            return trFormat("%@ · %d 个直通节点", mode, count)
        case .outbound:
            if engineKind == .torOnion {
                return tr("Tor 三跳洋葱路由网络 (.onion)")
            }
            if address.isEmpty {
                return protocolName
            }
            return port > 0 ? "\(address):\(port)" : address
        }
    }

    /// Clean single-line metadata in Apple / ChatGPT style (no noisy multi-badge clutter).
    public var conciseMetadata: String {
        switch kind {
        case .rawFullConfig:
            return tr("JSON 完整配置")
        case .loadBalancer:
            let count = balancerConfig?.memberNodeIDs.count ?? 0
            let strategyName = balancerConfig?.strategy.shortTitle ?? tr("负载均衡")
            return trFormat("负载均衡 · %@ · %d 个节点", strategyName, count)
        case .outbound:
            switch engineKind {
            case .torOnion:
                return tr("洋葱路由 · 三跳匿名链路 · .onion")
            case .openVPN:
                return "OpenVPN · \(transport.uppercased()) · \(address)\(port > 0 ? ":\(port)" : "")"
            case .appleIKEv2:
                return "IKEv2 · \(address)"
            case .appleCiscoIPSec:
                return "Cisco IPsec · \(address)"
            case .systemL2TP:
                return "L2TP/IPsec · \(address)"
            case .extraCore, .xray:
                var parts: [String] = [protocolName]
                let cleanTransport = transport.uppercased()
                if !cleanTransport.isEmpty && cleanTransport != "TCP" {
                    parts.append(cleanTransport)
                }
                let cleanSec = security.uppercased()
                if !cleanSec.isEmpty && cleanSec != "NONE" {
                    parts.append(cleanSec == "REALITY" ? "Reality" : cleanSec)
                }
                if !address.isEmpty {
                    parts.append(address)
                }
                return parts.joined(separator: " · ")
            }
        }
    }

    public enum LatencyTier: Sendable {
        case untested
        case fast
        case medium
        case slow
        case failed
    }

    public var latencyTier: LatencyTier {
        if let latencyMs {
            if latencyMs <= 260 { return .fast }
            if latencyMs <= 650 { return .medium }
            return .slow
        }
        if lastTestError != nil {
            return .failed
        }
        return .untested
    }

    public var latencyDisplay: String {
        if let latencyMs {
            return "\(latencyMs) ms"
        }
        if let err = lastTestError?.trimmingCharacters(in: .whitespacesAndNewlines), !err.isEmpty {
            return err.count <= 9 ? err : tr("不可达")
        }
        return tr("未测速")
    }

    /// Inspects an Xray outbound dictionary returned by `LibXray` and extracts metadata.
    public static func fromOutboundDictionary(
        _ outbound: [String: Any],
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackIndex: Int = 1
    ) throws -> ServerNode {
        let prettyData = try JSONSerialization.data(
            withJSONObject: outbound,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        let jsonText = String(data: prettyData, encoding: .utf8) ?? "{}"
        let rawTag = (outbound["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let proto = (outbound["protocol"] as? String) ?? "xray"

        var host = ""
        var port = 0
        if let settings = outbound["settings"] as? [String: Any] {
            if let vnext = (settings["vnext"] as? [[String: Any]])?.first {
                host = (vnext["address"] as? String) ?? ""
                port = (vnext["port"] as? Int) ?? 0
            } else if let servers = (settings["servers"] as? [[String: Any]])?.first {
                host = (servers["address"] as? String) ?? ""
                port = (servers["port"] as? Int) ?? 0
            } else if let address = settings["address"] as? String {
                host = address
                port = (settings["port"] as? Int) ?? 0
            } else if let peers = (settings["peers"] as? [[String: Any]])?.first,
                      let endpoint = peers["endpoint"] as? String {
                if let colonIdx = endpoint.lastIndex(of: ":"),
                   let parsedPort = Int(endpoint[endpoint.index(after: colonIdx)...]) {
                    var rawHost = String(endpoint[..<colonIdx])
                    if rawHost.hasPrefix("[") && rawHost.hasSuffix("]") {
                        rawHost.removeFirst()
                        rawHost.removeLast()
                    }
                    host = rawHost
                    port = parsedPort
                } else {
                    host = endpoint
                }
            }
        }

        let lowerProto = proto.lowercased()
        let displayProto: String = {
            if lowerProto == "hysteria" || lowerProto == "hysteria2" {
                return "HYSTERIA2"
            }
            if lowerProto == "socks" {
                return "SOCKS5"
            }
            return proto.uppercased()
        }()

        var transport = "TCP"
        var security = "NONE"
        if let stream = outbound["streamSettings"] as? [String: Any] {
            if let net = stream["network"] as? String, !net.isEmpty {
                transport = net.lowercased() == "hysteria" ? "QUIC" : net.uppercased()
            }
            if let sec = stream["security"] as? String, !sec.isEmpty {
                security = sec.uppercased()
            }
        } else if lowerProto == "hysteria2" || lowerProto == "hysteria" {
            transport = "QUIC"
            security = "TLS"
        } else if lowerProto == "wireguard" {
            transport = "UDP"
            security = "WG"
        }

        let cleanName: String
        if !rawTag.isEmpty && rawTag != "proxy" {
            cleanName = rawTag
        } else if !host.isEmpty {
            cleanName = "\(displayProto) • \(host)"
        } else {
            cleanName = "\(displayProto) 节点 #\(fallbackIndex)"
        }

        return ServerNode(
            name: cleanName,
            kind: .outbound,
            protocolName: displayProto,
            address: host,
            port: port,
            transport: transport,
            security: security,
            jsonText: jsonText,
            subscriptionID: subscriptionID,
            groupName: groupName
        )
    }
}

public struct SubscriptionSource: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var url: String
    public var userAgent: String
    public var ageSecretKey: String
    public var autoUpdateEnabled: Bool
    public var updateIntervalHours: Int
    public var lastUpdatedAt: Date?
    public var lastError: String?
    public var usedTrafficBytes: Int64?
    public var totalTrafficBytes: Int64?
    public var expireDate: Date?

    public init(
        id: UUID = UUID(),
        name: String,
        url: String,
        userAgent: String = "SuperRay/1.0",
        ageSecretKey: String = "",
        autoUpdateEnabled: Bool = true,
        updateIntervalHours: Int = 24,
        lastUpdatedAt: Date? = nil,
        lastError: String? = nil,
        usedTrafficBytes: Int64? = nil,
        totalTrafficBytes: Int64? = nil,
        expireDate: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.userAgent = userAgent
        self.ageSecretKey = ageSecretKey
        self.autoUpdateEnabled = autoUpdateEnabled
        self.updateIntervalHours = updateIntervalHours
        self.lastUpdatedAt = lastUpdatedAt
        self.lastError = lastError
        self.usedTrafficBytes = usedTrafficBytes
        self.totalTrafficBytes = totalTrafficBytes
        self.expireDate = expireDate
    }
}

public enum RoutingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case smart
    case globalProxy
    case directAll
    case customRules

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smart: return tr("区域分流")
        case .globalProxy: return tr("全局代理")
        case .directAll: return tr("全局直连")
        case .customRules: return tr("自定义")
        }
    }

    public var subtitle: String {
        switch self {
        case .smart: return tr("按目标 IP 所属国家或地区自动分流")
        case .globalProxy: return tr("所有网络流量均通过代理节点连接")
        case .directAll: return tr("所有网络流量直接连接，不经过代理")
        case .customRules: return tr("按自定义 IP 与规则顺序优先匹配")
        }
    }

    public var symbolName: String {
        switch self {
        case .smart: return "globe.americas"
        case .globalProxy: return "bolt.shield"
        case .directAll: return "arrow.up.right.circle"
        case .customRules: return "slider.horizontal.3"
        }
    }
}

public enum RegionIPRoutePolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case directSelected
    case proxySelected

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .directSelected: return tr("所选地区直连")
        case .proxySelected: return tr("仅代理所选地区")
        }
    }

    public var detail: String {
        switch self {
        case .directSelected:
            return tr("访问已选国家/地区的 IP 直接连接，其余流量走代理")
        case .proxySelected:
            return tr("仅访问已选国家/地区的 IP 走代理，其余流量全部直连")
        }
    }
}

public enum RouteAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case proxy
    case direct
    case block

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .proxy: return tr("代理")
        case .direct: return tr("直连")
        case .block: return tr("阻断")
        }
    }

    public var symbolName: String {
        switch self {
        case .proxy: return "bolt.shield.fill"
        case .direct: return "arrow.turn.up.right"
        case .block: return "hand.raised.slash.fill"
        }
    }
}

public enum RouteMatchField: String, Codable, CaseIterable, Identifiable, Sendable {
    case ipCIDR
    case geoip
    case domainSuffix
    case domainKeyword
    case domainFull
    case geosite

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ipCIDR: return tr("IP / CIDR 网段")
        case .geoip: return tr("GeoIP 国家码")
        case .domainSuffix: return tr("域名后缀")
        case .domainKeyword: return tr("域名关键词")
        case .domainFull: return tr("完整域名")
        case .geosite: return tr("GeoSite 分类")
        }
    }

    public var placeholder: String {
        switch self {
        case .ipCIDR: return tr("1.1.1.1/32 或 91.108.4.0/22")
        case .geoip: return tr("us、jp、sg 或 private")
        case .domainSuffix: return "openai.com"
        case .domainKeyword: return "github"
        case .domainFull: return "api.github.com"
        case .geosite: return "category-ads-all"
        }
    }

    public var isIPBased: Bool {
        self == .ipCIDR || self == .geoip
    }
}

public struct CustomRouteRule: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var matchField: RouteMatchField
    public var value: String
    public var action: RouteAction
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        matchField: RouteMatchField = .ipCIDR,
        value: String,
        action: RouteAction = .proxy,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.matchField = matchField
        self.value = value
        self.action = action
        self.isEnabled = isEnabled
    }
}

public enum ExternalRoutingFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case xrayRouting
    case clashRules
    case surgeRuleList
    case jsonRuleSet

    public var id: String { rawValue }

    public var badgeTitle: String {
        switch self {
        case .xrayRouting: return "Xray JSON"
        case .clashRules: return "Clash YAML"
        case .surgeRuleList: return "Rule List"
        case .jsonRuleSet: return "Rule-Set"
        }
    }

    public var localizedName: String {
        switch self {
        case .xrayRouting: return tr("Xray 分流配置")
        case .clashRules: return tr("Clash 分流规则")
        case .surgeRuleList: return tr("通用分流列表 (.list)")
        case .jsonRuleSet: return tr("结构化规则集 (JSON)")
        }
    }
}

public enum ExternalRuleActionPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case followRuleOrDefault
    case forceProxy
    case forceDirect
    case forceBlock

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .followRuleOrDefault: return tr("按原规则分流")
        case .forceProxy: return tr("全部走代理")
        case .forceDirect: return tr("全部直连")
        case .forceBlock: return tr("全部拦截")
        }
    }
}

public struct ExternalPortRouteRule: Codable, Equatable, Hashable, Sendable {
    public var ports: String
    public var domains: [String]
    public var ips: [String]
    public var action: RouteAction

    public init(
        ports: String,
        domains: [String] = [],
        ips: [String] = [],
        action: RouteAction
    ) {
        self.ports = ports
        self.domains = domains
        self.ips = ips
        self.action = action
    }
}

public struct ExternalRoutingRuleSet: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var format: ExternalRoutingFormat
    public var sourceURL: String?
    public var defaultAction: RouteAction
    public var actionPolicy: ExternalRuleActionPolicy
    public var isEnabled: Bool
    public var updatedAt: Date
    public var proxyDomains: [String]
    public var directDomains: [String]
    public var blockDomains: [String]
    public var proxyIPs: [String]
    public var directIPs: [String]
    public var blockIPs: [String]
    public var portRules: [ExternalPortRouteRule]
    public var suggestedDomainStrategy: String?

    public init(
        id: UUID = UUID(),
        name: String,
        format: ExternalRoutingFormat,
        sourceURL: String? = nil,
        defaultAction: RouteAction = .proxy,
        actionPolicy: ExternalRuleActionPolicy = .followRuleOrDefault,
        isEnabled: Bool = true,
        updatedAt: Date = Date(),
        proxyDomains: [String] = [],
        directDomains: [String] = [],
        blockDomains: [String] = [],
        proxyIPs: [String] = [],
        directIPs: [String] = [],
        blockIPs: [String] = [],
        portRules: [ExternalPortRouteRule] = [],
        suggestedDomainStrategy: String? = nil
    ) {
        self.id = id
        self.name = name
        self.format = format
        self.sourceURL = sourceURL
        self.defaultAction = defaultAction
        self.actionPolicy = actionPolicy
        self.isEnabled = isEnabled
        self.updatedAt = updatedAt
        self.proxyDomains = proxyDomains
        self.directDomains = directDomains
        self.blockDomains = blockDomains
        self.proxyIPs = proxyIPs
        self.directIPs = directIPs
        self.blockIPs = blockIPs
        self.portRules = portRules
        self.suggestedDomainStrategy = suggestedDomainStrategy
    }

    public var domainRuleCount: Int {
        proxyDomains.count + directDomains.count + blockDomains.count
    }

    public var ipRuleCount: Int {
        proxyIPs.count + directIPs.count + blockIPs.count
    }

    public var totalRuleCount: Int {
        domainRuleCount + ipRuleCount + portRules.count
    }
}

public enum MacPerAppVPNPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case onlySelectedAppsGlobalVPN
    case bypassSelectedAppsDirect

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .onlySelectedAppsGlobalVPN: return tr("仅指定应用走全局 VPN")
        case .bypassSelectedAppsDirect: return tr("排除指定应用（直连）")
        }
    }

    public var detail: String {
        switch self {
        case .onlySelectedAppsGlobalVPN:
            return tr("仅所选应用的全部流量走全局 VPN 通道，电脑上其余所有应用均保持本地直连")
        case .bypassSelectedAppsDirect:
            return tr("所选应用强制保持本地直连，电脑上其余应用按当前分流或全局模式运行")
        }
    }
}

public struct MacTargetAppItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var bundleIdentifier: String
    public var bundlePath: String
    public var isEnabled: Bool

    public init(
        id: String? = nil,
        displayName: String,
        bundleIdentifier: String,
        bundlePath: String,
        isEnabled: Bool = true
    ) {
        let cleanID = (id?.isEmpty == false)
            ? id!
            : (!bundleIdentifier.isEmpty ? bundleIdentifier : bundlePath)
        self.id = cleanID
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.bundlePath = bundlePath
        self.isEnabled = isEnabled
    }
}

public struct MacPerAppVPNConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var policy: MacPerAppVPNPolicy
    public var selectedApps: [MacTargetAppItem]

    public init(
        isEnabled: Bool = false,
        policy: MacPerAppVPNPolicy = .onlySelectedAppsGlobalVPN,
        selectedApps: [MacTargetAppItem] = []
    ) {
        self.isEnabled = isEnabled
        self.policy = policy
        self.selectedApps = selectedApps
    }

    public var activeApps: [MacTargetAppItem] {
        selectedApps.filter(\.isEnabled)
    }

    public var isEffectivelyActive: Bool {
        isEnabled && !activeApps.isEmpty
    }
}

public struct RoutingSettings: Codable, Equatable, Sendable {
    public var mode: RoutingMode
    public var selectedRegionCodes: [String]
    public var regionPolicy: RegionIPRoutePolicy
    public var bypassLAN: Bool
    public var blockAds: Bool
    public var includeCustomRulesInSmartMode: Bool
    public var includeExternalRuleSetsInSmartMode: Bool
    public var proxyDNS: String
    public var directDNS: String
    public var enableSniffing: Bool
    public var sniffingRouteOnly: Bool
    public var enableFakeDNS: Bool
    public var enableFragment: Bool
    public var fragmentLength: String
    public var fragmentInterval: String
    public var enableLanShare: Bool
    public var lanSharePort: Int
    public var domainStrategy: String
    public var customRules: [CustomRouteRule]
    public var externalRuleSets: [ExternalRoutingRuleSet]
    public var macPerAppVPN: MacPerAppVPNConfig

    public init(
        mode: RoutingMode = .smart,
        selectedRegionCodes: [String] = [],
        regionPolicy: RegionIPRoutePolicy = .directSelected,
        bypassLAN: Bool = true,
        blockAds: Bool = false,
        includeCustomRulesInSmartMode: Bool = true,
        includeExternalRuleSetsInSmartMode: Bool = true,
        proxyDNS: String = "tcp://1.1.1.1",
        directDNS: String = "tcp://8.8.8.8",
        enableSniffing: Bool = true,
        sniffingRouteOnly: Bool = false,
        enableFakeDNS: Bool = false,
        enableFragment: Bool = false,
        fragmentLength: String = "100-200",
        fragmentInterval: String = "10-20",
        enableLanShare: Bool = false,
        lanSharePort: Int = 10808,
        domainStrategy: String = "IPOnDemand",
        customRules: [CustomRouteRule] = [],
        externalRuleSets: [ExternalRoutingRuleSet] = [],
        macPerAppVPN: MacPerAppVPNConfig = MacPerAppVPNConfig()
    ) {
        self.mode = mode
        self.selectedRegionCodes = GeoIPRegionCatalog.normalizeCodes(selectedRegionCodes)
        self.regionPolicy = regionPolicy
        self.bypassLAN = bypassLAN
        self.blockAds = blockAds
        self.includeCustomRulesInSmartMode = includeCustomRulesInSmartMode
        self.includeExternalRuleSetsInSmartMode = includeExternalRuleSetsInSmartMode
        self.proxyDNS = proxyDNS
        self.directDNS = directDNS
        self.enableSniffing = enableSniffing
        self.sniffingRouteOnly = sniffingRouteOnly
        self.enableFakeDNS = enableFakeDNS
        self.enableFragment = enableFragment
        self.fragmentLength = fragmentLength
        self.fragmentInterval = fragmentInterval
        self.enableLanShare = enableLanShare
        self.lanSharePort = lanSharePort
        self.domainStrategy = domainStrategy
        self.customRules = customRules
        self.externalRuleSets = externalRuleSets
        self.macPerAppVPN = macPerAppVPN
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.mode = try container.decodeIfPresent(RoutingMode.self, forKey: .mode) ?? .smart
        let decodedRegions = try container.decodeIfPresent([String].self, forKey: .selectedRegionCodes)
        let isLegacySchema = decodedRegions == nil
        self.selectedRegionCodes = GeoIPRegionCatalog.normalizeCodes(decodedRegions ?? [])
        self.regionPolicy = try container.decodeIfPresent(RegionIPRoutePolicy.self, forKey: .regionPolicy) ?? .directSelected
        self.bypassLAN = try container.decodeIfPresent(Bool.self, forKey: .bypassLAN) ?? true
        self.blockAds = try container.decodeIfPresent(Bool.self, forKey: .blockAds) ?? false
        self.includeCustomRulesInSmartMode = try container.decodeIfPresent(Bool.self, forKey: .includeCustomRulesInSmartMode) ?? true
        self.includeExternalRuleSetsInSmartMode = try container.decodeIfPresent(Bool.self, forKey: .includeExternalRuleSetsInSmartMode) ?? true
        self.proxyDNS = try container.decodeIfPresent(String.self, forKey: .proxyDNS) ?? "tcp://1.1.1.1"
        let rawDirectDNS = try container.decodeIfPresent(String.self, forKey: .directDNS) ?? "tcp://8.8.8.8"
        self.directDNS = (isLegacySchema && rawDirectDNS == "tcp://223.5.5.5") ? "tcp://8.8.8.8" : rawDirectDNS
        self.enableSniffing = try container.decodeIfPresent(Bool.self, forKey: .enableSniffing) ?? true
        self.sniffingRouteOnly = try container.decodeIfPresent(Bool.self, forKey: .sniffingRouteOnly) ?? false
        self.enableFakeDNS = try container.decodeIfPresent(Bool.self, forKey: .enableFakeDNS) ?? false
        self.enableFragment = try container.decodeIfPresent(Bool.self, forKey: .enableFragment) ?? false
        self.fragmentLength = try container.decodeIfPresent(String.self, forKey: .fragmentLength) ?? "100-200"
        self.fragmentInterval = try container.decodeIfPresent(String.self, forKey: .fragmentInterval) ?? "10-20"
        self.enableLanShare = try container.decodeIfPresent(Bool.self, forKey: .enableLanShare) ?? false
        self.lanSharePort = try container.decodeIfPresent(Int.self, forKey: .lanSharePort) ?? 10808

        let savedStrategy = try container.decodeIfPresent(String.self, forKey: .domainStrategy)
        if isLegacySchema {
            self.domainStrategy = "IPOnDemand"
        } else {
            self.domainStrategy = savedStrategy ?? "IPOnDemand"
        }

        let decodedRules = try container.decodeIfPresent([CustomRouteRule].self, forKey: .customRules) ?? []
        if isLegacySchema {
            // Strip legacy hardcoded China starter rules while preserving any user-added custom rules
            let legacySeedNames: Set<String> = ["广告与追踪拦截", "AI 服务加速", "国内站点直连", "国内 IP 直连"]
            self.customRules = decodedRules.filter { !legacySeedNames.contains($0.name) }
        } else {
            self.customRules = decodedRules
        }
        self.externalRuleSets = try container.decodeIfPresent([ExternalRoutingRuleSet].self, forKey: .externalRuleSets) ?? []
        self.macPerAppVPN = try container.decodeIfPresent(MacPerAppVPNConfig.self, forKey: .macPerAppVPN) ?? MacPerAppVPNConfig()
    }

    public var normalizedRegions: [String] {
        GeoIPRegionCatalog.normalizeCodes(selectedRegionCodes)
    }

    public var liveSummary: String {
        #if os(macOS)
        if macPerAppVPN.isEffectivelyActive {
            let count = macPerAppVPN.activeApps.count
            switch macPerAppVPN.policy {
            case .onlySelectedAppsGlobalVPN:
                return trFormat("指定 %d 个应用全局 VPN · 其余应用直连", count)
            case .bypassSelectedAppsDirect:
                return trFormat("已排除 %d 个应用直连 · 其余正常代理", count)
            }
        }
        #endif
        switch mode {
        case .smart:
            let regions = normalizedRegions
            if regions.isEmpty {
                return tr("点击分流页选择需要按 IP 分流的国家与地区")
            }
            let summary = GeoIPRegionCatalog.formatSummary(for: regions, maxNames: 3)
            switch regionPolicy {
            case .directSelected:
                return trFormat("%@ IP 直连 · 其余走代理", summary)
            case .proxySelected:
                return trFormat("仅%@ IP 走代理 · 其余直连", summary)
            }
        case .globalProxy, .customRules, .directAll:
            return mode.subtitle
        }
    }
}

public enum NodeSortOrder: String, Codable, CaseIterable, Identifiable, Sendable {
    case manual
    case latency
    case name

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .manual: return tr("默认顺序")
        case .latency: return tr("最低延迟")
        case .name: return tr("名称排序")
        }
    }
}

public enum SuperRayGlassIconOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case autoSystem = "AppIcon"
    case lightFixed = "AppIconLight"
    case darkFixed = "AppIconDark"
    case officialBlue = "SuperRayBlue"

    public var id: String { rawValue }

    /// `nil` represents the primary automatic app icon (`AppIcon`).
    public var alternateIconName: String? {
        self == .autoSystem ? nil : rawValue
    }

    public var displayName: String {
        switch self {
        case .autoSystem: return tr("自动（跟随系统）")
        case .lightFixed: return tr("浅色图标")
        case .darkFixed: return tr("深色图标")
        case .officialBlue: return tr("星蓝图标")
        }
    }

    public var shortDisplayName: String {
        switch self {
        case .autoSystem: return tr("自动")
        case .lightFixed: return tr("浅色")
        case .darkFixed: return tr("深色")
        case .officialBlue: return tr("星蓝")
        }
    }

    public func previewAssetName(for colorScheme: ColorScheme) -> String {
        switch self {
        case .autoSystem:
            return colorScheme == .dark ? "BrandIconDarkFixed" : "BrandIconLightFixed"
        case .lightFixed:
            return "BrandIconLightFixed"
        case .darkFixed:
            return "BrandIconDarkFixed"
        case .officialBlue:
            return "BrandIconBlue"
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "AppIcon"
        switch raw {
        case "AppIconLight":
            self = .lightFixed
        case "AppIconDark":
            self = .darkFixed
        case "SuperRayBlue":
            self = .officialBlue
        default:
            self = .autoSystem
        }
    }
}

public enum GlassAppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case lightGlass
    case darkGlass

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return tr("系统")
        case .lightGlass: return tr("浅色")
        case .darkGlass: return tr("深色")
        }
    }

    public var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .lightGlass: return "sun.max"
        case .darkGlass: return "moon"
        }
    }

    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .lightGlass: return .light
        case .darkGlass: return .dark
        }
    }
}

public enum MacTriStateOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case followNode
    case forceEnable
    case forceDisable

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .followNode: return tr("跟随节点默认")
        case .forceEnable: return tr("强制开启")
        case .forceDisable: return tr("强制关闭")
        }
    }
}

public enum MacDNSQueryStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    case autoByTunnel
    case useIP
    case useIPv4
    case useIPv6

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .autoByTunnel: return tr("自动跟随隧道双栈")
        case .useIP: return "UseIP (IPv4 + IPv6)"
        case .useIPv4: return tr("UseIPv4 (仅 IPv4)")
        case .useIPv6: return tr("UseIPv6 (仅 IPv6)")
        }
    }
}

public struct MacDesktopProConfig: Codable, Equatable, Sendable {
    public static let defaultBypassText = "127.0.0.1, localhost, *.local, 169.254/16, 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16"

    // 1. Local Ports & Bind Policy
    public var preferredSocksPort: Int
    public var preferredHttpPort: Int
    public var captureProxyPort: Int
    public var autoFallbackOnPortConflict: Bool
    public var bindLoopbackOnly: Bool
    public var enableSocksUDP: Bool
    public var httpAllowTransparent: Bool
    public var systemProxyBypassList: String

    // 2. Xray Policy Level-0 Connection Pool & Buffer Tuning
    public var handshakeTimeoutSec: Int
    public var connIdleTimeoutSec: Int
    public var uplinkOnlySec: Int
    public var downlinkOnlySec: Int
    public var bufferSizeKB: Int

    // 3. Socket (`sockopt`), Global `Mux.Cool`, Sniffing & DNS Engine
    public var tcpFastOpenPolicy: MacTriStateOption
    public var tcpNoDelay: Bool
    public var tcpKeepAliveIntervalSec: Int
    public var overrideGlobalMux: Bool
    public var globalMuxConcurrency: Int
    public var globalXudpConcurrency: Int
    public var dnsQueryStrategy: MacDNSQueryStrategy
    public var disableDNSCache: Bool
    public var disableDNSFallback: Bool
    public var dnsClientSubnet: String
    public var sniffMetadataOnly: Bool
    public var sniffDomainsExcluded: String

    // 4. Telemetry & Live Stream Inspection
    public var telemetryIntervalMs: Int
    public var enableLiveAccessLogStream: Bool
    public var menuBarShowLiveSpeed: Bool

    public init(
        preferredSocksPort: Int = 10809,
        preferredHttpPort: Int = 10810,
        captureProxyPort: Int = 10888,
        autoFallbackOnPortConflict: Bool = true,
        bindLoopbackOnly: Bool = true,
        enableSocksUDP: Bool = true,
        httpAllowTransparent: Bool = false,
        systemProxyBypassList: String = Self.defaultBypassText,
        handshakeTimeoutSec: Int = 4,
        connIdleTimeoutSec: Int = 300,
        uplinkOnlySec: Int = 2,
        downlinkOnlySec: Int = 5,
        bufferSizeKB: Int = 512,
        tcpFastOpenPolicy: MacTriStateOption = .followNode,
        tcpNoDelay: Bool = true,
        tcpKeepAliveIntervalSec: Int = 30,
        overrideGlobalMux: Bool = false,
        globalMuxConcurrency: Int = 8,
        globalXudpConcurrency: Int = 16,
        dnsQueryStrategy: MacDNSQueryStrategy = .autoByTunnel,
        disableDNSCache: Bool = false,
        disableDNSFallback: Bool = false,
        dnsClientSubnet: String = "",
        sniffMetadataOnly: Bool = false,
        sniffDomainsExcluded: String = "courier.push.apple.com",
        telemetryIntervalMs: Int = 1000,
        enableLiveAccessLogStream: Bool = true,
        menuBarShowLiveSpeed: Bool = true
    ) {
        self.preferredSocksPort = max(1025, min(65535, preferredSocksPort))
        self.preferredHttpPort = max(1025, min(65535, preferredHttpPort))
        self.captureProxyPort = max(1025, min(65535, captureProxyPort))
        self.autoFallbackOnPortConflict = autoFallbackOnPortConflict
        self.bindLoopbackOnly = bindLoopbackOnly
        self.enableSocksUDP = enableSocksUDP
        self.httpAllowTransparent = httpAllowTransparent
        self.systemProxyBypassList = systemProxyBypassList
        self.handshakeTimeoutSec = max(2, min(30, handshakeTimeoutSec))
        self.connIdleTimeoutSec = max(30, min(3600, connIdleTimeoutSec))
        self.uplinkOnlySec = max(0, min(15, uplinkOnlySec))
        self.downlinkOnlySec = max(0, min(30, downlinkOnlySec))
        self.bufferSizeKB = max(0, min(4096, bufferSizeKB))
        self.tcpFastOpenPolicy = tcpFastOpenPolicy
        self.tcpNoDelay = tcpNoDelay
        self.tcpKeepAliveIntervalSec = max(0, min(120, tcpKeepAliveIntervalSec))
        self.overrideGlobalMux = overrideGlobalMux
        self.globalMuxConcurrency = max(1, min(32, globalMuxConcurrency))
        self.globalXudpConcurrency = max(1, min(32, globalXudpConcurrency))
        self.dnsQueryStrategy = dnsQueryStrategy
        self.disableDNSCache = disableDNSCache
        self.disableDNSFallback = disableDNSFallback
        self.dnsClientSubnet = dnsClientSubnet
        self.sniffMetadataOnly = sniffMetadataOnly
        self.sniffDomainsExcluded = sniffDomainsExcluded
        self.telemetryIntervalMs = [500, 1000, 2000].contains(telemetryIntervalMs) ? telemetryIntervalMs : 1000
        self.enableLiveAccessLogStream = enableLiveAccessLogStream
        self.menuBarShowLiveSpeed = menuBarShowLiveSpeed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            preferredSocksPort: try c.decodeIfPresent(Int.self, forKey: .preferredSocksPort) ?? 10809,
            preferredHttpPort: try c.decodeIfPresent(Int.self, forKey: .preferredHttpPort) ?? 10810,
            captureProxyPort: try c.decodeIfPresent(Int.self, forKey: .captureProxyPort) ?? 10888,
            autoFallbackOnPortConflict: try c.decodeIfPresent(Bool.self, forKey: .autoFallbackOnPortConflict) ?? true,
            bindLoopbackOnly: try c.decodeIfPresent(Bool.self, forKey: .bindLoopbackOnly) ?? true,
            enableSocksUDP: try c.decodeIfPresent(Bool.self, forKey: .enableSocksUDP) ?? true,
            httpAllowTransparent: try c.decodeIfPresent(Bool.self, forKey: .httpAllowTransparent) ?? false,
            systemProxyBypassList: try c.decodeIfPresent(String.self, forKey: .systemProxyBypassList) ?? Self.defaultBypassText,
            handshakeTimeoutSec: try c.decodeIfPresent(Int.self, forKey: .handshakeTimeoutSec) ?? 4,
            connIdleTimeoutSec: try c.decodeIfPresent(Int.self, forKey: .connIdleTimeoutSec) ?? 300,
            uplinkOnlySec: try c.decodeIfPresent(Int.self, forKey: .uplinkOnlySec) ?? 2,
            downlinkOnlySec: try c.decodeIfPresent(Int.self, forKey: .downlinkOnlySec) ?? 5,
            bufferSizeKB: try c.decodeIfPresent(Int.self, forKey: .bufferSizeKB) ?? 512,
            tcpFastOpenPolicy: try c.decodeIfPresent(MacTriStateOption.self, forKey: .tcpFastOpenPolicy) ?? .followNode,
            tcpNoDelay: try c.decodeIfPresent(Bool.self, forKey: .tcpNoDelay) ?? true,
            tcpKeepAliveIntervalSec: try c.decodeIfPresent(Int.self, forKey: .tcpKeepAliveIntervalSec) ?? 30,
            overrideGlobalMux: try c.decodeIfPresent(Bool.self, forKey: .overrideGlobalMux) ?? false,
            globalMuxConcurrency: try c.decodeIfPresent(Int.self, forKey: .globalMuxConcurrency) ?? 8,
            globalXudpConcurrency: try c.decodeIfPresent(Int.self, forKey: .globalXudpConcurrency) ?? 16,
            dnsQueryStrategy: try c.decodeIfPresent(MacDNSQueryStrategy.self, forKey: .dnsQueryStrategy) ?? .autoByTunnel,
            disableDNSCache: try c.decodeIfPresent(Bool.self, forKey: .disableDNSCache) ?? false,
            disableDNSFallback: try c.decodeIfPresent(Bool.self, forKey: .disableDNSFallback) ?? false,
            dnsClientSubnet: try c.decodeIfPresent(String.self, forKey: .dnsClientSubnet) ?? "",
            sniffMetadataOnly: try c.decodeIfPresent(Bool.self, forKey: .sniffMetadataOnly) ?? false,
            sniffDomainsExcluded: try c.decodeIfPresent(String.self, forKey: .sniffDomainsExcluded) ?? "courier.push.apple.com",
            telemetryIntervalMs: try c.decodeIfPresent(Int.self, forKey: .telemetryIntervalMs) ?? 1000,
            enableLiveAccessLogStream: try c.decodeIfPresent(Bool.self, forKey: .enableLiveAccessLogStream) ?? true,
            menuBarShowLiveSpeed: try c.decodeIfPresent(Bool.self, forKey: .menuBarShowLiveSpeed) ?? true
        )
    }

    public var parsedSystemProxyBypassDomains: [String] {
        systemProxyBypassList
            .components(separatedBy: CharacterSet(charactersIn: ",;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public var parsedSniffExcludedDomains: [String] {
        sniffDomainsExcluded
            .components(separatedBy: CharacterSet(charactersIn: ",;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

public struct AppPreferences: Codable, Equatable, Sendable {
    public var pingURL: String
    public var pingProbeMode: PingProbeMode
    public var pingTimeoutSeconds: Int
    public var pingWarmMode: Bool
    public var autoSelectFastest: Bool
    public var enableRuntimeLogs: Bool
    public var logLevel: String
    public var glassAtmosphereIntensity: Double
    public var appearanceMode: GlassAppearanceMode
    public var selectedIcon: SuperRayGlassIconOption
    public var language: AppLanguage
    public var biometricProtectSecrets: Bool
    public var macConfigureSystemProxy: Bool
    public var showMenuBarExtra: Bool
    public var macPro: MacDesktopProConfig
    public var neverRemindAppUpdates: Bool
    public var skippedAppVersion: String
    public var lastAppUpdateCheckTimestamp: Double
    public var migratedToGooglePingURL: Bool
    public var migratedToAccurateWarmPing: Bool
    public var migratedToHTTPS443Warm204: Bool

    public init(
        pingURL: String = LatencyProbeService.defaultGoogleURLTestAddress,
        pingProbeMode: PingProbeMode = .urlTestWithTCPFallback,
        pingTimeoutSeconds: Int = 5,
        pingWarmMode: Bool = true,
        autoSelectFastest: Bool = false,
        enableRuntimeLogs: Bool = true,
        logLevel: String = "warning",
        glassAtmosphereIntensity: Double = 0.65,
        appearanceMode: GlassAppearanceMode = .system,
        selectedIcon: SuperRayGlassIconOption = .autoSystem,
        language: AppLanguage = .system,
        biometricProtectSecrets: Bool = false,
        macConfigureSystemProxy: Bool = true,
        showMenuBarExtra: Bool = true,
        macPro: MacDesktopProConfig = MacDesktopProConfig(),
        neverRemindAppUpdates: Bool = false,
        skippedAppVersion: String = "",
        lastAppUpdateCheckTimestamp: Double = 0,
        migratedToGooglePingURL: Bool = true,
        migratedToAccurateWarmPing: Bool = true,
        migratedToHTTPS443Warm204: Bool = true
    ) {
        self.pingURL = pingURL
        self.pingProbeMode = pingProbeMode
        self.pingTimeoutSeconds = pingTimeoutSeconds
        self.pingWarmMode = pingWarmMode
        self.autoSelectFastest = autoSelectFastest
        self.enableRuntimeLogs = enableRuntimeLogs
        self.logLevel = logLevel
        self.glassAtmosphereIntensity = glassAtmosphereIntensity
        self.appearanceMode = appearanceMode
        self.selectedIcon = selectedIcon
        self.language = language
        self.biometricProtectSecrets = biometricProtectSecrets
        self.macConfigureSystemProxy = macConfigureSystemProxy
        self.showMenuBarExtra = showMenuBarExtra
        self.macPro = macPro
        self.neverRemindAppUpdates = neverRemindAppUpdates
        self.skippedAppVersion = skippedAppVersion
        self.lastAppUpdateCheckTimestamp = lastAppUpdateCheckTimestamp
        self.migratedToGooglePingURL = migratedToGooglePingURL
        self.migratedToAccurateWarmPing = migratedToAccurateWarmPing
        self.migratedToHTTPS443Warm204 = migratedToHTTPS443Warm204
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let migratedHTTPS443 = try container.decodeIfPresent(Bool.self, forKey: .migratedToHTTPS443Warm204) ?? false
        let decodedURL = try container.decodeIfPresent(String.self, forKey: .pingURL) ?? LatencyProbeService.defaultGoogleURLTestAddress
        if !migratedHTTPS443 && (
            decodedURL == "http://www.gstatic.com/generate_204"
            || decodedURL == "http://clients3.google.com/generate_204"
            || decodedURL == "https://cp.cloudflare.com/"
        ) {
            self.pingURL = LatencyProbeService.defaultGoogleURLTestAddress
        } else {
            self.pingURL = decodedURL
        }
        self.migratedToGooglePingURL = true
        self.migratedToHTTPS443Warm204 = true
        self.pingProbeMode = try container.decodeIfPresent(PingProbeMode.self, forKey: .pingProbeMode) ?? .urlTestWithTCPFallback
        self.pingTimeoutSeconds = try container.decodeIfPresent(Int.self, forKey: .pingTimeoutSeconds) ?? 5
        self.pingWarmMode = try container.decodeIfPresent(Bool.self, forKey: .pingWarmMode) ?? false
        self.migratedToAccurateWarmPing = true
        self.autoSelectFastest = try container.decodeIfPresent(Bool.self, forKey: .autoSelectFastest) ?? false
        self.enableRuntimeLogs = try container.decodeIfPresent(Bool.self, forKey: .enableRuntimeLogs) ?? true
        self.logLevel = try container.decodeIfPresent(String.self, forKey: .logLevel) ?? "warning"
        self.glassAtmosphereIntensity = try container.decodeIfPresent(Double.self, forKey: .glassAtmosphereIntensity) ?? 0.65
        self.appearanceMode = try container.decodeIfPresent(GlassAppearanceMode.self, forKey: .appearanceMode) ?? .system
        self.selectedIcon = try container.decodeIfPresent(SuperRayGlassIconOption.self, forKey: .selectedIcon) ?? .autoSystem
        self.language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        self.biometricProtectSecrets = try container.decodeIfPresent(Bool.self, forKey: .biometricProtectSecrets) ?? false
        self.macConfigureSystemProxy = try container.decodeIfPresent(Bool.self, forKey: .macConfigureSystemProxy) ?? true
        self.showMenuBarExtra = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarExtra) ?? true
        self.macPro = try container.decodeIfPresent(MacDesktopProConfig.self, forKey: .macPro) ?? MacDesktopProConfig()
        self.neverRemindAppUpdates = try container.decodeIfPresent(Bool.self, forKey: .neverRemindAppUpdates) ?? false
        self.skippedAppVersion = try container.decodeIfPresent(String.self, forKey: .skippedAppVersion) ?? ""
        self.lastAppUpdateCheckTimestamp = try container.decodeIfPresent(Double.self, forKey: .lastAppUpdateCheckTimestamp) ?? 0
    }
}

public struct ThroughputSample: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let downlinkBps: Int64
    public let uplinkBps: Int64
    public let proxyDownlinkBps: Int64
    public let directDownlinkBps: Int64

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        downlinkBps: Int64 = 0,
        uplinkBps: Int64 = 0,
        proxyDownlinkBps: Int64 = 0,
        directDownlinkBps: Int64 = 0
    ) {
        self.id = id
        self.timestamp = timestamp
        self.downlinkBps = downlinkBps
        self.uplinkBps = uplinkBps
        self.proxyDownlinkBps = proxyDownlinkBps
        self.directDownlinkBps = directDownlinkBps
    }
}

public struct TrafficTelemetry: Equatable, Sendable {
    public var uplinkBytes: Int64 = 0
    public var downlinkBytes: Int64 = 0
    public var uplinkRateBytesPerSec: Int64 = 0
    public var downlinkRateBytesPerSec: Int64 = 0

    // Per-Outbound Split-Routing Breakdown (`proxy` / `lb-*` vs `direct` vs `block`)
    public var proxyUplinkBytes: Int64 = 0
    public var proxyDownlinkBytes: Int64 = 0
    public var proxyUplinkRateBps: Int64 = 0
    public var proxyDownlinkRateBps: Int64 = 0

    public var directUplinkBytes: Int64 = 0
    public var directDownlinkBytes: Int64 = 0
    public var directUplinkRateBps: Int64 = 0
    public var directDownlinkRateBps: Int64 = 0

    public var blockedUplinkBytes: Int64 = 0

    // Per-Inbound Protocol Channel Breakdown (`SOCKS5/TUN` vs `HTTP/HTTPS` vs `LAN`)
    public var socksInboundBytes: Int64 = 0
    public var httpInboundBytes: Int64 = 0
    public var lanInboundBytes: Int64 = 0

    // Load Balancer Member Distribution (`lb-node-*` / `lb-member-*` -> cumulative bytes)
    public var balancerMemberBytes: [String: Int64] = [:]

    // Xray-core Go Runtime Memory & GC Telemetry (`/debug/vars -> memstats`)
    public var coreHeapAllocBytes: Int64 = 0
    public var coreSysMemoryBytes: Int64 = 0
    public var coreTotalAllocBytes: Int64 = 0
    public var coreGCCycles: Int = 0

    public init() {}

    public var totalProxyBytes: Int64 { proxyUplinkBytes + proxyDownlinkBytes }
    public var totalDirectBytes: Int64 { directUplinkBytes + directDownlinkBytes }
}

public extension UTType {
    static var superRayPackage: UTType {
        UTType(exportedAs: "com.superray.app.package", conformingTo: .data)
    }
}

public struct SuperRayBackupArchive: Codable, Sendable {
    public var formatVersion: Int = 1
    public var exportedAt: Date
    public var selectedNodeID: UUID?
    public var nodes: [ServerNode]
    public var subscriptions: [SubscriptionSource]
    public var routing: RoutingSettings
    public var tunnel: SuperRayTunnelOptions
    public var preferences: AppPreferences
    public var trafficMetering: TrafficMeteringConfiguration? = nil
}

public struct SuperRayBackupFileDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.superRayPackage, .json, .data] }
    public static var writableContentTypes: [UTType] { [.superRayPackage, .json] }
    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        guard let content = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = content
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Exclusive `superray://` Deep-Link & `.superray` Package Codec (Zero App-Hijacking Apple Share Protocol)

public struct SuperRaySharePackage: Codable, Sendable {
    public static let currentMagic = "SUPERRAY_SHARE_V1"

    public var magic: String = Self.currentMagic
    public var appName: String = SuperRayConstants.appName
    public var exportedAt: Date = Date()
    public var primaryTitle: String
    public var nodes: [ServerNode]
    public var subscriptions: [SubscriptionSource]

    public init(
        primaryTitle: String,
        nodes: [ServerNode] = [],
        subscriptions: [SubscriptionSource] = []
    ) {
        self.primaryTitle = primaryTitle
        self.nodes = nodes
        self.subscriptions = subscriptions
    }
}

public enum SuperRayDecodedIncomingShare: Sendable {
    case compactShareLink(link: String, name: String?, groupName: String?)
    case package(SuperRaySharePackage)
    case subscription(name: String, url: String)
}

public enum SuperRayShareCodec {
    private struct CompactLinkPayload: Codable {
        var n: String
        var g: String
        var l: String
    }

    private static func canUseLosslessCompactShareLink(for node: ServerNode) -> Bool {
        guard node.kind == .outbound else { return false }
        if node.engineKind == .xray,
           let data = node.jsonText.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let mux = obj["mux"] as? [String: Any], (mux["enabled"] as? Bool) == true {
                return false
            }
            if let stream = obj["streamSettings"] as? [String: Any],
               let sockopt = stream["sockopt"] as? [String: Any],
               !sockopt.isEmpty {
                return false
            }
        }
        if node.engineKind == .extraCore,
           let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: node.jsonText) {
            if !spec.sshPrivateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !spec.sshClientVersion.isEmpty {
                return false
            }
        }
        return true
    }

    /// Encodes a single `ServerNode` (including any referenced member or front-hop nodes!)
    /// into an exclusive `superray://import?v=1&...` URL that ONLY `SuperRay` opens on iOS / iPadOS / macOS.
    public static func makeExclusiveNodeURL(for node: ServerNode, allNodes: [ServerNode] = []) -> URL? {
        // Fast compact path for QR density ONLY when standard shareLink is 100% lossless for this node
        if canUseLosslessCompactShareLink(for: node),
           let link = node.shareLink?.trimmingCharacters(in: .whitespacesAndNewlines),
           !link.isEmpty,
           link.count <= 680 {
            let compact = CompactLinkPayload(n: node.name, g: node.groupName, l: link)
            if let raw = try? JSONEncoder().encode(compact),
               let token = compressToBase64URL(raw) {
                var comps = URLComponents()
                comps.scheme = SuperRayConstants.urlScheme
                comps.host = "import"
                comps.queryItems = [
                    URLQueryItem(name: "v", value: "1"),
                    URLQueryItem(name: "p", value: token),
                ]
                if let built = comps.url {
                    return built
                }
            }
        }

        // Lossless envelope path for WireGuard, HTTP, Custom Outbound JSON, Raw Full Config, and Load Balancers
        let bundled = collectBundledNodes(for: [node], allNodes: allNodes)
        let pkg = SuperRaySharePackage(primaryTitle: node.name, nodes: bundled)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(pkg),
              let token = compressToBase64URL(raw) else {
            return nil
        }
        var comps = URLComponents()
        comps.scheme = SuperRayConstants.urlScheme
        comps.host = "import"
        comps.queryItems = [
            URLQueryItem(name: "v", value: "1"),
            URLQueryItem(name: "e", value: token),
        ]
        return comps.url
    }

    /// Produces `.superray` exclusive file data owned solely by `com.superray.app` (`LSHandlerRank = Owner`).
    public static func makePackageData(
        for targetNodes: [ServerNode],
        allNodes: [ServerNode] = [],
        subscriptions: [SubscriptionSource] = [],
        title: String? = nil
    ) throws -> Data {
        let bundled = collectBundledNodes(for: targetNodes, allNodes: allNodes)
        let resolvedTitle = title ?? targetNodes.first?.name ?? SuperRayConstants.appName
        let pkg = SuperRaySharePackage(
            primaryTitle: resolvedTitle,
            nodes: bundled,
            subscriptions: subscriptions
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(pkg)
    }

    /// Writes a temporary `<sanitized-name>.superray` file for AirDrop / WeChat / Telegram / System Share Sheet.
    public static func writeTemporaryPackageFile(
        for targetNodes: [ServerNode],
        allNodes: [ServerNode] = [],
        filenameStem: String? = nil
    ) throws -> URL {
        let stemRaw = (filenameStem ?? targetNodes.first?.name ?? "SuperRay-Node")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let invalidChars = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let safeStem = stemRaw
            .components(separatedBy: invalidChars)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalStem = safeStem.isEmpty ? "SuperRay-Node" : String(safeStem.prefix(48))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SuperRayShare", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("\(finalStem).superray")
        let data = try makePackageData(for: targetNodes, allNodes: allNodes, title: finalStem)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    public static func decodePackageData(_ data: Data) -> SuperRaySharePackage? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let direct = try? decoder.decode(SuperRaySharePackage.self, from: data),
           direct.magic == SuperRaySharePackage.currentMagic {
            return direct
        }
        return nil
    }

    public static func decodeIncomingURL(_ url: URL) -> SuperRayDecodedIncomingShare? {
        guard url.scheme?.lowercased() == SuperRayConstants.urlScheme else { return nil }
        let host = url.host?.lowercased() ?? ""
        guard host == "import" || host == "install-config" || host == "add-subscription" else {
            return nil
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let items = components.queryItems ?? []

        // 1. Compact node token `p`
        if let pToken = items.first(where: { $0.name == "p" })?.value,
           let decompressed = decompressFromBase64URL(pToken),
           let compact = try? JSONDecoder().decode(CompactLinkPayload.self, from: decompressed),
           !compact.l.isEmpty {
            return .compactShareLink(
                link: compact.l,
                name: compact.n.isEmpty ? nil : compact.n,
                groupName: compact.g.isEmpty ? nil : compact.g
            )
        }

        // 2. Full lossless package token `e`
        if let eToken = items.first(where: { $0.name == "e" })?.value,
           let decompressed = decompressFromBase64URL(eToken),
           let pkg = decodePackageData(decompressed) {
            return .package(pkg)
        }

        // 3. Direct share link `link`
        if let rawLink = items.first(where: { $0.name == "link" })?.value,
           !rawLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let name = items.first(where: { $0.name == "name" })?.value
            let group = items.first(where: { $0.name == "group" })?.value
            return .compactShareLink(link: rawLink, name: name, groupName: group)
        }

        // 4. Subscription `url`
        if let subURL = items.first(where: { $0.name == "url" })?.value,
           !subURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let name = items.first(where: { $0.name == "name" })?.value
                ?? (URL(string: subURL)?.host ?? tr("外部导入订阅"))
            return .subscription(name: name, url: subURL)
        }

        return nil
    }

    /// Re-mints clean UUIDs on import while preserving LoadBalancer, Tor frontProxy, and Xray Multi-Hop UUID relationships.
    public static func instantiateImportedNodes(from sourceNodes: [ServerNode]) -> [ServerNode] {
        var idRemap: [UUID: UUID] = [:]
        for n in sourceNodes {
            idRemap[n.id] = UUID()
        }
        let now = Date()
        return sourceNodes.map { original in
            var copy = original
            copy.id = idRemap[original.id] ?? UUID()
            copy.subscriptionID = nil
            copy.latencyMs = nil
            copy.lastTestError = nil
            copy.lastTestedAt = nil
            copy.createdAt = now
            if copy.kind == .loadBalancer, var lb = copy.balancerConfig {
                lb.memberNodeIDs = lb.memberNodeIDs.compactMap { idRemap[$0] }
                copy.balancerConfig = lb
                copy.address = trFormat("%d 个直通节点", lb.memberNodeIDs.count)
            } else if copy.engineKind == .torOnion,
                      var torSpec = MultiEngineEnvelopeParser.decodeTor(from: copy.jsonText),
                      let oldFront = torSpec.frontProxyNodeID,
                      let mappedFront = idRemap[oldFront] {
                torSpec.frontProxyNodeID = mappedFront
                if let reencoded = try? MultiEngineEnvelopeParser.encodePrettyJSON(torSpec) {
                    copy.jsonText = reencoded
                }
            } else if copy.engineKind == .xray {
                for (oldID, newID) in idRemap {
                    let oldToken = "chain-hop-\(oldID.uuidString)"
                    if copy.jsonText.contains(oldToken) {
                        copy.jsonText = copy.jsonText.replacingOccurrences(
                            of: oldToken,
                            with: "chain-hop-\(newID.uuidString)"
                        )
                    }
                }
            }
            return copy
        }
    }

    private static func minifyJSONIfPossible(_ raw: String) -> String {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let compact = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]),
              let str = String(data: compact, encoding: .utf8) else {
            return raw
        }
        return str
    }

    private static func collectBundledNodes(for targets: [ServerNode], allNodes: [ServerNode]) -> [ServerNode] {
        var result: [ServerNode] = []
        var seen = Set<UUID>()

        for node in targets {
            if seen.insert(node.id).inserted {
                var stripped = node
                stripped.jsonText = minifyJSONIfPossible(stripped.jsonText)
                stripped.latencyMs = nil
                stripped.lastTestError = nil
                stripped.lastTestedAt = nil
                result.append(stripped)
            }
            if node.kind == .loadBalancer, let memberIDs = node.balancerConfig?.memberNodeIDs {
                for mid in memberIDs {
                    if let member = allNodes.first(where: { $0.id == mid && $0.canJoinLoadBalancer }),
                       seen.insert(member.id).inserted {
                        var strippedMember = member
                        strippedMember.jsonText = minifyJSONIfPossible(strippedMember.jsonText)
                        strippedMember.latencyMs = nil
                        strippedMember.lastTestError = nil
                        strippedMember.lastTestedAt = nil
                        result.append(strippedMember)
                    }
                }
            } else if node.engineKind == .torOnion,
                      let torSpec = MultiEngineEnvelopeParser.decodeTor(from: node.jsonText),
                      let frontID = torSpec.frontProxyNodeID,
                      let frontNode = allNodes.first(where: { $0.id == frontID }),
                      seen.insert(frontNode.id).inserted {
                var strippedFront = frontNode
                strippedFront.jsonText = minifyJSONIfPossible(strippedFront.jsonText)
                strippedFront.latencyMs = nil
                strippedFront.lastTestError = nil
                strippedFront.lastTestedAt = nil
                result.append(strippedFront)
            } else if node.engineKind == .xray {
                var cursorNode: ServerNode? = node
                for _ in 0..<4 {
                    guard let cur = cursorNode,
                          cur.engineKind == .xray,
                          let obj = cur.extractedPrimaryOutboundDictionary(),
                          let stream = obj["streamSettings"] as? [String: Any],
                          let sockopt = stream["sockopt"] as? [String: Any],
                          let dp = sockopt["dialerProxy"] as? String,
                          dp.hasPrefix("chain-hop-"),
                          let hopID = UUID(uuidString: String(dp.dropFirst("chain-hop-".count))),
                          let hopNode = allNodes.first(where: { $0.id == hopID }) else {
                        break
                    }
                    if seen.insert(hopNode.id).inserted {
                        var strippedHop = hopNode
                        strippedHop.jsonText = minifyJSONIfPossible(strippedHop.jsonText)
                        strippedHop.latencyMs = nil
                        strippedHop.lastTestError = nil
                        strippedHop.lastTestedAt = nil
                        result.append(strippedHop)
                    }
                    cursorNode = hopNode
                }
            }
        }
        return result
    }

    private static func compressToBase64URL(_ data: Data) -> String? {
        let compressed: Data
        if let zlibData = try? (data as NSData).compressed(using: .zlib) as Data,
           zlibData.count < data.count {
            compressed = Data([0x01]) + zlibData
        } else {
            compressed = Data([0x00]) + data
        }
        return compressed.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func decompressFromBase64URL(_ token: String) -> Data? {
        var b64 = token
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder > 0 {
            b64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let framed = Data(base64Encoded: b64), !framed.isEmpty else {
            return nil
        }
        let header = framed[framed.startIndex]
        let body = framed.dropFirst()
        if header == 0x01 {
            return try? (Data(body) as NSData).decompressed(using: .zlib) as Data
        } else if header == 0x00 {
            return Data(body)
        }
        return nil
    }
}

public enum TrafficFormatter {
    public static func formatBytes(_ bytes: Int64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(max(0, bytes))
        var idx = 0
        while value >= 1024 && idx < units.count - 1 {
            value /= 1024
            idx += 1
        }
        if idx == 0 {
            return "\(Int(value)) B"
        }
        return String(format: value >= 100 ? "%.0f %@" : "%.1f %@", value, units[idx])
    }

    public static func formatSpeed(_ bytesPerSec: Int64) -> String {
        "\(formatBytes(bytesPerSec))/s"
    }

    public static func formatDuration(from startDate: Date?, now: Date = Date()) -> String {
        guard let startDate else { return "00:00:00" }
        let total = max(0, Int(now.timeIntervalSince(startDate)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    public static func formatGigabytesInput(_ bytes: Int64, unit: TrafficQuotaUnit) -> String {
        let divisor = Double(unit.bytesMultiplier)
        let raw = Double(max(0, bytes)) / divisor
        if abs(raw.rounded() - raw) < 0.005 {
            return String(format: "%.0f", raw)
        }
        return String(format: "%.2f", raw)
    }
}

// MARK: - Traffic Metering, Multi-Node Quota Pools & Custom Billing Cycles

public enum TrafficQuotaUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case gb = "GB"
    case tb = "TB"

    public var id: String { rawValue }

    public var bytesMultiplier: Int64 {
        switch self {
        case .gb: return 1024 * 1024 * 1024
        case .tb: return 1024 * 1024 * 1024 * 1024
        }
    }
}

public enum TrafficBillingCycleType: String, Codable, CaseIterable, Identifiable, Sendable {
    case monthlyDay
    case rollingDays
    case neverReset

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .monthlyDay: return tr("按自然月结算")
        case .rollingDays: return tr("按固定天数循环")
        case .neverReset: return tr("长期累计（不自动清零）")
        }
    }

    public static func clampedBillingDate(
        year: Int,
        month: Int,
        desiredDay: Int,
        calendar: Calendar = .current
    ) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        let firstOfMonth = calendar.date(from: comps) ?? Date()
        let maxDay = (calendar.range(of: .day, in: .month, for: firstOfMonth)?.count) ?? 28
        comps.day = min(max(1, desiredDay), maxDay)
        return calendar.date(from: comps) ?? firstOfMonth
    }
}

public enum TrafficQuotaScopeKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case allNodes
    case subscription
    case customNodes

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .allNodes: return tr("全局所有节点")
        case .subscription: return tr("按订阅包合算")
        case .customNodes: return tr("按单节点 / 多节点组合合算")
        }
    }

    public var symbolName: String {
        switch self {
        case .allNodes: return "globe"
        case .subscription: return "dot.radiowaves.left.and.right"
        case .customNodes: return "server.rack"
        }
    }
}

public struct TrafficQuotaPlan: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var scopeKind: TrafficQuotaScopeKind
    public var subscriptionID: UUID?
    public var memberNodeIDs: [UUID]
    public var isUnlimited: Bool
    public var quotaLimitBytes: Int64
    public var manualUsedOffsetBytes: Int64
    public var syncUpstreamSubscriptionUsage: Bool
    public var cycleType: TrafficBillingCycleType
    public var billingDayOfMonth: Int
    public var rollingCycleDays: Int
    public var cycleAnchorDate: Date
    public var trackedPeriodStart: Date
    public var recordedUplinkBytes: Int64
    public var recordedDownlinkBytes: Int64
    public var autoPauseOnExhaustion: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        scopeKind: TrafficQuotaScopeKind = .customNodes,
        subscriptionID: UUID? = nil,
        memberNodeIDs: [UUID] = [],
        isUnlimited: Bool = false,
        quotaLimitBytes: Int64 = 200 * 1024 * 1024 * 1024,
        manualUsedOffsetBytes: Int64 = 0,
        syncUpstreamSubscriptionUsage: Bool = true,
        cycleType: TrafficBillingCycleType = .monthlyDay,
        billingDayOfMonth: Int = 1,
        rollingCycleDays: Int = 30,
        cycleAnchorDate: Date = Date(),
        trackedPeriodStart: Date? = nil,
        recordedUplinkBytes: Int64 = 0,
        recordedDownlinkBytes: Int64 = 0,
        autoPauseOnExhaustion: Bool = false
    ) {
        self.id = id
        self.name = name
        self.scopeKind = scopeKind
        self.subscriptionID = subscriptionID
        self.memberNodeIDs = memberNodeIDs
        self.isUnlimited = isUnlimited
        self.quotaLimitBytes = max(0, quotaLimitBytes)
        self.manualUsedOffsetBytes = max(0, manualUsedOffsetBytes)
        self.syncUpstreamSubscriptionUsage = syncUpstreamSubscriptionUsage
        self.cycleType = cycleType
        self.billingDayOfMonth = min(31, max(1, billingDayOfMonth))
        self.rollingCycleDays = min(365, max(1, rollingCycleDays))
        self.cycleAnchorDate = cycleAnchorDate
        self.recordedUplinkBytes = max(0, recordedUplinkBytes)
        self.recordedDownlinkBytes = max(0, recordedDownlinkBytes)
        self.autoPauseOnExhaustion = autoPauseOnExhaustion
        self.trackedPeriodStart = trackedPeriodStart ?? Self.computeWindow(
            now: Date(),
            cycleType: cycleType,
            billingDay: min(31, max(1, billingDayOfMonth)),
            rollingDays: min(365, max(1, rollingCycleDays)),
            anchorDate: cycleAnchorDate
        ).start
    }

    public static func makeDefaultGlobalPlan() -> TrafficQuotaPlan {
        TrafficQuotaPlan(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID(),
            name: "全局月度流量",
            scopeKind: .allNodes,
            isUnlimited: true,
            quotaLimitBytes: 200 * 1024 * 1024 * 1024,
            cycleType: .monthlyDay,
            billingDayOfMonth: 1
        )
    }

    public static func computeWindow(
        now: Date = Date(),
        cycleType: TrafficBillingCycleType,
        billingDay: Int,
        rollingDays: Int,
        anchorDate: Date,
        calendar: Calendar = .current
    ) -> (start: Date, nextReset: Date?) {
        switch cycleType {
        case .monthlyDay:
            let comps = calendar.dateComponents([.year, .month], from: now)
            let year = comps.year ?? 2026
            let month = comps.month ?? 1
            let thisMonthDate = TrafficBillingCycleType.clampedBillingDate(
                year: year,
                month: month,
                desiredDay: billingDay,
                calendar: calendar
            )
            if now >= thisMonthDate {
                let nextMonth = month == 12 ? 1 : month + 1
                let nextYear = month == 12 ? year + 1 : year
                let nextReset = TrafficBillingCycleType.clampedBillingDate(
                    year: nextYear,
                    month: nextMonth,
                    desiredDay: billingDay,
                    calendar: calendar
                )
                return (thisMonthDate, nextReset)
            } else {
                let prevMonth = month == 1 ? 12 : month - 1
                let prevYear = month == 1 ? year - 1 : year
                let prevStart = TrafficBillingCycleType.clampedBillingDate(
                    year: prevYear,
                    month: prevMonth,
                    desiredDay: billingDay,
                    calendar: calendar
                )
                return (prevStart, thisMonthDate)
            }

        case .rollingDays:
            let anchorStart = calendar.startOfDay(for: anchorDate)
            let span = max(1, rollingDays)
            if now < anchorStart {
                return (anchorStart, calendar.date(byAdding: .day, value: span, to: anchorStart))
            }
            let elapsedDays = max(0, calendar.dateComponents([.day], from: anchorStart, to: now).day ?? 0)
            let cycles = elapsedDays / span
            let start = calendar.date(byAdding: .day, value: cycles * span, to: anchorStart) ?? anchorStart
            let next = calendar.date(byAdding: .day, value: (cycles + 1) * span, to: anchorStart)
            return (start, next)

        case .neverReset:
            return (calendar.startOfDay(for: anchorDate), nil)
        }
    }

    public func currentWindow(now: Date = Date()) -> (start: Date, nextReset: Date?) {
        Self.computeWindow(
            now: now,
            cycleType: cycleType,
            billingDay: billingDayOfMonth,
            rollingDays: rollingCycleDays,
            anchorDate: cycleAnchorDate
        )
    }

    @discardableResult
    public mutating func rollOverIfNeeded(now: Date = Date()) -> Bool {
        guard cycleType != .neverReset else { return false }
        let window = currentWindow(now: now)
        if window.start.timeIntervalSince(trackedPeriodStart) > 60 {
            recordedUplinkBytes = 0
            recordedDownlinkBytes = 0
            manualUsedOffsetBytes = 0
            trackedPeriodStart = window.start
            return true
        }
        return false
    }

    public var cycleRuleShortDescription: String {
        switch cycleType {
        case .monthlyDay:
            return trFormat("每月 %d 日重置", billingDayOfMonth)
        case .rollingDays:
            return trFormat("每 %d 天循环重置", rollingCycleDays)
        case .neverReset:
            return tr("长期累计")
        }
    }
}

public struct NodeTrafficUsageEntry: Codable, Equatable, Sendable {
    public var uplinkBytes: Int64
    public var downlinkBytes: Int64
    public var lastActiveAt: Date?

    public init(uplinkBytes: Int64 = 0, downlinkBytes: Int64 = 0, lastActiveAt: Date? = nil) {
        self.uplinkBytes = max(0, uplinkBytes)
        self.downlinkBytes = max(0, downlinkBytes)
        self.lastActiveAt = lastActiveAt
    }

    public var totalBytes: Int64 {
        uplinkBytes + downlinkBytes
    }
}

public struct TrafficMeteringConfiguration: Codable, Equatable, Sendable {
    public var countProxyTrafficOnly: Bool
    public var globalPlan: TrafficQuotaPlan
    public var customPlans: [TrafficQuotaPlan]
    public var perNodeCycleUsage: [String: NodeTrafficUsageEntry]

    public init(
        countProxyTrafficOnly: Bool = true,
        globalPlan: TrafficQuotaPlan = .makeDefaultGlobalPlan(),
        customPlans: [TrafficQuotaPlan] = [],
        perNodeCycleUsage: [String: NodeTrafficUsageEntry] = [:]
    ) {
        self.countProxyTrafficOnly = countProxyTrafficOnly
        self.globalPlan = globalPlan
        self.customPlans = customPlans
        self.perNodeCycleUsage = perNodeCycleUsage
    }
}

public struct ResolvedTrafficPlanSnapshot: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let scopeLabel: String
    public let scopeKind: TrafficQuotaScopeKind
    public let isUnlimited: Bool
    public let usedBytes: Int64
    public let uplinkBytes: Int64
    public let downlinkBytes: Int64
    public let limitBytes: Int64
    public let cycleDescription: String
    public let nextResetDate: Date?
    public let daysUntilReset: Int?
    public let coveredNodeCount: Int
    public let isAutoSynthesizedSubscription: Bool

    public var remainingBytes: Int64 {
        guard !isUnlimited, limitBytes > 0 else { return 0 }
        return max(0, limitBytes - usedBytes)
    }

    public var usageFraction: Double {
        guard !isUnlimited, limitBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(limitBytes)))
    }

    public var percentageInt: Int {
        Int((usageFraction * 100.0).rounded())
    }
}
