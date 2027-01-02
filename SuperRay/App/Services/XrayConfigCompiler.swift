import Foundation

public enum XrayCompilerError: LocalizedError {
    case invalidNodeJSON(String)
    case missingOutbound
    case insufficientBalancerMembers
    case serializationFailed

    public var errorDescription: String? {
        switch self {
        case let .invalidNodeJSON(reason):
            return "\(tr("节点 JSON 解析失败"))：\(reason)"
        case .missingOutbound:
            return tr("当前未选择有效的代理节点。")
        case .insufficientBalancerMembers:
            return tr("负载均衡组至少需要包含 2 个有效的直通单节点（不允许嵌套其他负载均衡组）。")
        case .serializationFailed:
            return tr("Xray 运行配置序列化失败。")
        }
    }
}

public struct CompiledRuntimePlan: Sendable {
    public let xrayJSON: String
    public let concurrentDispatcherPort: Int?
    public let concurrentMemberPorts: [Int]
    public let concurrentFanout: Int
    public let extraCoreSidecars: [ExtraCoreSidecarPlan]
    public let torSidecar: TorSidecarPlan?
    public let openVPNProfileJSON: String?
    public let macPerAppPlan: MacPerAppDispatcherPlan?

    public init(
        xrayJSON: String,
        concurrentDispatcherPort: Int? = nil,
        concurrentMemberPorts: [Int] = [],
        concurrentFanout: Int = 3,
        extraCoreSidecars: [ExtraCoreSidecarPlan] = [],
        torSidecar: TorSidecarPlan? = nil,
        openVPNProfileJSON: String? = nil,
        macPerAppPlan: MacPerAppDispatcherPlan? = nil
    ) {
        self.xrayJSON = xrayJSON
        self.concurrentDispatcherPort = concurrentDispatcherPort
        self.concurrentMemberPorts = concurrentMemberPorts
        self.concurrentFanout = concurrentFanout
        self.extraCoreSidecars = extraCoreSidecars
        self.torSidecar = torSidecar
        self.openVPNProfileJSON = openVPNProfileJSON
        self.macPerAppPlan = macPerAppPlan
    }
}

public enum XrayConfigCompiler {
    public static let tunnelInboundTag = "tunIn"
    public static let httpProxyInboundTag = "httpProxyIn"
    public static let lanInboundTag = "app-lan-proxy"
    public static let perAppProxySocksInboundTag = "app-perapp-proxy-socks"
    public static let perAppProxyHttpInboundTag = "app-perapp-proxy-http"
    public static let perAppDirectSocksInboundTag = "app-perapp-direct-socks"
    public static let perAppDirectHttpInboundTag = "app-perapp-direct-http"
    public static let managedBalancerTag = "app-lb-balancer"

    public static func compileRuntimeConfig(
        node: ServerNode,
        allNodes: [ServerNode] = [],
        routing: RoutingSettings,
        tunnel: SuperRayTunnelOptions,
        preferences: AppPreferences,
        metricsPort: Int,
        useSimulatorSocksInbound: Bool = false,
        simulatorSocksPort: Int = 10809,
        httpProxyPort: Int = 10810,
        concurrentPortsPool: [Int] = []
    ) throws -> String {
        try compileRuntimePlan(
            node: node,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            metricsPort: metricsPort,
            useSimulatorSocksInbound: useSimulatorSocksInbound,
            simulatorSocksPort: simulatorSocksPort,
            httpProxyPort: httpProxyPort,
            concurrentPortsPool: concurrentPortsPool
        ).xrayJSON
    }

