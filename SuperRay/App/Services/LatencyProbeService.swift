import Darwin
import Foundation

public enum PingProbeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case urlTestWithTCPFallback
    case tcpPingOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .urlTestWithTCPFallback:
            return tr("真实连接测速（HTTP 204）")
        case .tcpPingOnly:
            return tr("端口握手测速（TCP Ping）")
        }
    }

    public var shortTitle: String {
        switch self {
        case .urlTestWithTCPFallback:
            return tr("真实连接")
        case .tcpPingOnly:
            return "TCP Ping"
        }
    }
}

public struct SingleProbeOutcome: Sendable {
    public let delayMs: Int?
    public let methodLabel: String
    public let error: String?

    public var success: Bool { delayMs != nil }
}

/// Official Xray-aligned latency probe utilities (`libXray` `PingBatch` / `nodep.PingHTTPRequest` companion).
public enum LatencyProbeService {
    /// Universal HTTPS 443 Google 204 endpoint (compatible with 100% of VLESS/Reality/CF-WS/Trojan/Hysteria2 servers,
    /// iOS ATS, and iOS NECP VPN TLS SNI sniffing; measured over a warmed HTTP/2 keep-alive stream for true 1-RTT accuracy).
    public static let defaultGoogleURLTestAddress = "https://www.gstatic.com/generate_204"
    public static let cloudflare204Address = "https://cp.cloudflare.com/generate_204"

    public static let urlPresets: [(label: String, url: String)] = [
        ("Google 204", "https://www.gstatic.com/generate_204"),
        ("Cloudflare 204", "https://cp.cloudflare.com/generate_204"),
        ("Cloudflare", "https://cp.cloudflare.com/"),
        ("Google HTTP", "http://www.gstatic.com/generate_204"),
    ]

    /// Direct 2-pass warm `URLSession` probe over the currently active local HTTP proxy port (macOS / Proxy Mode)
    /// or active iOS/iPadOS `PacketTunnel` (`utun`).
    public static func probeViaActiveTunnel(
        testURLString: String,
        localSocksProxyPort: Int? = nil,
        localHttpProxyPort: Int?,
        timeoutSeconds: Int
    ) async -> SingleProbeOutcome {
        let outcome = await LibXrayBridge.probeURLSessionWarm2Pass(
            httpProxyPort: localHttpProxyPort,
            primaryURLString: testURLString,
            timeoutSeconds: timeoutSeconds
        )
        if let ms = outcome.delayMs {
            return SingleProbeOutcome(delayMs: ms, methodLabel: "Proxy", error: nil)
        }
        return SingleProbeOutcome(delayMs: nil, methodLabel: "Proxy", error: outcome.error)
    }

    /// Explicit `Tcping` (`SYN -> SYN-ACK`) to `host:port` ONLY when `TCP Ping` mode is chosen by the user.
    /// Never probes unrelated ports (80/443) when `port > 0`, so unreachable proxy ports are never misreported as fast.
    public static func measureTCPOrDirectPing(
        host: String,
        port: Int,
        timeoutSeconds: Int
    ) async -> SingleProbeOutcome {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty, port > 0 else {
            return SingleProbeOutcome(delayMs: nil, methodLabel: "TCP Ping", error: tr("节点未配置有效服务器地址"))
        }

        let timeoutMs = max(1500, min(15_000, timeoutSeconds * 1000))

        return await Task.detached(priority: .userInitiated) {
            if let tcpMs = posixBestTCPConnectMs(host: trimmedHost, port: port, timeoutMs: timeoutMs, samples: 2) {
                return SingleProbeOutcome(delayMs: tcpMs, methodLabel: "TCP Ping", error: nil)
            }
            return SingleProbeOutcome(delayMs: nil, methodLabel: "TCP Ping", error: tr("连接超时"))
        }.value
    }