    public static func compileRuntimePlan(
        node: ServerNode,
        allNodes: [ServerNode] = [],
        routing: RoutingSettings,
        tunnel: SuperRayTunnelOptions,
        preferences: AppPreferences,
        metricsPort: Int,
        useSimulatorSocksInbound: Bool = false,
        simulatorSocksPort: Int = 10809,
        httpProxyPort: Int = 10810,
        concurrentPortsPool: [Int] = []
    ) throws -> CompiledRuntimePlan {
        let datDir = SuperRayConstants.geodataDirectoryURL().path(percentEncoded: false)
        let runDir = SuperRayConstants.runtimeDirectoryURL()
        #if os(macOS)
        let shouldWriteAccessLog = preferences.enableRuntimeLogs || preferences.macPro.enableLiveAccessLogStream
        #else
        let shouldWriteAccessLog = preferences.enableRuntimeLogs
        #endif
        let accessLogPath = shouldWriteAccessLog
            ? runDir.appendingPathComponent("access.log").path(percentEncoded: false)
            : "none"
        let errorLogPath = preferences.enableRuntimeLogs
            ? runDir.appendingPathComponent("error.log").path(percentEncoded: false)
            : "none"

        let useProxyInboundsOnly = useSimulatorSocksInbound || tunnel.workMode == .systemProxy

        // Native OpenVPN L3 Profile Path (`SuperExtraCore.xcframework`)
        if node.kind == .outbound, node.engineKind == .openVPN {
            guard let ovpnSpec = MultiEngineEnvelopeParser.decodeOpenVPN(from: node.jsonText) else {
                throw XrayCompilerError.invalidNodeJSON("OpenVPN 节点参数解析失败")
            }
            let validated = try SuperOpenVPNRuntimeController.compileAndValidateProfile(
                spec: ovpnSpec,
                profileName: node.name
            )
            return CompiledRuntimePlan(
                xrayJSON: "{}",
                openVPNProfileJSON: validated.profileJSON
            )
        }

        if node.kind == .rawFullConfig {
            let text = try compileAdaptedRawConfig(
                rawJSONText: node.jsonText,
                datDir: datDir,
                accessLogPath: accessLogPath,
                errorLogPath: errorLogPath,
                logLevel: preferences.logLevel,
                enableLogs: preferences.enableRuntimeLogs,
                metricsPort: metricsPort,
                tunnelDNS: tunnel.tunDnsIPv4,
                useProxyInboundsOnly: useProxyInboundsOnly,
                socksPort: simulatorSocksPort,
                httpProxyPort: httpProxyPort
            )
            return CompiledRuntimePlan(
                xrayJSON: text,
                concurrentDispatcherPort: nil,
                concurrentMemberPorts: [],
                concurrentFanout: 3
            )
        }

        var outbounds: [[String: Any]] = []
        var extraInbounds: [[String: Any]] = []
        var extraTopPriorityRules: [[String: Any]] = []
        var serverAddressesToBypassLoop: [String] = []

        var nativeBalancerDict: [String: Any]?
        var observatoryDict: [String: Any]?
        var burstObservatoryDict: [String: Any]?
        var useNativeBalancerTag = false

        var activeConcurrentDispatcherPort: Int?
        var activeConcurrentMemberPorts: [Int] = []
        var activeConcurrentFanout = 3
        var activeExtraCoreSidecars: [ExtraCoreSidecarPlan] = []
        var activeTorSidecar: TorSidecarPlan?
        var compiledChainHopTags = Set<String>()
        var chainHelperOutbounds: [[String: Any]] = []
        var sidecarPortCursor = 24600

        func allocateSidecarPort(fromPool poolSlice: inout [Int]) -> Int {
            if !poolSlice.isEmpty {
                return poolSlice.removeFirst()
            }
            let p = sidecarPortCursor
            sidecarPortCursor += 1
            return p
        }

        func compileSingleMemberOutbound(
            _ targetNode: ServerNode,
            outboundTag: String,
            poolSlice: inout [Int],
            attachDialerFragment: Bool,
            chainDepth: Int = 0
        ) throws -> [String: Any]? {
            if targetNode.engineKind == .extraCore {
                guard let extraSpec = MultiEngineEnvelopeParser.decodeExtraCore(from: targetNode.jsonText) else {
                    return nil
                }
                let bridgePort = allocateSidecarPort(fromPool: &poolSlice)
                let bridgeCfg = try extraSpec.buildBridgeConfigJSON(listenPort: bridgePort)
                activeExtraCoreSidecars.append(
                    ExtraCoreSidecarPlan(listenPort: bridgePort, engineConfigJSON: bridgeCfg)
                )
                let cleanSrv = extraSpec.server.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanSrv.isEmpty {
                    serverAddressesToBypassLoop.append(cleanSrv)
                }
                return [
                    "tag": outboundTag,
                    "protocol": "socks",
                    "settings": [
                        "address": SuperRayConstants.proxyHost,
                        "port": bridgePort,
                    ],
                ]
            }

            guard let rawOb = targetNode.extractedPrimaryOutboundDictionary() else {
                return nil
            }
            var ob = LibXrayBridge.normalizeOutboundForXray26(rawOb)
            ob["tag"] = outboundTag

            // Resolve Multi-Hop Chain (`streamSettings.sockopt.dialerProxy == "chain-hop-<UUID>"`)
            if var stream = ob["streamSettings"] as? [String: Any],
               var sockopt = stream["sockopt"] as? [String: Any],
               let dialerTag = sockopt["dialerProxy"] as? String,
               dialerTag.hasPrefix("chain-hop-") {
                let uuidPart = String(dialerTag.dropFirst("chain-hop-".count))
                if chainDepth < 3,
                   let hopUUID = UUID(uuidString: uuidPart),
                   hopUUID != targetNode.id,
                   let hopNode = allNodes.first(where: { $0.id == hopUUID && $0.canJoinLoadBalancer }) {
                    if !compiledChainHopTags.contains(dialerTag) {
                        compiledChainHopTags.insert(dialerTag)
                        if let hopOutbound = try compileSingleMemberOutbound(
                            hopNode,
                            outboundTag: dialerTag,
                            poolSlice: &poolSlice,
                            attachDialerFragment: attachDialerFragment,
                            chainDepth: chainDepth + 1
                        ) {
                            chainHelperOutbounds.append(hopOutbound)
                        } else {
                            sockopt.removeValue(forKey: "dialerProxy")
                            stream["sockopt"] = sockopt
                            ob["streamSettings"] = stream
                        }
                    }
                } else {
                    sockopt.removeValue(forKey: "dialerProxy")
                    stream["sockopt"] = sockopt
                    ob["streamSettings"] = stream
                }
            }

            if attachDialerFragment {
                applyDialerFragment(to: &ob)
            }
            #if os(macOS)
            applyMacProOutboundTuning(to: &ob, macPro: preferences.macPro)
            #endif
            if !targetNode.address.isEmpty && targetNode.kind == .outbound {
                serverAddressesToBypassLoop.append(targetNode.address)
            } else if let extracted = try? ServerNode.fromOutboundDictionary(ob), !extracted.address.isEmpty {
                serverAddressesToBypassLoop.append(extracted.address)
            }
            return ob
        }

        let isTorNode = (node.kind == .outbound && node.engineKind == .torOnion)
        let useFakeDNS = !isTorNode
            && routing.enableFakeDNS
            && routing.enableSniffing
            && routing.mode != .globalProxy
            && routing.mode != .directAll

        let attachFragment = routing.enableFragment && routing.mode != .directAll && !isTorNode
        var remainingPortPool = concurrentPortsPool

        if node.kind == .loadBalancer {
            guard let lb = node.balancerConfig else {
                throw XrayCompilerError.insufficientBalancerMembers
            }
            // Strictly enforce non-nesting: ONLY non-balancer direct nodes are permitted!
            let resolvedMembers: [ServerNode] = lb.memberNodeIDs.compactMap { id in
                allNodes.first { $0.id == id && $0.canJoinLoadBalancer }
            }
            guard resolvedMembers.count >= 2 else {
                throw XrayCompilerError.insufficientBalancerMembers
            }

            if lb.strategy == .concurrentRace {
                // Multi-Node Simultaneous Request Racer & Parallel Bandwidth Aggregator
                let neededPorts = resolvedMembers.count + 1
                var allocatedPorts: [Int] = []
                for _ in 0..<neededPorts {
                    allocatedPorts.append(allocateSidecarPort(fromPool: &remainingPortPool))
                }

                let dispPort = allocatedPorts[0]
                let memberPorts = Array(allocatedPorts.dropFirst())

                activeConcurrentDispatcherPort = dispPort
                activeConcurrentMemberPorts = memberPorts
                activeConcurrentFanout = lb.concurrentFanout

                // Primary `"proxy"` outbound points to ConcurrentBalancerDispatcher on 127.0.0.1:dispPort
                outbounds.append([
                    "tag": "proxy",
                    "protocol": "socks",
                    "settings": [
                        "address": SuperRayConstants.proxyHost,
                        "port": dispPort,
                    ],
                ])

                for (idx, member) in resolvedMembers.enumerated() {
                    let memberOutTag = "lb-member-\(idx)"
                    let memberInTag = "lb-race-in-\(idx)"
                    guard let memberOutbound = try compileSingleMemberOutbound(
                        member,
                        outboundTag: memberOutTag,
                        poolSlice: &remainingPortPool,
                        attachDialerFragment: attachFragment
                    ) else {
                        continue
                    }
                    outbounds.append(memberOutbound)

                    extraInbounds.append([
                        "tag": memberInTag,
                        "listen": SuperRayConstants.proxyHost,
                        "port": memberPorts[idx],
                        "protocol": "socks",
                        "settings": [
                            "auth": "noauth",
                            "udp": true,
                        ],
                    ])
                    extraTopPriorityRules.append([
                        "type": "field",
                        "inboundTag": [memberInTag],
                        "outboundTag": memberOutTag,
                    ])
                }
            } else {
                // Native Xray-core Balancers: roundRobin / leastPing / leastLoad
                useNativeBalancerTag = true
                var memberTags: [String] = []

                for (idx, member) in resolvedMembers.enumerated() {
                    let tag = "lb-node-\(idx)"
                    guard let memberOutbound = try compileSingleMemberOutbound(
                        member,
                        outboundTag: tag,
                        poolSlice: &remainingPortPool,
                        attachDialerFragment: attachFragment
                    ) else {
                        continue
                    }
                    outbounds.append(memberOutbound)
                    memberTags.append(tag)
                }

                guard memberTags.count >= 2 else {
                    throw XrayCompilerError.insufficientBalancerMembers
                }

                let cleanProbeURL = lb.probeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? LatencyProbeService.defaultGoogleURLTestAddress
                    : lb.probeURL.trimmingCharacters(in: .whitespacesAndNewlines)
                let intervalStr = "\(max(10, lb.probeIntervalSeconds))s"

                let strategyType: String
                switch lb.strategy {
                case .roundRobin:
                    // Xray-core v26+ requires an observatory for `roundRobin` so dead members are skipped automatically
                    strategyType = "roundRobin"
                    observatoryDict = [
                        "subjectSelector": memberTags,
                        "probeURL": cleanProbeURL,
                        "probeInterval": intervalStr,
                        "enableConcurrency": true,
                    ]
                case .leastPing:
                    strategyType = "leastPing"
                    observatoryDict = [
                        "subjectSelector": memberTags,
                        "probeURL": cleanProbeURL,
                        "probeInterval": intervalStr,
                        "enableConcurrency": true,
                    ]
                case .leastLoad:
                    strategyType = "leastLoad"
                    burstObservatoryDict = [
                        "subjectSelector": memberTags,
                        "pingConfig": [
                            "destination": cleanProbeURL,
                            "interval": intervalStr,
                            "sampling": 3,
                            "timeout": "5s",
                        ],
                    ]
                case .concurrentRace:
                    strategyType = "roundRobin"
                }

                nativeBalancerDict = [
                    "tag": managedBalancerTag,
                    "selector": memberTags,
                    "strategy": [
                        "type": strategyType,
                    ],
                    "fallbackTag": memberTags[0],
                ]
            }
        } else if isTorNode {
            let torSpec = MultiEngineEnvelopeParser.decodeTor(from: node.jsonText) ?? TorOnionNodeSpec()
            let torSocksPort = allocateSidecarPort(fromPool: &remainingPortPool)
            let torControlPort = allocateSidecarPort(fromPool: &remainingPortPool)
            let torDnsPort = allocateSidecarPort(fromPool: &remainingPortPool)
            var resolvedFrontPort: Int?

            // Optional Front-Proxy Bridge (`前置代理穿透接入洋葱网络`)
            if let frontID = torSpec.frontProxyNodeID,
               let frontNode = allNodes.first(where: { $0.id == frontID && $0.canJoinLoadBalancer }),
               let frontOutbound = try compileSingleMemberOutbound(
                   frontNode,
                   outboundTag: "tor-front-proxy",
                   poolSlice: &remainingPortPool,
                   attachDialerFragment: false
               ) {
                let frontListenPort = allocateSidecarPort(fromPool: &remainingPortPool)
                resolvedFrontPort = frontListenPort
                outbounds.append(frontOutbound)
                extraInbounds.append([
                    "tag": "tor-front-in",
                    "listen": SuperRayConstants.proxyHost,
                    "port": frontListenPort,
                    "protocol": "socks",
                    "settings": [
                        "auth": "noauth",
                        "udp": true,
                    ],
                ])
                extraTopPriorityRules.append([
                    "type": "field",
                    "inboundTag": ["tor-front-in"],
                    "outboundTag": "tor-front-proxy",
                ])
            }

            activeTorSidecar = TorSidecarPlan(
                spec: torSpec,
                socksPort: torSocksPort,
                controlPort: torControlPort,
                dnsPort: torDnsPort,
                frontSocksPort: resolvedFrontPort
            )

            outbounds.append([
                "tag": "proxy",
                "protocol": "socks",
                "settings": [
                    "address": SuperRayConstants.proxyHost,
                    "port": torSocksPort,
                ],
            ])

            // Guarantee all `*.onion` v3 Hidden Service domains and virtual mapped `.onion` IPs ALWAYS route directly into Tor SOCKS5h!
            extraTopPriorityRules.append([
                "type": "field",
                "domain": ["regexp:\\.onion$"],
                "outboundTag": "proxy",
            ])
            if torSpec.enableOnionDNSMapping && torDnsPort > 0 {
                extraTopPriorityRules.append([
                    "type": "field",
                    "ip": ["198.19.0.0/16", "10.192.0.0/10"],
                    "outboundTag": "proxy",
                ])
                extraTopPriorityRules.append([
                    "type": "field",
                    "inboundTag": ["app-dns-tor-onion"],
                    "outboundTag": "direct",
                ])
            }
        } else {
            guard let compiledSingle = try compileSingleMemberOutbound(
                node,
                outboundTag: "proxy",
                poolSlice: &remainingPortPool,
                attachDialerFragment: attachFragment
            ) else {
                throw XrayCompilerError.invalidNodeJSON(tr("不是合法的节点配置对象"))
            }
            outbounds.append(compiledSingle)
        }

        if !chainHelperOutbounds.isEmpty {
            outbounds.append(contentsOf: chainHelperOutbounds)
        }

        if attachFragment {
            outbounds.append(makeFragmentHelperOutbound(routing: routing))
        }

        outbounds.append([
            "tag": "direct",
            "protocol": "freedom",
            "settings": [
                "firewall": [
                    ["action": "allow"],
                ],
            ],
        ])
        outbounds.append([
            "tag": "block",
            "protocol": "freedom",
            "settings": [
                "firewall": [
                    [
                        "action": "block",
                        "logLevel": "none",
                    ],
                ],
            ],
        ])
        outbounds.append([
            "tag": "dnsOut",
            "protocol": "dns",
            "settings": [
                "nonIPQuery": "skip",
            ],
        ])

        var sniffingDestOverride = ["http", "tls", "quic"]
        if useFakeDNS {
            sniffingDestOverride.append("fakedns")
        }
        var sniffingDict: [String: Any] = [
            "enabled": routing.enableSniffing,
            "destOverride": sniffingDestOverride,
            "routeOnly": routing.sniffingRouteOnly,
        ]
        #if os(macOS)
        if preferences.macPro.sniffMetadataOnly {
            sniffingDict["metadataOnly"] = true
        }
        let excludedSniff = preferences.macPro.parsedSniffExcludedDomains
        if !excludedSniff.isEmpty {
            sniffingDict["domainsExcluded"] = excludedSniff
        }
        let localProxyListenHost = preferences.macPro.bindLoopbackOnly ? SuperRayConstants.proxyHost : "0.0.0.0"
        let enableSocksUDP = preferences.macPro.enableSocksUDP
        let httpSettings: [String: Any] = preferences.macPro.httpAllowTransparent
            ? ["allowTransparent": true]
            : [:]
        #else
        sniffingDict["domainsExcluded"] = [
            "courier.push.apple.com",
            "push.apple.com",
        ]
        let localProxyListenHost = SuperRayConstants.proxyHost
        let enableSocksUDP = true
        let httpSettings: [String: Any] = [:]
        #endif

        var inbounds: [[String: Any]] = []
        var managedInbounds: [String] = [tunnelInboundTag]
        var activeMacPerAppPlan: MacPerAppDispatcherPlan?

        if useProxyInboundsOnly {
            #if os(macOS)
            if routing.macPerAppVPN.isEffectivelyActive {
                let backendNormalSocks = allocateSidecarPort(fromPool: &remainingPortPool)
                let backendNormalHttp = allocateSidecarPort(fromPool: &remainingPortPool)
                let forceProxySocks = allocateSidecarPort(fromPool: &remainingPortPool)
                let forceProxyHttp = allocateSidecarPort(fromPool: &remainingPortPool)
                let forceDirectSocks = allocateSidecarPort(fromPool: &remainingPortPool)
                let forceDirectHttp = allocateSidecarPort(fromPool: &remainingPortPool)

                activeMacPerAppPlan = MacPerAppDispatcherPlan(
                    publicListenHost: localProxyListenHost,
                    publicSocksPort: simulatorSocksPort,
                    publicHttpPort: httpProxyPort,
                    normalBackendSocksPort: backendNormalSocks,
                    normalBackendHttpPort: backendNormalHttp,
                    forceProxySocksPort: forceProxySocks,
                    forceProxyHttpPort: forceProxyHttp,
                    forceDirectSocksPort: forceDirectSocks,
                    forceDirectHttpPort: forceDirectHttp,
                    policy: routing.macPerAppVPN.policy,
                    activeApps: routing.macPerAppVPN.activeApps
                )

                // Normal routing backend inbounds
                inbounds.append([
                    "tag": tunnelInboundTag,
                    "listen": SuperRayConstants.proxyHost,
                    "port": backendNormalSocks,
                    "protocol": "socks",
                    "settings": ["auth": "noauth", "udp": enableSocksUDP],
                    "sniffing": sniffingDict,
                ])
                inbounds.append([
                    "tag": httpProxyInboundTag,
                    "listen": SuperRayConstants.proxyHost,
                    "port": backendNormalHttp,
                    "protocol": "http",
                    "settings": httpSettings,
                    "sniffing": sniffingDict,
                ])
                managedInbounds.append(httpProxyInboundTag)

                // Force Global VPN backend inbounds (for selected Mac apps)
                inbounds.append([
                    "tag": perAppProxySocksInboundTag,
                    "listen": SuperRayConstants.proxyHost,
                    "port": forceProxySocks,
                    "protocol": "socks",
                    "settings": ["auth": "noauth", "udp": enableSocksUDP],
                    "sniffing": sniffingDict,
                ])
                inbounds.append([
                    "tag": perAppProxyHttpInboundTag,
                    "listen": SuperRayConstants.proxyHost,
                    "port": forceProxyHttp,
                    "protocol": "http",
                    "settings": httpSettings,
                    "sniffing": sniffingDict,
                ])

                // Force Direct backend inbounds (for unselected / bypassed Mac apps)
                inbounds.append([
                    "tag": perAppDirectSocksInboundTag,
                    "listen": SuperRayConstants.proxyHost,
                    "port": forceDirectSocks,
                    "protocol": "socks",
                    "settings": ["auth": "noauth", "udp": enableSocksUDP],
                    "sniffing": sniffingDict,
                ])
                inbounds.append([
                    "tag": perAppDirectHttpInboundTag,
                    "listen": SuperRayConstants.proxyHost,
                    "port": forceDirectHttp,
                    "protocol": "http",
                    "settings": httpSettings,
                    "sniffing": sniffingDict,
                ])
            } else {
                inbounds.append([
                    "tag": tunnelInboundTag,
                    "listen": localProxyListenHost,
                    "port": simulatorSocksPort,
                    "protocol": "socks",
                    "settings": [
                        "auth": "noauth",
                        "udp": enableSocksUDP,
                    ],
                    "sniffing": sniffingDict,
                ])
                inbounds.append([
                    "tag": httpProxyInboundTag,
                    "listen": localProxyListenHost,
                    "port": httpProxyPort,
                    "protocol": "http",
                    "settings": httpSettings,
                    "sniffing": sniffingDict,
                ])
                managedInbounds.append(httpProxyInboundTag)
            }
            #else
            inbounds.append([
                "tag": tunnelInboundTag,
                "listen": localProxyListenHost,
                "port": simulatorSocksPort,
                "protocol": "socks",
                "settings": [
                    "auth": "noauth",
                    "udp": enableSocksUDP,
                ],
                "sniffing": sniffingDict,
            ])
            inbounds.append([
                "tag": httpProxyInboundTag,
                "listen": localProxyListenHost,
                "port": httpProxyPort,
                "protocol": "http",
                "settings": httpSettings,
                "sniffing": sniffingDict,
            ])
            managedInbounds.append(httpProxyInboundTag)
            #endif
        } else {
            inbounds.append([
                "tag": tunnelInboundTag,
                "listen": SuperRayConstants.proxyHost,
                "protocol": "tun",
                "settings": [
                    "name": "SuperRayTun",
                    "MTU": SuperRayConstants.tunMTU.intValue,
                ],
                "sniffing": sniffingDict,
            ])
        }

        if routing.enableLanShare {
            inbounds.append([
                "tag": lanInboundTag,
                "listen": "0.0.0.0",
                "port": max(1025, min(65535, routing.lanSharePort)),
                "protocol": "socks",
                "settings": [
                    "auth": "noauth",
                    "udp": true,
                ],
                "sniffing": sniffingDict,
            ])
            managedInbounds.append(lanInboundTag)
        }

        inbounds.append(contentsOf: extraInbounds)

        // DNS Servers
        var dnsServers: [Any] = []
        if useFakeDNS {
            dnsServers.append("fakedns")
        }

        let cleanProxyDNS = routing.proxyDNS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "tcp://1.1.1.1"
            : routing.proxyDNS.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDirectDNS = routing.directDNS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "tcp://8.8.8.8"
            : routing.directDNS.trimmingCharacters(in: .whitespacesAndNewlines)

        // Compute proxy server endpoint IPs & hostnames first so both DNS and Routing prevent self-looping
        var uniqueIps: [String] = []
        var uniqueDomains: [String] = []
        for addr in Set(serverAddressesToBypassLoop) where !addr.isEmpty {
            if isIPAddress(addr) {
                uniqueIps.append(addr)
            } else {
                uniqueDomains.append("full:\(addr)")
            }
        }

        if isTorNode, let torPlan = activeTorSidecar, torPlan.spec.enableOnionDNSMapping && torPlan.dnsPort > 0 {
            dnsServers.append([
                "address": SuperRayConstants.proxyHost,
                "port": torPlan.dnsPort,
                "domains": ["domain:onion", "regexp:\\.onion$"],
                "skipFallback": true,
                "tag": "app-dns-tor-onion",
            ])
        }

        if routing.mode == .directAll {
            dnsServers.append([
                "address": cleanDirectDNS,
                "tag": "app-dns-direct",
            ])
        } else {
            // Collect domain rules that MUST resolve directly via `app-dns-direct` (bootstrap proxy server domains + regional split-DNS)
            var directScopedDomains: [String] = ["geosite:private"]
            directScopedDomains.append(contentsOf: uniqueDomains.sorted())
            if routing.mode == .smart && routing.regionPolicy == .directSelected {
                let lowerRegions = Set(routing.normalizedRegions.map { $0.lowercased() })
                if lowerRegions.contains("cn") {
                    directScopedDomains.append("geosite:cn")
                }
            }
            if routing.mode == .customRules || (routing.mode == .smart && routing.includeCustomRulesInSmartMode) {
                let sep = CharacterSet(charactersIn: ",，;\n\t ")
                for custom in routing.customRules where custom.isEnabled && custom.action == .direct {
                    let toks = custom.value
                        .components(separatedBy: sep)
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    switch custom.matchField {
                    case .domainSuffix:
                        directScopedDomains.append(contentsOf: toks.map { $0.hasPrefix("domain:") ? $0 : "domain:\($0)" })
                    case .domainFull:
                        directScopedDomains.append(contentsOf: toks.map { $0.hasPrefix("full:") ? $0 : "full:\($0)" })
                    case .domainKeyword:
                        directScopedDomains.append(contentsOf: toks.map { $0.hasPrefix("keyword:") ? $0 : "keyword:\($0)" })
                    case .geosite:
                        directScopedDomains.append(contentsOf: toks.map { $0.lowercased().hasPrefix("geosite:") ? $0.lowercased() : "geosite:\($0.lowercased())" })
                    case .ipCIDR, .geoip:
                        break
                    }
                }
            }
            var dedupDirectDomains: [String] = []
            var seenDirectDomains = Set<String>()
            for d in directScopedDomains where seenDirectDomains.insert(d).inserted {
                dedupDirectDomains.append(d)
            }
            if !dedupDirectDomains.isEmpty {
                dnsServers.append([
                    "address": cleanDirectDNS,
                    "domains": dedupDirectDomains,
                    "skipFallback": true,
                    "tag": "app-dns-direct",
                ])
            }
            dnsServers.append([
                "address": cleanProxyDNS,
                "tag": "app-dns-proxy",
            ])
            dnsServers.append([
                "address": cleanDirectDNS,
                "tag": "app-dns-direct",
            ])
        }

        // Helper to attach either `"outboundTag": "proxy"` or `"balancerTag": "app-lb-balancer"`
        func makeTargetRule(_ base: [String: Any], target: String) -> [String: Any] {
            var rule = base
            if target == "proxy" && useNativeBalancerTag {
                rule["balancerTag"] = managedBalancerTag
            } else {
                rule["outboundTag"] = target
            }
            return rule
        }

        var rules: [[String: Any]] = []
        rules.append(contentsOf: extraTopPriorityRules)

        rules.append([
            "type": "field",
            "inboundTag": managedInbounds,
            "port": 53,
            "outboundTag": "dnsOut",
        ])
        rules.append([
            "type": "field",
            "inboundTag": ["app-dns-direct"],
            "outboundTag": "direct",
        ])
        rules.append(
            makeTargetRule(
                [
                    "type": "field",
                    "inboundTag": ["app-dns-proxy"],
                ],
                target: routing.mode == .directAll ? "direct" : "proxy"
            )
        )

        if !uniqueIps.isEmpty {
            rules.append([
                "type": "field",
                "ip": uniqueIps.sorted(),
                "outboundTag": "direct",
            ])
        }
        if !uniqueDomains.isEmpty {
            rules.append([
                "type": "field",
                "domain": uniqueDomains.sorted(),
                "outboundTag": "direct",
            ])
        }

        // macOS Per-App Global VPN dedicated top-priority inbound routing rules:
        // Selected apps -> 100% Global VPN (`proxy` / `managedBalancerTag`); Unselected/Bypassed apps -> 100% Direct (`direct`).
        if activeMacPerAppPlan != nil {
            rules.append(
                makeTargetRule(
                    [
                        "type": "field",
                        "inboundTag": [perAppProxySocksInboundTag, perAppProxyHttpInboundTag],
                    ],
                    target: "proxy"
                )
            )
            rules.append([
                "type": "field",
                "inboundTag": [perAppDirectSocksInboundTag, perAppDirectHttpInboundTag],
                "outboundTag": "direct",
            ])
        }

        switch routing.mode {
        case .smart:
            if routing.blockAds {
                rules.append([
                    "type": "field",
                    "domain": ["geosite:category-ads-all"],
                    "outboundTag": "block",
                ])
            }

            if routing.bypassLAN {
                rules.append([
                    "type": "field",
                    "ip": ["geoip:private"],
                    "outboundTag": "direct",
                ])
            }

            if routing.includeCustomRulesInSmartMode {
                appendCompiledCustomRules(
                    from: routing.customRules,
                    useNativeBalancerTag: useNativeBalancerTag,
                    into: &rules
                )
            }

            if routing.includeExternalRuleSetsInSmartMode {
                appendCompiledExternalRuleSets(
                    from: routing.externalRuleSets,
                    useNativeBalancerTag: useNativeBalancerTag,
                    into: &rules
                )
            }

            let selectedGeoIPTokens = routing.normalizedRegions.map { "geoip:\($0.lowercased())" }
            if !selectedGeoIPTokens.isEmpty {
                let matchedTarget = routing.regionPolicy == .directSelected ? "direct" : "proxy"
                rules.append(
                    makeTargetRule(
                        [
                            "type": "field",
                            "ip": selectedGeoIPTokens,
                        ],
                        target: matchedTarget
                    )
                )
            }

            let fallbackTarget = routing.regionPolicy == .directSelected ? "proxy" : "direct"
            rules.append(
                makeTargetRule(
                    [
                        "type": "field",
                        "inboundTag": managedInbounds,
                    ],
                    target: fallbackTarget
                )
            )

        case .globalProxy:
            if routing.bypassLAN {
                rules.append([
                    "type": "field",
                    "ip": ["geoip:private"],
                    "outboundTag": "direct",
                ])
            }
            rules.append(
                makeTargetRule(
                    [
                        "type": "field",
                        "inboundTag": managedInbounds,
                    ],
                    target: "proxy"
                )
            )

        case .customRules:
            if routing.bypassLAN {
                rules.append([
                    "type": "field",
                    "ip": ["geoip:private"],
                    "outboundTag": "direct",
                ])
            }
            appendCompiledCustomRules(
                from: routing.customRules,
                useNativeBalancerTag: useNativeBalancerTag,
                into: &rules
            )
            appendCompiledExternalRuleSets(
                from: routing.externalRuleSets,
                useNativeBalancerTag: useNativeBalancerTag,
                into: &rules
            )
            rules.append(
                makeTargetRule(
                    [
                        "type": "field",
                        "inboundTag": managedInbounds,
                    ],
                    target: "proxy"
                )
            )

        case .directAll:
            rules.append([
                "type": "field",
                "inboundTag": managedInbounds,
                "outboundTag": "direct",
            ])
        }

        let effectiveDomainStrategy: String
        if isTorNode {
            // Preserve raw hostnames (especially `*.onion`) over SOCKS5h into Tor!
            effectiveDomainStrategy = "AsIs"
        } else {
            switch routing.mode {
            case .globalProxy, .directAll:
                effectiveDomainStrategy = "AsIs"
            case .smart, .customRules:
                effectiveDomainStrategy = routing.domainStrategy.isEmpty ? "IPOnDemand" : routing.domainStrategy
            }
        }

        var routingRoot: [String: Any] = [
            "domainStrategy": effectiveDomainStrategy,
            "rules": rules,
        ]
        if let nativeBalancerDict {
            routingRoot["balancers"] = [nativeBalancerDict]
        }

        #if os(macOS)
        let resolvedQueryStrategy: String = {
            switch preferences.macPro.dnsQueryStrategy {
            case .autoByTunnel:
                return tunnel.enableIPv6 ? "UseIP" : "UseIPv4"
            case .useIP:
                return "UseIP"
            case .useIPv4:
                return "UseIPv4"
            case .useIPv6:
                return "UseIPv6"
            }
        }()
        var dnsRoot: [String: Any] = [
            "servers": dnsServers,
            "queryStrategy": resolvedQueryStrategy,
            "disableCache": preferences.macPro.disableDNSCache,
            "disableFallback": preferences.macPro.disableDNSFallback,
        ]
        let cleanECS = preferences.macPro.dnsClientSubnet.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanECS.isEmpty {
            dnsRoot["clientIp"] = cleanECS
        }
        let policyRoot: [String: Any] = [
            "levels": [
                "0": [
                    "handshake": preferences.macPro.handshakeTimeoutSec,
                    "connIdle": preferences.macPro.connIdleTimeoutSec,
                    "uplinkOnly": preferences.macPro.uplinkOnlySec,
                    "downlinkOnly": preferences.macPro.downlinkOnlySec,
                    "bufferSize": preferences.macPro.bufferSizeKB,
                    "statsUserUplink": false,
                    "statsUserDownlink": false,
                ]
            ],
            "system": [
                "statsInboundUplink": true,
                "statsInboundDownlink": true,
                "statsOutboundUplink": true,
                "statsOutboundDownlink": true,
            ],
        ]
        let effectiveLogLevel: String = {
            if preferences.enableRuntimeLogs {
                return preferences.logLevel
            }
            if preferences.macPro.enableLiveAccessLogStream {
                return "warning"
            }
            return "none"
        }()
        #else
        let dnsRoot: [String: Any] = [
            "servers": dnsServers,
            "queryStrategy": tunnel.enableIPv6 ? "UseIP" : "UseIPv4",
        ]
        let policyRoot: [String: Any] = [
            "system": [
                "statsInboundUplink": true,
                "statsInboundDownlink": true,
                "statsOutboundUplink": true,
                "statsOutboundDownlink": true,
            ],
        ]
        let effectiveLogLevel = preferences.enableRuntimeLogs ? preferences.logLevel : "none"
        #endif

        var root: [String: Any] = [
            "env": [
                "xray.location.asset": datDir,
                "xray.location.cert": datDir,
            ],
            "log": [
                "access": accessLogPath,
                "error": errorLogPath,
                "loglevel": effectiveLogLevel,
            ],
            "stats": [:],
            "metrics": [
                "tag": "metricsOut",
                "listen": "\(SuperRayConstants.proxyHost):\(metricsPort)",
            ],
            "policy": policyRoot,
            "dns": dnsRoot,
            "inbounds": inbounds,
            "outbounds": outbounds,
            "routing": routingRoot,
        ]

        if let observatoryDict {
            root["observatory"] = observatoryDict
        }
        if let burstObservatoryDict {
            root["burstObservatory"] = burstObservatoryDict
        }
        if useFakeDNS {
            root["fakedns"] = [
                ["ipPool": "198.19.0.0/16", "poolSize": 32768],
                ["ipPool": "2001:2::/48", "poolSize": 32768],
            ]
        }

        let jsonData = try JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .withoutEscapingSlashes]
        )
        guard let text = String(data: jsonData, encoding: .utf8) else {
            throw XrayCompilerError.serializationFailed
        }

        return CompiledRuntimePlan(
            xrayJSON: text,
            concurrentDispatcherPort: activeConcurrentDispatcherPort,
            concurrentMemberPorts: activeConcurrentMemberPorts,
            concurrentFanout: activeConcurrentFanout,
            extraCoreSidecars: activeExtraCoreSidecars,
            torSidecar: activeTorSidecar,
            openVPNProfileJSON: nil,
            macPerAppPlan: activeMacPerAppPlan
        )
    }

    // MARK: - Helpers

    private static func applyDialerFragment(to outbound: inout [String: Any]) {
        let proto = ((outbound["protocol"] as? String) ?? "").lowercased()
        // UDP/QUIC-native tunnels (WireGuard / Hysteria2 / MASQUE / mKCP / HTTP3) and loopback bridges do not use TCP TLS fragmentation
        guard proto != "wireguard" && proto != "hysteria" && proto != "hysteria2" && proto != "masque" else { return }
        if let settings = outbound["settings"] as? [String: Any],
           let addr = (settings["address"] as? String)?.lowercased(),
           addr == "127.0.0.1" || addr == "::1" || addr == "localhost" {
            return
        }
        var stream = (outbound["streamSettings"] as? [String: Any]) ?? [:]
        let netType = ((stream["network"] as? String) ?? "tcp").lowercased()
        guard netType != "kcp" && netType != "mkcp" && netType != "hysteria" && netType != "masque" && netType != "xdrive" else {
            return
        }
        if let tls = stream["tlsSettings"] as? [String: Any],
           let alpn = tls["alpn"] as? [String],
           alpn.count == 1, alpn[0].lowercased() == "h3" {
            return
        }
        var sockopt = (stream["sockopt"] as? [String: Any]) ?? [:]
        if let existingProxy = sockopt["dialerProxy"] as? String, !existingProxy.isEmpty {
            return
        }
        sockopt["dialerProxy"] = "fragment"
        stream["sockopt"] = sockopt
        outbound["streamSettings"] = stream
    }

    private static func makeFragmentHelperOutbound(routing: RoutingSettings) -> [String: Any] {
        return [
            "tag": "fragment",
            "protocol": "freedom",
            "settings": [
                "firewall": [
                    ["action": "allow"],
                ],
            ],
            "streamSettings": [
                "finalmask": [
                    "tcp": [
                        [
                            "type": "fragment",
                            "settings": [
                                "packets": "tlshello",
                                "length": routing.fragmentLength.isEmpty ? "100-200" : routing.fragmentLength,
                                "delay": routing.fragmentInterval.isEmpty ? "10-20" : routing.fragmentInterval,
                            ],
                        ],
                    ],
                ],
            ],
        ]
    }

    private static func appendCompiledCustomRules(
        from customRules: [CustomRouteRule],
        useNativeBalancerTag: Bool,
        into rules: inout [[String: Any]]
    ) {
        let separators = CharacterSet(charactersIn: ",，;\n\t ")
        for rule in customRules where rule.isEnabled {
            let tokens = rule.value
                .components(separatedBy: separators)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !tokens.isEmpty else { continue }

            var item: [String: Any] = [
                "type": "field",
            ]
            if rule.action == .proxy && useNativeBalancerTag {
                item["balancerTag"] = managedBalancerTag
            } else {
                item["outboundTag"] = rule.action.rawValue
            }

            switch rule.matchField {
            case .ipCIDR:
                item["ip"] = tokens
            case .geoip:
                item["ip"] = tokens.map { token in
                    let lower = token.lowercased()
                    return lower.hasPrefix("geoip:") ? lower : "geoip:\(lower)"
                }
            case .domainSuffix:
                item["domain"] = tokens.map { "domain:\($0)" }
            case .domainKeyword:
                item["domain"] = tokens.map { "keyword:\($0)" }
            case .domainFull:
                item["domain"] = tokens.map { "full:\($0)" }
            case .geosite:
                item["domain"] = tokens.map { token in
                    let lower = token.lowercased()
                    return lower.hasPrefix("geosite:") ? lower : "geosite:\(lower)"
                }
            }
            rules.append(item)
        }
    }

    private static func appendCompiledExternalRuleSets(
        from externalRuleSets: [ExternalRoutingRuleSet],
        useNativeBalancerTag: Bool,
        into rules: inout [[String: Any]]
    ) {
        func attachTarget(_ item: inout [String: Any], action: RouteAction) {
            if action == .proxy && useNativeBalancerTag {
                item["balancerTag"] = managedBalancerTag
            } else {
                item["outboundTag"] = action.rawValue
            }
        }

        for ruleSet in externalRuleSets where ruleSet.isEnabled {
            let effective = ThirdPartyRoutingImportService.resolveEffectiveBuckets(for: ruleSet)

            for portRule in effective.portRules {
                var item: [String: Any] = [
                    "type": "field",
                    "port": portRule.ports,
                ]
                if !portRule.domains.isEmpty {
                    item["domain"] = portRule.domains
                }
                if !portRule.ips.isEmpty {
                    item["ip"] = portRule.ips
                }
                attachTarget(&item, action: portRule.action)
                rules.append(item)
            }

            if !effective.blockDomains.isEmpty {
                var item: [String: Any] = ["type": "field", "domain": effective.blockDomains]
                attachTarget(&item, action: .block)
                rules.append(item)
            }
            if !effective.blockIPs.isEmpty {
                var item: [String: Any] = ["type": "field", "ip": effective.blockIPs]
                attachTarget(&item, action: .block)
                rules.append(item)
            }

            if !effective.directDomains.isEmpty {
                var item: [String: Any] = ["type": "field", "domain": effective.directDomains]
                attachTarget(&item, action: .direct)
                rules.append(item)
            }
            if !effective.directIPs.isEmpty {
                var item: [String: Any] = ["type": "field", "ip": effective.directIPs]
                attachTarget(&item, action: .direct)
                rules.append(item)
            }

            if !effective.proxyDomains.isEmpty {
                var item: [String: Any] = ["type": "field", "domain": effective.proxyDomains]
                attachTarget(&item, action: .proxy)
                rules.append(item)
            }
            if !effective.proxyIPs.isEmpty {
                var item: [String: Any] = ["type": "field", "ip": effective.proxyIPs]
                attachTarget(&item, action: .proxy)
                rules.append(item)
            }
        }
    }

    private static func compileAdaptedRawConfig(
        rawJSONText: String,
        datDir: String,
        accessLogPath: String,
        errorLogPath: String,
        logLevel: String,
        enableLogs: Bool,
        metricsPort: Int,
        tunnelDNS: String,
        useProxyInboundsOnly: Bool,
        socksPort: Int,
        httpProxyPort: Int
    ) throws -> String {
        guard let rawData = rawJSONText.data(using: .utf8),
              var root = try JSONSerialization.jsonObject(with: rawData) as? [String: Any] else {
            throw XrayCompilerError.invalidNodeJSON("完整配置不是有效的 JSON 对象")
        }

        var env = (root["env"] as? [String: Any]) ?? [:]
        env["xray.location.asset"] = datDir
        env["xray.location.cert"] = datDir
        root["env"] = env

        if root["log"] == nil {
            root["log"] = [
                "access": accessLogPath,
                "error": errorLogPath,
                "loglevel": enableLogs ? logLevel : "none",
            ]
        }

        root["stats"] = (root["stats"] as? [String: Any]) ?? [:]
        root["metrics"] = [
            "tag": "metricsOut",
            "listen": "\(SuperRayConstants.proxyHost):\(metricsPort)",
        ]
        var policy = (root["policy"] as? [String: Any]) ?? [:]
        var systemPolicy = (policy["system"] as? [String: Any]) ?? [:]
        systemPolicy["statsInboundUplink"] = true
        systemPolicy["statsInboundDownlink"] = true
        policy["system"] = systemPolicy
        root["policy"] = policy

        var inbounds = (root["inbounds"] as? [[String: Any]]) ?? []
        if useProxyInboundsOnly {
            let reservedPorts: Set<Int> = [socksPort, httpProxyPort, metricsPort]
            inbounds.removeAll { item in
                let tag = (item["tag"] as? String) ?? ""
                if tag == tunnelInboundTag || tag == httpProxyInboundTag {
                    return true
                }
                if let p = (item["port"] as? NSNumber)?.intValue, reservedPorts.contains(p) {
                    return true
                }
                return false
            }
        }
        let primaryInbound: [String: Any] = useProxyInboundsOnly
            ? [
                "tag": tunnelInboundTag,
                "listen": SuperRayConstants.proxyHost,
                "port": socksPort,
                "protocol": "socks",
                "settings": ["auth": "noauth", "udp": true],
                "sniffing": ["enabled": true, "destOverride": ["http", "tls", "quic"]],
            ]
            : [
                "tag": tunnelInboundTag,
                "listen": SuperRayConstants.proxyHost,
                "protocol": "tun",
                "settings": ["name": "SuperRayTun", "MTU": SuperRayConstants.tunMTU.intValue],
                "sniffing": ["enabled": true, "destOverride": ["http", "tls", "quic"]],
            ]

        if let existingIdx = inbounds.firstIndex(where: { ($0["tag"] as? String) == tunnelInboundTag }) {
            inbounds[existingIdx] = primaryInbound
        } else {
            inbounds.insert(primaryInbound, at: 0)
        }

        if useProxyInboundsOnly && !inbounds.contains(where: { ($0["tag"] as? String) == httpProxyInboundTag }) {
            inbounds.append([
                "tag": httpProxyInboundTag,
                "listen": SuperRayConstants.proxyHost,
                "port": httpProxyPort,
                "protocol": "http",
                "settings": [:],
                "sniffing": ["enabled": true, "destOverride": ["http", "tls", "quic"]],
            ])
        }
        root["inbounds"] = inbounds

        var outbounds = ((root["outbounds"] as? [[String: Any]]) ?? []).map {
            LibXrayBridge.normalizeOutboundForXray26($0)
        }
        var routing = (root["routing"] as? [String: Any]) ?? [:]
        var rules = (routing["rules"] as? [[String: Any]]) ?? []

        if root["dns"] == nil {
            let fallbackDNS = tunnelDNS.trimmingCharacters(in: .whitespaces).isEmpty ? "1.1.1.1" : tunnelDNS
            root["dns"] = [
                "servers": [["address": "tcp://\(fallbackDNS)", "tag": "app-vpn-default-dns"]],
            ]
            if !outbounds.contains(where: { ($0["tag"] as? String) == "app-vpn-dns-direct" }) {
                outbounds.append([
                    "tag": "app-vpn-dns-direct",
                    "protocol": "freedom",
                    "settings": ["firewall": [["action": "allow"]]],
                ])
            }
            rules.insert([
                "type": "field",
                "inboundTag": ["app-vpn-default-dns"],
                "outboundTag": "app-vpn-dns-direct",
            ], at: 0)
        }

        let hasPort53Rule = rules.contains { rule in
            "\(rule["port"] ?? "")" == "53"
        }
        if !hasPort53Rule {
            let dnsTag: String
            if let existing = outbounds.first(where: { ($0["protocol"] as? String) == "dns" }),
               let tag = existing["tag"] as? String, !tag.isEmpty {
                dnsTag = tag
            } else {
                dnsTag = "app-vpn-dns"
                outbounds.append(["tag": dnsTag, "protocol": "dns", "settings": ["nonIPQuery": "skip"]])
            }
            rules.insert([
                "type": "field",
                "inboundTag": [tunnelInboundTag],
                "port": "53",
                "outboundTag": dnsTag,
            ], at: 0)
        }

        // Prevent raw config proxy server endpoints from looping into tun-in
        let directOutTag: String = {
            if let existingDirect = outbounds.first(where: {
                let p = (($0["protocol"] as? String) ?? "").lowercased()
                return p == "freedom" || p == "direct"
            }), let tag = existingDirect["tag"] as? String, !tag.isEmpty {
                return tag
            }
            outbounds.append([
                "tag": "app-raw-direct",
                "protocol": "freedom",
                "settings": ["firewall": [["action": "allow"]]],
            ])
            return "app-raw-direct"
        }()

        var rawServerIPs = Set<String>()
        var rawServerDomains = Set<String>()
        for ob in outbounds {
            let p = ((ob["protocol"] as? String) ?? "").lowercased()
            if p == "freedom" || p == "direct" || p == "blackhole" || p == "block" || p == "dns" || p == "loopback" {
                continue
            }
            if let extracted = try? ServerNode.fromOutboundDictionary(ob) {
                let host = extracted.address.trimmingCharacters(in: .whitespacesAndNewlines)
                if !host.isEmpty && host != "127.0.0.1" && host != "::1" && host != "localhost" {
                    if isIPAddress(host) {
                        rawServerIPs.insert(host)
                    } else {
                        rawServerDomains.insert("full:\(host)")
                    }
                }
            }
        }
        if !rawServerDomains.isEmpty {
            rules.insert([
                "type": "field",
                "domain": rawServerDomains.sorted(),
                "outboundTag": directOutTag,
            ], at: 0)
        }
        if !rawServerIPs.isEmpty {
            rules.insert([
                "type": "field",
                "ip": rawServerIPs.sorted(),
                "outboundTag": directOutTag,
            ], at: 0)
        }

        root["outbounds"] = outbounds
        routing["rules"] = rules
        root["routing"] = routing

        let data = try JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .withoutEscapingSlashes]
        )
        guard let text = String(data: data, encoding: .utf8) else {
            throw XrayCompilerError.serializationFailed
        }
        return text
    }

    #if os(macOS)
    private static func applyMacProOutboundTuning(
        to outbound: inout [String: Any],
        macPro: MacDesktopProConfig
    ) {
        let proto = ((outbound["protocol"] as? String) ?? "").lowercased()
        guard proto != "wireguard" && proto != "hysteria" && proto != "hysteria2" && proto != "masque" else {
            return
        }

        var stream = (outbound["streamSettings"] as? [String: Any]) ?? [:]
        var sockopt = (stream["sockopt"] as? [String: Any]) ?? [:]

        switch macPro.tcpFastOpenPolicy {
        case .followNode:
            break
        case .forceEnable:
            sockopt["tcpFastOpen"] = true
        case .forceDisable:
            sockopt["tcpFastOpen"] = false
        }
        sockopt["tcpNoDelay"] = macPro.tcpNoDelay
        if macPro.tcpKeepAliveIntervalSec > 0 {
            sockopt["tcpKeepAliveInterval"] = macPro.tcpKeepAliveIntervalSec
        }
        stream["sockopt"] = sockopt
        outbound["streamSettings"] = stream

        if macPro.overrideGlobalMux && (proto == "vless" || proto == "vmess") {
            // Xray-core v26.12.31 configures VLESS/VMess multiplex via `settings.multiplex` (and forbids TCP mux on Vision flows)
            var settings = (outbound["settings"] as? [String: Any]) ?? [:]
            let flow = ((settings["flow"] as? String) ?? "").lowercased()
            let hasVisionFlow = flow.hasPrefix("xtls-rprx-vision")
            outbound.removeValue(forKey: "mux")
            if !hasVisionFlow {
                settings["multiplex"] = [
                    "maxInnerConns": max(1, min(128, macPro.globalMuxConcurrency)),
                    "xudpMaxInnerConns": max(1, min(128, macPro.globalXudpConcurrency)),
                    "xudpProxyUDP443": "reject",
                ]
                outbound["settings"] = settings
            }
        }
    }
    #endif

    private static func isIPAddress(_ host: String) -> Bool {
        var v4 = in_addr()
        var v6 = in6_addr()
        return inet_pton(AF_INET, host, &v4) == 1 || inet_pton(AF_INET6, host, &v6) == 1
    }
}