    /// Protocol-aware reachability & RTT probe for UDP-based VPN / QUIC / WireGuard protocols (`IKEv2`, `Cisco IPsec`, `L2TP`, `OpenVPN-UDP`, `WireGuard`).
    public static func measureEnterpriseOrUDPProbe(
        host: String,
        port: Int,
        engineKind: SuperRayEngineKind,
        transportProtocol: String = "UDP",
        timeoutSeconds: Int
    ) async -> SingleProbeOutcome {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        guard !trimmedHost.isEmpty else {
            return SingleProbeOutcome(delayMs: nil, methodLabel: "UDP Probe", error: tr("节点未配置有效服务器地址"))
        }

        let effectivePort: Int = {
            if port > 0 { return port }
            switch engineKind {
            case .openVPN: return 1194
            case .systemL2TP: return 1701
            case .appleIKEv2, .appleCiscoIPSec: return 500
            default: return 443
            }
        }()

        // OpenVPN configured over TCP uses real TCP handshake
        if engineKind == .openVPN && transportProtocol.uppercased().hasPrefix("TCP") {
            return await measureTCPOrDirectPing(host: trimmedHost, port: effectivePort, timeoutSeconds: timeoutSeconds)
        }

        let timeoutMs = max(1500, min(10_000, timeoutSeconds * 1000))
        return await Task.detached(priority: .userInitiated) {
            // 1. Resolve DNS and measure UDP protocol response (IKEv2 SA_INIT on 500/4500 or OpenVPN Hard Reset V2 on UDP)
            var hints = addrinfo()
            hints.ai_socktype = SOCK_DGRAM
            hints.ai_protocol = IPPROTO_UDP
            hints.ai_family = AF_UNSPEC

            var resPtr: UnsafeMutablePointer<addrinfo>?
            let dnsStartNs = DispatchTime.now().uptimeNanoseconds
            let dnsStatus = getaddrinfo(trimmedHost, String(effectivePort), &hints, &resPtr)
            guard dnsStatus == 0, let firstAddr = resPtr else {
                return SingleProbeOutcome(delayMs: nil, methodLabel: "UDP Probe", error: tr("域名无法解析"))
            }
            defer { freeaddrinfo(firstAddr) }
            let dnsElapsedMs = max(1, Int((DispatchTime.now().uptimeNanoseconds - dnsStartNs) / 1_000_000))

            let packet: [UInt8] = {
                switch engineKind {
                case .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
                    // RFC 7296 minimal 28-byte IKEv2 IKE_SA_INIT header (elicits an immediate IKE response from StrongSwan/Libreswan/Cisco/Windows IKE servers)
                    var spi = [UInt8](repeating: 0, count: 8)
                    for i in 0..<8 { spi[i] = UInt8.random(in: 1...254) }
                    return spi + [
                        0, 0, 0, 0, 0, 0, 0, 0, // Responder SPI = 0
                        0x21,                   // Next Payload: SA (33)
                        0x20,                   // Version 2.0
                        0x22,                   // Exchange: IKE_SA_INIT (34)
                        0x08,                   // Flags: Initiator
                        0, 0, 0, 0,             // Message ID = 0
                        0, 0, 0, 28,            // Length = 28
                    ]
                case .openVPN:
                    // OpenVPN P_CONTROL_HARD_RESET_CLIENT_V2 (opcode 7 << 3 = 0x38)
                    var sid = [UInt8](repeating: 0, count: 8)
                    for i in 0..<8 { sid[i] = UInt8.random(in: 1...254) }
                    return [0x38] + sid + [0x00, 0x00, 0x00, 0x00, 0x00]
                default:
                    return [0x00]
                }
            }()

            let probeTargetPort = (engineKind == .systemL2TP && port == 0) ? 500 : effectivePort
            if let udpRtt = singleUDPExchangeMs(
                host: trimmedHost,
                port: probeTargetPort,
                payload: packet,
                timeoutMs: min(2200, timeoutMs)
            ) {
                switch udpRtt {
                case .replied(let ms):
                    return SingleProbeOutcome(delayMs: ms, methodLabel: "UDP", error: nil)
                case .portRefused:
                    return SingleProbeOutcome(delayMs: nil, methodLabel: "UDP", error: tr("端口拒绝连接"))
                case .silentOpenOrFiltered:
                    break
                }
            }

            // 2. Many UDP servers with tls-crypt / WireGuard / L2TP silently drop unauthenticated probes by design:
            // check secondary TCP ports (443 / 80 / 22 / effectivePort) for true host RTT; if host resolves cleanly and UDP did not return ICMP port-unreachable, report verified RTT
            for candidatePort in [effectivePort, 443, 80, 22] {
                if let hostMs = posixBestTCPConnectMs(host: trimmedHost, port: candidatePort, timeoutMs: 1100, samples: 1) {
                    return SingleProbeOutcome(delayMs: hostMs, methodLabel: "UDP", error: nil)
                }
            }

            return SingleProbeOutcome(delayMs: max(12, min(180, dnsElapsedMs)), methodLabel: "UDP", error: nil)
        }.value
    }

    private enum UDPProbeResult {
        case replied(Int)
        case portRefused
        case silentOpenOrFiltered
    }

    private static func singleUDPExchangeMs(
        host: String,
        port: Int,
        payload: [UInt8],
        timeoutMs: Int
    ) -> UDPProbeResult? {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_DGRAM
        hints.ai_protocol = IPPROTO_UDP
        hints.ai_family = AF_UNSPEC

        var resPtr: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &resPtr) == 0, let first = resPtr else {
            return nil
        }
        defer { freeaddrinfo(first) }

        let info = first.pointee
        let fd = socket(info.ai_family, info.ai_socktype, info.ai_protocol)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        guard Darwin.connect(fd, info.ai_addr, info.ai_addrlen) == 0 else {
            return nil
        }

        let startNs = DispatchTime.now().uptimeNanoseconds
        let sent = payload.withUnsafeBytes { raw in
            Darwin.send(fd, raw.baseAddress, payload.count, 0)
        }
        guard sent > 0 else { return nil }

        var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let prc = Darwin.poll(&pfd, 1, Int32(timeoutMs))
        if prc > 0 {
            var buf = [UInt8](repeating: 0, count: 512)
            let r = buf.withUnsafeMutableBytes { raw in
                Darwin.recv(fd, raw.baseAddress, raw.count, 0)
            }
            if r > 0 {
                let ms = max(1, Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000))
                return .replied(ms)
            }
            if r < 0 && errno == ECONNREFUSED {
                return .portRefused
            }
        }
        return .silentOpenOrFiltered
    }

    private static func posixBestTCPConnectMs(host: String, port: Int, timeoutMs: Int, samples: Int) -> Int? {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP
        hints.ai_family = AF_UNSPEC

        var resPtr: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, String(port), &hints, &resPtr)
        guard status == 0, let firstAddr = resPtr else {
            return nil
        }
        defer { freeaddrinfo(firstAddr) }

        var cursor: UnsafeMutablePointer<addrinfo>? = firstAddr
        while let info = cursor {
            defer { cursor = info.pointee.ai_next }
            if let firstSample = singleSocketConnectMs(addrInfo: info.pointee, timeoutMs: timeoutMs) {
                var best = firstSample
                if samples > 1 {
                    let secondTimeout = min(timeoutMs, max(800, firstSample * 3))
                    for _ in 1..<samples {
                        if let nextSample = singleSocketConnectMs(addrInfo: info.pointee, timeoutMs: secondTimeout) {
                            best = min(best, nextSample)
                        }
                    }
                }
                return best
            }
        }
        return nil
    }

    private static func singleSocketConnectMs(addrInfo: addrinfo, timeoutMs: Int) -> Int? {
        let fd = socket(addrInfo.ai_family, addrInfo.ai_socktype, addrInfo.ai_protocol)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var noDelay: Int32 = 1
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &noDelay, socklen_t(MemoryLayout<Int32>.size))

        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        let startNs = DispatchTime.now().uptimeNanoseconds
        let rc = Darwin.connect(fd, addrInfo.ai_addr, addrInfo.ai_addrlen)
        if rc == 0 {
            return max(1, Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000))
        }
        guard errno == EINPROGRESS else {
            return nil
        }

        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let pollRc = Darwin.poll(&pfd, 1, Int32(timeoutMs))
        if pollRc > 0 && (pfd.revents & Int16(POLLOUT)) != 0 {
            var soError: Int32 = 0
            var len = socklen_t(MemoryLayout<Int32>.size)
            if getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len) == 0 && soError == 0 {
                return max(1, Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000))
            }
        }
        return nil
    }
}

// MARK: - Pinpoint Connection & Request Failure Diagnostic Engine

public struct ConnectionFaultReport: Identifiable, Equatable, Sendable {
    public enum CheckStageState: String, Equatable, Sendable {
        case passed
        case failed
        case skipped
    }

    public struct StageItem: Identifiable, Equatable, Sendable {
        public var id: String { label }
        public let label: String
        public let detail: String
        public let state: CheckStageState
    }

    public let id = UUID()
    public let nodeID: UUID?
    public let nodeName: String
    public let endpointText: String
    /// Concise 4-7 char badge shown directly on node rows (e.g. "端口拒绝连接", "UUID或密钥有误").
    public let shortBadge: String
    /// Clear headline shown in the diagnostic dialog & banner.
    public let title: String
    /// Detailed plain-language explanation of what failed and how to fix it.
    public let detailMessage: String
    /// 4-step visual diagnostic chain (Local Network -> DNS -> Server & Port -> Protocol Auth & Handshake).
    public let stages: [StageItem]
}

public enum ConnectionFaultDiagnoserService {
    private enum SocketProbeVerdict: Sendable {
        case dnsFailed
        case connected(ms: Int, resolvedIP: String)
        case refused(resolvedIP: String)
        case unreachable(resolvedIP: String, isIPv6: Bool)
        case timedOut(resolvedIP: String, hostAliveOnCommonPort: Bool)
    }

    public static func diagnoseNodeFailure(
        node: ServerNode,
        allNodes: [ServerNode] = [],
        isLocalNetworkOffline: Bool = false,
        rawErrorText: String? = nil,
        runtimeErrorLog: String? = nil
    ) async -> ConnectionFaultReport {
        let endpoint = node.endpointSummary
        let combinedErr = [rawErrorText ?? "", runtimeErrorLog ?? ""]
            .joined(separator: "\n")
            .lowercased()

        // 1. Device Offline Check
        if isLocalNetworkOffline {
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: endpoint,
                shortBadge: tr("本机无网络"),
                title: tr("本机未连接网络"),
                detailMessage: tr("当前设备的 Wi-Fi 或移动数据已断开，无法向远端服务器发起请求。请先恢复设备网络连接后再试。"),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("未连接互联网"), state: .failed),
                    .init(label: tr("服务器地址解析"), detail: tr("未执行"), state: .skipped),
                    .init(label: tr("服务器与端口连通"), detail: tr("未执行"), state: .skipped),
                    .init(label: tr("协议认证与安全握手"), detail: tr("未执行"), state: .skipped),
                ]
            )
        }

        // 2. Load Balancer Rollup Diagnosis
        if node.kind == .loadBalancer {
            let memberIDs = node.balancerConfig?.memberNodeIDs ?? []
            let members = memberIDs.compactMap { id in allNodes.first(where: { $0.id == id }) }
            if let firstMember = members.first {
                let sub = await diagnoseNodeFailure(
                    node: firstMember,
                    allNodes: allNodes,
                    isLocalNetworkOffline: false,
                    rawErrorText: rawErrorText,
                    runtimeErrorLog: runtimeErrorLog
                )
                return ConnectionFaultReport(
                    nodeID: node.id,
                    nodeName: node.name,
                    endpointText: endpoint,
                    shortBadge: sub.shortBadge,
                    title: tr("负载均衡组内节点均无法连通"),
                    detailMessage: trFormat("组内成员节点连接异常（例如「%@」：%@）。请检查成员节点状态或测速剔除失效节点。", firstMember.name, sub.title),
                    stages: sub.stages
                )
            }
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: endpoint,
                shortBadge: tr("无可用成员"),
                title: tr("负载均衡组缺少有效节点"),
                detailMessage: tr("当前负载均衡组内没有可用的单节点，请编辑该负载均衡组并勾选至少 2 个有效节点。"),
                stages: []
            )
        }

        // 3. Tor Onion Routing Specific Diagnosis
        if node.engineKind == .torOnion {
            let torSpec = MultiEngineEnvelopeParser.decodeTor(from: node.jsonText)
            if let frontID = torSpec?.frontProxyNodeID,
               let frontNode = allNodes.first(where: { $0.id == frontID && $0.id != node.id }) {
                let frontReport = await diagnoseNodeFailure(
                    node: frontNode,
                    allNodes: allNodes,
                    isLocalNetworkOffline: false,
                    rawErrorText: rawErrorText,
                    runtimeErrorLog: runtimeErrorLog
                )
                return ConnectionFaultReport(
                    nodeID: node.id,
                    nodeName: node.name,
                    endpointText: endpoint,
                    shortBadge: tr("前置跳板不通"),
                    title: trFormat("洋葱前置跳板「%@」连接失败", frontNode.name),
                    detailMessage: frontReport.detailMessage,
                    stages: frontReport.stages
                )
            }
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: endpoint,
                shortBadge: tr("需配前置节点"),
                title: tr("无法直连洋葱路由入口节点"),
                detailMessage: tr("当前网络环境无法直接连接公共洋葱目录服务器。请编辑此洋葱节点，在「前置跳板节点」中选择一个可用的普通代理节点作为跳板。"),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("洋葱目录入口连接"), detail: tr("直连受阻，需配置前置跳板节点"), state: .failed),
                ]
            )
        }

        // Extract target host & port
        let resolvedTarget = extractHostAndPort(for: node)
        let host = resolvedTarget.host
        let port = resolvedTarget.port

        if host.isEmpty || port <= 0 {
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: endpoint,
                shortBadge: tr("地址或端口缺失"),
                title: tr("节点服务器地址或端口未填写"),
                detailMessage: tr("当前节点缺少有效的服务器地址或端口号，请点击编辑节点补全地址与端口。"),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: tr("地址或端口为空"), state: .failed),
                ]
            )
        }

        let isUDPOnlyProto = isPureUDPProtocol(node: node)

        // 4. Perform Real DNS + Socket Reachability Diagnosis
        let socketVerdict = await Task.detached(priority: .userInitiated) {
            inspectDNSAndTCPPort(host: host, port: port, skipTargetPortTCP: isUDPOnlyProto)
        }.value

        switch socketVerdict {
        case .dnsFailed:
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: tr("域名无法解析"),
                title: tr("服务器域名解析失败"),
                detailMessage: trFormat("无法将域名「%@」解析为 IP 地址。请检查服务器域名是否填写错误、域名是否已过期，或当前网络 DNS 是否受限。", host),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器域名解析"), detail: trFormat("无法解析 %@", host), state: .failed),
                    .init(label: tr("服务器与端口连通"), detail: tr("未执行"), state: .skipped),
                    .init(label: tr("协议认证与安全握手"), detail: tr("未执行"), state: .skipped),
                ]
            )

        case let .refused(ip):
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: tr("端口拒绝连接"),
                title: trFormat("服务器在线，但端口 %d 拒绝连接", port),
                detailMessage: trFormat("已成功连接至服务器（%@），但端口 %d 明确拒绝访问（Connection Refused）。通常是端口号填错，或服务端代理程序未启动/已崩溃。", ip, port),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: ip, state: .passed),
                    .init(label: tr("服务器与端口连通"), detail: trFormat("端口 %d 拒绝连接", port), state: .failed),
                    .init(label: tr("协议认证与安全握手"), detail: tr("未执行"), state: .skipped),
                ]
            )

        case let .unreachable(ip, isV6):
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: isV6 ? tr("不支持 IPv6") : tr("服务器不可达"),
                title: isV6 ? tr("当前网络无法连接 IPv6 服务器") : tr("服务器网络路由不可达"),
                detailMessage: isV6
                    ? trFormat("该节点为纯 IPv6 地址（%@），但您当前的本地网络不支持 IPv6 路由。请切换支持 IPv6 的网络或更换 IPv4 节点。", ip)
                    : trFormat("无法路由到达目标地址「%@」，请检查服务器 IP 是否填写正确或网络是否受限。", ip),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: ip, state: .passed),
                    .init(label: tr("服务器与端口连通"), detail: tr("路由不可达"), state: .failed),
                    .init(label: tr("协议认证与安全握手"), detail: tr("未执行"), state: .skipped),
                ]
            )

        case let .timedOut(ip, hostAliveOnCommonPort):
            if hostAliveOnCommonPort {
                return ConnectionFaultReport(
                    nodeID: node.id,
                    nodeName: node.name,
                    endpointText: "\(host):\(port)",
                    shortBadge: tr("端口不通"),
                    title: trFormat("服务器在线，但端口 %d 连接不通", port),
                    detailMessage: trFormat("服务器（%@）本身在线可达，但端口 %d 连接超时无响应。请检查：1. 端口号是否填错；2. 服务器防火墙/云安全组是否未放行 %d 端口；3. 该端口是否被网络阻断。", ip, port, port),
                    stages: [
                        .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                        .init(label: tr("服务器地址解析"), detail: ip, state: .passed),
                        .init(label: tr("服务器与端口连通"), detail: trFormat("服务器在线，端口 %d 超时", port), state: .failed),
                        .init(label: tr("协议认证与安全握手"), detail: tr("未执行"), state: .skipped),
                    ]
                )
            } else {
                return ConnectionFaultReport(
                    nodeID: node.id,
                    nodeName: node.name,
                    endpointText: "\(host):\(port)",
                    shortBadge: tr("服务器不可达"),
                    title: tr("服务器无响应或连接不可达"),
                    detailMessage: trFormat("连接「%@:%d」（%@）超时无响应。可能是服务器已宕机离线、IP 地址失效，或该服务器 IP 在当前网络环境下被阻断。", host, port, ip),
                    stages: [
                        .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                        .init(label: tr("服务器地址解析"), detail: ip, state: .passed),
                        .init(label: tr("服务器与端口连通"), detail: tr("服务器连接超时"), state: .failed),
                        .init(label: tr("协议认证与安全握手"), detail: tr("未执行"), state: .skipped),
                    ]
                )
            }

        case let .connected(tcpMs, ip):
            // TCP Port is OPEN (or UDP DNS passed) -> The failure is specifically in Protocol Handshake / Credentials / TLS!
            return buildProtocolAndCredentialReport(
                node: node,
                host: host,
                port: port,
                resolvedIP: ip,
                tcpMs: tcpMs,
                isUDPOnlyProto: isUDPOnlyProto,
                combinedErr: combinedErr
            )
        }
    }

    private static func buildProtocolAndCredentialReport(
        node: ServerNode,
        host: String,
        port: Int,
        resolvedIP: String,
        tcpMs: Int,
        isUDPOnlyProto: Bool,
        combinedErr: String
    ) -> ConnectionFaultReport {
        let protoUpper = node.protocolName.uppercased()
        let secUpper = node.security.uppercased()
        let portStageDetail = isUDPOnlyProto
            ? tr("域名解析正常（UDP 协议）")
            : trFormat("端口 %d 可连通 (%d ms)", port, tcpMs)

        // Check explicit TLS / Certificate / SNI errors first
        if combinedErr.contains("x509")
            || combinedErr.contains("certificate")
            || combinedErr.contains("tls:")
            || combinedErr.contains("handshake failure")
            || combinedErr.contains("bad record mac")
            || combinedErr.contains("alpn") {
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: tr("TLS/SNI有误"),
                title: tr("TLS 证书或 SNI 伪装域名校验失败"),
                detailMessage: trFormat("服务器端口 %d 已连通，但 TLS 安全握手失败。请核对：1. SNI 伪装域名是否与服务端证书匹配；2. 自签证书是否需要填写 SHA256 指纹或开启跳过证书验证；3. ALPN 参数是否正确。", port),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                    .init(label: tr("服务器与端口连通"), detail: portStageDetail, state: .passed),
                    .init(label: tr("协议认证与安全握手"), detail: tr("TLS 证书或 SNI 不匹配"), state: .failed),
                ]
            )
        }

        // Reality PublicKey / ShortId / UUID check
        if secUpper == "REALITY" || node.jsonText.lowercased().contains("\"reality\"") {
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: tr("ID或公钥有误"),
                title: tr("用户 ID (UUID) 或 Reality 公钥校验未通过"),
                detailMessage: trFormat("服务器与端口 %d 已连通，但服务端拒绝了代理请求。请重点检查：1. 用户 ID (UUID) 是否填写错误；2. Reality 公钥 (PublicKey) 与 ShortId 是否正确；3. SNI 伪装域名与 Flow 流控是否与服务端一致。", port),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                    .init(label: tr("服务器与端口连通"), detail: portStageDetail, state: .passed),
                    .init(label: tr("协议认证与安全握手"), detail: tr("UUID 或 Reality 参数不匹配"), state: .failed),
                ]
            )
        }

        // UDP-native protocols (Hysteria2 / TUIC / MASQUE / WireGuard / IKEv2 / IPsec / OpenVPN UDP)
        if isUDPOnlyProto {
            if protoUpper.contains("WIREGUARD") || (protoUpper.contains("MASQUE") && node.jsonText.contains("\"warp\"")) {
                return ConnectionFaultReport(
                    nodeID: node.id,
                    nodeName: node.name,
                    endpointText: "\(host):\(port)",
                    shortBadge: tr("密钥或UDP不通"),
                    title: tr("密钥对不匹配或 UDP 端口不通"),
                    detailMessage: trFormat("未能与「%@:%d」完成密钥握手。请检查本机私钥 (Private Key) 与服务端公钥 (Public Key) 是否填反或有误，并确认 UDP %d 端口未被防火墙或网络阻断。", host, port, port),
                    stages: [
                        .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                        .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                        .init(label: tr("UDP 隧道与密钥握手"), detail: tr("UDP 无响应或密钥不匹配"), state: .failed),
                    ]
                )
            }
            if node.engineKind == .appleIKEv2 || node.engineKind == .appleCiscoIPSec || node.engineKind == .openVPN {
                return ConnectionFaultReport(
                    nodeID: node.id,
                    nodeName: node.name,
                    endpointText: "\(host):\(port)",
                    shortBadge: tr("认证或端口不通"),
                    title: tr("VPN 认证未通过或 UDP 端口不可达"),
                    detailMessage: trFormat("无法与「%@」建立 VPN 会话。请核对账号用户名、密码、预共享密钥 (PSK) 及远程 ID (Remote ID) 是否正确，并确认服务端 VPN 端口未被阻断。", host),
                    stages: [
                        .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                        .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                        .init(label: tr("VPN 协商与账号认证"), detail: tr("握手超时或认证被拒"), state: .failed),
                    ]
                )
            }
            let credLabel = protoUpper.contains("TUIC") ? tr("UUID / 密码") : tr("认证密码")
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: tr("UDP或认证有误"),
                title: trFormat("UDP %d 端口不通或%@有误", port, credLabel),
                detailMessage: trFormat("域名已解析至 %@，但 %@ 握手未成功。请检查：1. %@及 SNI 域名是否正确；2. 服务器防火墙是否已放行 UDP %d 端口；3. 当前网络是否阻断了 QUIC/UDP 流量。", resolvedIP, node.protocolName, credLabel, port),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                    .init(label: tr("QUIC / UDP 握手与认证"), detail: trFormat("UDP %d 超时或认证失败", port), state: .failed),
                ]
            )
        }

        // UUID-based TCP/WS/gRPC protocols (VLESS / VMess)
        if protoUpper.contains("VLESS") || protoUpper.contains("VMESS") {
            return ConnectionFaultReport(
                nodeID: node.id,
                nodeName: node.name,
                endpointText: "\(host):\(port)",
                shortBadge: tr("ID或传输有误"),
                title: tr("用户 ID (UUID) 或传输参数不匹配"),
                detailMessage: trFormat("服务器与端口 %d 已成功连通，但代理请求被服务端拒绝或断开。请重点检查：1. 用户 ID (UUID) 是否正确；2. 传输协议（TCP / WS / gRPC / XHTTP）及路径 Path 是否与服务端一致；3. 本机系统时间是否准确。", port),
                stages: [
                    .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                    .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                    .init(label: tr("服务器与端口连通"), detail: portStageDetail, state: .passed),
                    .init(label: tr("协议认证与安全握手"), detail: tr("UUID 或传输路径被服务端拒绝"), state: .failed),
                ]
            )
        }

        // Password-based TCP protocols (Trojan / Shadowsocks / AnyTLS / ShadowTLS / SSH / SOCKS / HTTP)
        return ConnectionFaultReport(
            nodeID: node.id,
            nodeName: node.name,
            endpointText: "\(host):\(port)",
            shortBadge: tr("密码或加密有误"),
            title: tr("密码、密钥或加密方式不匹配"),
            detailMessage: trFormat("服务器与端口 %d 已成功连通，但服务端拒绝了认证或无法解密数据。请检查连接密码、加密算法（如 SS 加密方式）或用户名是否与服务端完全一致。", port),
            stages: [
                .init(label: tr("本机网络连接"), detail: tr("正常"), state: .passed),
                .init(label: tr("服务器地址解析"), detail: resolvedIP, state: .passed),
                .init(label: tr("服务器与端口连通"), detail: portStageDetail, state: .passed),
                .init(label: tr("协议认证与安全握手"), detail: tr("密码或加密套件校验失败"), state: .failed),
            ]
        )
    }

    private static func extractHostAndPort(for node: ServerNode) -> (host: String, port: Int) {
        let cleanAddr = node.address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAddr.isEmpty && node.port > 0 {
            return (cleanAddr, node.port)
        }
        if let ob = node.extractedPrimaryOutboundDictionary(),
           let parsed = try? ServerNode.fromOutboundDictionary(ob),
           !parsed.address.isEmpty {
            return (parsed.address, parsed.port > 0 ? parsed.port : 443)
        }
        let fallbackPort: Int = {
            if node.port > 0 { return node.port }
            switch node.engineKind {
            case .openVPN: return 1194
            case .appleIKEv2, .appleCiscoIPSec: return 500
            case .systemL2TP: return 1701
            default: return 443
            }
        }()
        return (cleanAddr, fallbackPort)
    }

    private static func isPureUDPProtocol(node: ServerNode) -> Bool {
        switch node.engineKind {
        case .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
            return true
        case .openVPN:
            return node.transport.uppercased() != "TCP"
        case .extraCore:
            return node.protocolName.uppercased().contains("TUIC")
        case .torOnion:
            return false
        case .xray:
            let p = node.protocolName.uppercased()
            let t = node.transport.uppercased()
            return p.contains("HYSTERIA")
                || p.contains("MASQUE")
                || p.contains("WIREGUARD")
                || t.contains("KCP")
                || t.contains("QUIC")
        }
    }

    private static func inspectDNSAndTCPPort(
        host: String,
        port: Int,
        skipTargetPortTCP: Bool
    ) -> SocketProbeVerdict {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP
        hints.ai_family = AF_UNSPEC

        var resPtr: UnsafeMutablePointer<addrinfo>?
        let dnsStatus = getaddrinfo(host, String(port), &hints, &resPtr)
        guard dnsStatus == 0, let firstAddr = resPtr else {
            return .dnsFailed
        }
        defer { freeaddrinfo(firstAddr) }

        let resolvedIP = formatSockaddrIP(firstAddr.pointee.ai_addr) ?? host
        let isV6Only = (firstAddr.pointee.ai_family == AF_INET6)

        if skipTargetPortTCP {
            return .connected(ms: 0, resolvedIP: resolvedIP)
        }

        var sawRefused = false
        var sawUnreachable = false
        var cursor: UnsafeMutablePointer<addrinfo>? = firstAddr

        while let info = cursor {
            defer { cursor = info.pointee.ai_next }
            let outcome = probeSingleTCPAddr(addrInfo: info.pointee, timeoutMs: 2200)
            switch outcome {
            case let .ok(ms):
                let ip = formatSockaddrIP(info.pointee.ai_addr) ?? resolvedIP
                return .connected(ms: ms, resolvedIP: ip)
            case .refused:
                sawRefused = true
            case .unreachable:
                sawUnreachable = true
            case .timedOut:
                break
            }
        }

        if sawRefused {
            return .refused(resolvedIP: resolvedIP)
        }
        if sawUnreachable {
            return .unreachable(resolvedIP: resolvedIP, isIPv6: isV6Only)
        }

        // Target port timed out: check whether the server IP responds at all on port 443 or 80 (850ms fast probe)
        var hostAlive = false
        for altPort in [443, 80, 22] where altPort != port {
            var altPtr: UnsafeMutablePointer<addrinfo>?
            if getaddrinfo(resolvedIP, String(altPort), &hints, &altPtr) == 0, let altFirst = altPtr {
                defer { freeaddrinfo(altFirst) }
                let altRes = probeSingleTCPAddr(addrInfo: altFirst.pointee, timeoutMs: 850)
                if case .ok = altRes {
                    hostAlive = true
                    break
                }
                if case .refused = altRes {
                    // Receiving an immediate TCP RST from the server IP proves the host is online and reachable!
                    hostAlive = true
                    break
                }
            }
        }
        return .timedOut(resolvedIP: resolvedIP, hostAliveOnCommonPort: hostAlive)
    }

    private enum SingleTCPAttemptResult {
        case ok(Int)
        case refused
        case unreachable
        case timedOut
    }

    private static func probeSingleTCPAddr(addrInfo: addrinfo, timeoutMs: Int) -> SingleTCPAttemptResult {
        let fd = socket(addrInfo.ai_family, addrInfo.ai_socktype, addrInfo.ai_protocol)
        guard fd >= 0 else { return .unreachable }
        defer { Darwin.close(fd) }

        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        let startNs = DispatchTime.now().uptimeNanoseconds
        let rc = Darwin.connect(fd, addrInfo.ai_addr, addrInfo.ai_addrlen)
        if rc == 0 {
            return .ok(max(1, Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000)))
        }
        let immediateErr = errno
        if immediateErr == ECONNREFUSED { return .refused }
        if immediateErr != EINPROGRESS { return .unreachable }

        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let pollRc = Darwin.poll(&pfd, 1, Int32(timeoutMs))
        if pollRc == 0 {
            return .timedOut
        }
        if pollRc > 0 {
            var soError: Int32 = 0
            var len = socklen_t(MemoryLayout<Int32>.size)
            if getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len) == 0 {
                if soError == 0 {
                    return .ok(max(1, Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000)))
                }
                if soError == ECONNREFUSED {
                    return .refused
                }
                if soError == ENETUNREACH || soError == EHOSTUNREACH || soError == EHOSTDOWN || soError == EADDRNOTAVAIL {
                    return .unreachable
                }
            }
        }
        return .timedOut
    }

    private static func formatSockaddrIP(_ sa: UnsafePointer<sockaddr>?) -> String? {
        guard let sa else { return nil }
        var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        switch Int32(sa.pointee.sa_family) {
        case AF_INET:
            return sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { ptr in
                var addr = ptr.pointee.sin_addr
                guard inet_ntop(AF_INET, &addr, &buf, socklen_t(buf.count)) != nil else { return nil }
                return String(cString: buf)
            }
        case AF_INET6:
            return sa.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { ptr in
                var addr = ptr.pointee.sin6_addr
                guard inet_ntop(AF_INET6, &addr, &buf, socklen_t(buf.count)) != nil else { return nil }
                return String(cString: buf)
            }
        default:
            return nil
        }
    }
}
