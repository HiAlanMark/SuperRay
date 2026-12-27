#if os(macOS)
import Darwin
import SwiftUI

// MARK: - macOS Widescreen Network Engineering Toolbox
// 100% unified with MacProConnectDashboardView, ServersView, RoutingView & SettingsView:
// - Identical 1320pt max stage width, 24pt horizontal padding, and y=46pt top horizon alignment
// - Concentric Liquid Glass segmented bars & MacNativeMenuButton (zero ugly stock AppKit controls)
// - 4-Tile KPI overview header strip + responsive 2-column / master-detail desktop layouts

struct MacNetworkToolboxView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum ToolModule: String, CaseIterable, Identifiable {
        case packetCapture
        case httpBenchmark
        case dnsInspector
        case portAndTrace
        case routeSandboxAndNIC

        var id: String { rawValue }

        var title: String {
            switch self {
            case .packetCapture: return tr("抓包与流嗅探")
            case .httpBenchmark: return tr("连通与吞吐基准")
            case .dnsInspector: return tr("多源 DNS 诊断")
            case .portAndTrace: return tr("端口与路由追踪")
            case .routeSandboxAndNIC: return tr("分流沙盒与网卡")
            }
        }

        var icon: String {
            switch self {
            case .packetCapture: return "waveform.and.magnifyingglass"
            case .httpBenchmark: return "speedometer"
            case .dnsInspector: return "globe.badge.chevron.backward"
            case .portAndTrace: return "point.topleft.down.curvedto.point.bottomright.up"
            case .routeSandboxAndNIC: return "network.badge.shield.half.filled"
            }
        }
    }

    enum CaptureSubMode: String, CaseIterable, Identifiable {
        case xrayFlowSniffer
        case deepHTTPProxy

        var id: String { rawValue }

        var title: String {
            switch self {
            case .xrayFlowSniffer: return tr("实时连接与分流嗅探")
            case .deepHTTPProxy: return tr("HTTP / HTTPS 深度抓包代理")
            }
        }

        var icon: String {
            switch self {
            case .xrayFlowSniffer: return "waveform.path.ecg"
            case .deepHTTPProxy: return "network"
            }
        }
    }

    enum FlowDispositionFilter: String, CaseIterable, Identifiable {
        case all
        case proxy
        case direct
        case block

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return tr("全部")
            case .proxy: return tr("代理")
            case .direct: return tr("直连")
            case .block: return tr("阻断")
            }
        }
    }

    enum HTTPBenchmarkMode: String, CaseIterable, Identifiable {
        case abCompare
        case proxyOnly
        case directOnly

        var id: String { rawValue }

        var title: String {
            switch self {
            case .abCompare: return tr("双路同时对比 (代理 vs 直连)")
            case .proxyOnly: return tr("仅测代理隧道")
            case .directOnly: return tr("仅测物理直连")
            }
        }
    }

    enum PacketInspectorTab: String, CaseIterable, Identifiable {
        case requestHeaders
        case responseHeaders
        case responseBody
        case curlCommand

        var id: String { rawValue }

        var title: String {
            switch self {
            case .requestHeaders: return tr("请求头")
            case .responseHeaders: return tr("响应头")
            case .responseBody: return tr("响应载荷")
            case .curlCommand: return "cURL"
            }
        }
    }

    @State private var activeModule: ToolModule = .packetCapture

    // Module 1: Sniffer & Deep Packet Capture Proxy
    @State private var captureSubMode: CaptureSubMode = .xrayFlowSniffer
    @State private var flowMonitor = MacAccessLogStreamMonitor()
    @State private var flowFilter: FlowDispositionFilter = .all
    @State private var flowSearchText: String = ""
    @State private var autoHijackSystemProxyForCapture: Bool = true
    @State private var packetSearchText: String = ""
    @State private var selectedPacketID: UUID? = nil
    @State private var packetDetailTab: PacketInspectorTab = .requestHeaders
    @State private var hoveredFlowID: UUID? = nil

    // Module 2: HTTP / Bandwidth Benchmark
    @State private var benchmarkURL: String = "https://www.google.com/generate_204"
    @State private var benchmarkMode: HTTPBenchmarkMode = .abCompare
    @State private var isRunningBenchmark: Bool = false
    @State private var benchmarkReports: [MacHTTPProbeReport] = []
    @State private var expandedHeadersReportIDs: Set<UUID> = []

    // Module 3: Multi-DNS Inspector
    @State private var dnsDomainInput: String = "www.google.com"
    @State private var dnsRecordType: MacDNSRecordQueryType = .a
    @State private var isQueryingDNS: Bool = false
    @State private var dnsResults: [MacDNSResolverResult] = []

    // Module 4: Port Scanner, TCP Jitter & Traceroute
    @State private var targetHostInput: String = "1.1.1.1"
    @State private var targetPortsInput: String = "53, 80, 443, 8080, 8443"
    @State private var jitterPortInput: String = "443"
    @State private var jitterSampleCount: Int = 8
    @State private var isScanningPorts: Bool = false
    @State private var portScanResults: [MacPortScanItem] = []
    @State private var isMeasuringJitter: Bool = false
    @State private var jitterSummary: MacTCPJitterSummary? = nil
    @State private var tracerouteTask: Task<Void, Never>? = nil
    @State private var isRunningTraceroute: Bool = false
    @State private var tracerouteHops: [MacTracerouteHop] = []

    // Module 5: Routing Sandbox, Local Port Self-Test & NIC Matrix
    @State private var sandboxInput: String = "api.openai.com"
    @State private var isSimulatingRoute: Bool = false
    @State private var simulatedOutcome: MacSimulatedRouteOutcome? = nil
    @State private var nicRecords: [MacLocalNICRecord] = []
    @State private var localPortStatuses: [MacLocalPortStatusRecord] = []
    @State private var isRefreshingPorts: Bool = false

    private var captureProxy: MacPacketCaptureProxyService {
        MacPacketCaptureProxyService.shared
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                topToolboxCommandBar

                overviewKPIStrip

                Group {
                    switch activeModule {
                    case .packetCapture:
                        packetCaptureAndSnifferWorkspace
                    case .httpBenchmark:
                        httpBenchmarkWorkspace
                    case .dnsInspector:
                        dnsInspectorWorkspace
                    case .portAndTrace:
                        portAndTracerouteWorkspace
                    case .routeSandboxAndNIC:
                        routeSandboxAndNICWorkspace
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 2)
            .padding(.bottom, 24)
            .frame(maxWidth: 1320)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            syncFlowMonitorLifecycle()
            syncCaptureUpstreamPort()
            if nicRecords.isEmpty {
                refreshNICsAndLocalPorts()
            }
        }
        .onChange(of: store.connectionStatus) { _, _ in
            syncCaptureUpstreamPort()
            if activeModule == .routeSandboxAndNIC {
                refreshNICsAndLocalPorts()
            }
        }
        .onChange(of: store.activeLocalHttpPort) { _, _ in
            syncCaptureUpstreamPort()
        }
        .onChange(of: activeModule) { _, newMod in
            syncFlowMonitorLifecycle()
            if newMod == .routeSandboxAndNIC {
                refreshNICsAndLocalPorts()
            }
        }
        .onChange(of: captureSubMode) { _, _ in
            syncFlowMonitorLifecycle()
        }
        .onDisappear {
            flowMonitor.stopMonitoring()
            tracerouteTask?.cancel()
        }
    }

    private func syncCaptureUpstreamPort() {
        let upstream = store.connectionStatus == .connected ? store.activeLocalHttpPort : nil
        captureProxy.syncUpstreamXrayHttpPort(upstream)
    }

    private func syncFlowMonitorLifecycle() {
        if activeModule == .packetCapture && captureSubMode == .xrayFlowSniffer {
            flowMonitor.startMonitoring()
        } else {
            flowMonitor.stopMonitoring()
        }
    }

    private func refreshNICsAndLocalPorts() {
        nicRecords = MacRoutingAndInterfaceInspector.enumerateLocalInterfaces()
        isRefreshingPorts = true
        let sPort = store.activeLocalSocksPort ?? store.preferences.macPro.preferredSocksPort
        let hPort = store.activeLocalHttpPort ?? store.preferences.macPro.preferredHttpPort
        let lPort = store.routing.lanSharePort
        let lEnabled = store.routing.enableLanShare
        let mPort = store.connectionStatus == .connected ? store.activeMetricsPort : nil
        let cPort = captureProxy.isRunning ? captureProxy.listeningPort : store.preferences.macPro.captureProxyPort
        let bHost = store.preferences.macPro.bindLoopbackOnly ? "127.0.0.1" : "0.0.0.0"

        Task {
            localPortStatuses = await MacRoutingAndInterfaceInspector.inspectLocalListeningPorts(
                socksPort: sPort,
                httpPort: hPort,
                lanPort: lPort,
                lanEnabled: lEnabled,
                metricsPort: mPort,
                capturePort: cPort,
                bindHost: bHost
            )
            isRefreshingPorts = false
        }
    }

    // MARK: - Unified Top Command Header (Matches MacProConnectDashboardView Top Horizon 100%)

    private var topToolboxCommandBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                moduleSegmentedBar
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 10)
                contextualTopActionsStrip
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    moduleSegmentedBar
                }
                HStack {
                    contextualTopActionsStrip
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var moduleSegmentedBar: some View {
        HStack(spacing: 4) {
            ForEach(ToolModule.allCases) { mod in
                let active = activeModule == mod
                Button {
                    activeModule = mod
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mod.icon)
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 15)
                        Text(mod.title)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(active ? Color.primary : Color.secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3.5)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        }
    }

    @ViewBuilder
    private var contextualTopActionsStrip: some View {
        switch activeModule {
        case .packetCapture:
            if captureSubMode == .xrayFlowSniffer {
                HStack(spacing: 8) {
                    glassCommandPill(
                        title: flowMonitor.isPaused ? tr("继续") : tr("暂停"),
                        icon: flowMonitor.isPaused ? "play.fill" : "pause.fill",
                        tint: flowMonitor.isPaused ? SuperRayBrandPalette.themeBlueLight : .primary
                    ) {
                        flowMonitor.isPaused.toggle()
                    }

                    glassCommandPill(
                        title: tr("导出 JSON"),
                        icon: "doc.on.doc",
                        disabled: flowMonitor.items.isEmpty
                    ) {
                        PlatformClipboard.setString(flowMonitor.exportAsJSON())
                        store.showBanner(tr("已复制抓包连接流 JSON 数据"), tone: .success)
                    }

                    glassIconCommandButton(icon: "trash", tint: SuperRayBrandPalette.failureCrimson, helpText: tr("清空捕获列表")) {
                        flowMonitor.clear()
                    }
                }
            } else {
                HStack(spacing: 8) {
                    glassCommandPill(
                        title: tr("导出 JSON"),
                        icon: "doc.on.doc",
                        disabled: captureProxy.records.isEmpty
                    ) {
                        PlatformClipboard.setString(captureProxy.exportRecordsAsJSON())
                        store.showBanner(tr("已复制深度抓包会话 JSON 数据"), tone: .success)
                    }

                    glassCommandPill(title: tr("复制测试命令"), icon: "terminal") {
                        let p = captureProxy.isRunning ? captureProxy.listeningPort : store.preferences.macPro.captureProxyPort
                        PlatformClipboard.setString("curl -i -x http://127.0.0.1:\(p) http://example.com")
                        store.showBanner(tr("已复制终端抓包测试命令"), tone: .success)
                    }

                    glassIconCommandButton(icon: "trash", tint: SuperRayBrandPalette.failureCrimson, helpText: tr("清空捕获列表")) {
                        captureProxy.clearRecords()
                        selectedPacketID = nil
                    }
                }
            }

        case .httpBenchmark:
            glassCommandPill(
                title: isRunningBenchmark ? tr("测试中…") : tr("开始测试"),
                icon: "bolt.horizontal.fill",
                isPrimary: true,
                disabled: isRunningBenchmark
            ) {
                runHTTPBenchmark()
            }

        case .dnsInspector:
            glassCommandPill(
                title: isQueryingDNS ? tr("测试中…") : tr("并发解析"),
                icon: "magnifyingglass",
                isPrimary: true,
                disabled: isQueryingDNS
            ) {
                runDNSInspection()
            }

        case .portAndTrace:
            HStack(spacing: 8) {
                glassCommandPill(
                    title: isScanningPorts ? tr("扫描中…") : tr("端口扫描"),
                    icon: "dot.radiowaves.left.and.right",
                    isPrimary: true,
                    disabled: isScanningPorts
                ) {
                    runPortScan()
                }

                glassCommandPill(
                    title: isRunningTraceroute ? tr("停止追踪") : "Traceroute",
                    icon: isRunningTraceroute ? "stop.fill" : "point.topleft.down.curvedto.point.bottomright.up",
                    tint: isRunningTraceroute ? SuperRayBrandPalette.failureCrimson : .primary
                ) {
                    toggleTraceroute()
                }
            }

        case .routeSandboxAndNIC:
            glassCommandPill(
                title: tr("刷新网卡状态"),
                icon: "arrow.clockwise",
                disabled: isRefreshingPorts
            ) {
                refreshNICsAndLocalPorts()
            }
        }
    }

    // MARK: - Unified 4-Tile KPI Summary Strip (Matches ServersView & MacProConnectDashboardView)

    private var overviewKPIStrip: some View {
        let tiles = currentModuleKPITiles
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                ForEach(0..<tiles.count, id: \.self) { i in
                    kpiSummaryCard(tiles[i])
                        .frame(minWidth: 160, maxWidth: .infinity)
                }
            }

            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    kpiSummaryCard(tiles[0])
                    kpiSummaryCard(tiles[1])
                }
                HStack(spacing: 12) {
                    kpiSummaryCard(tiles[2])
                    kpiSummaryCard(tiles[3])
                }
            }
        }
    }

    private struct KPITileSpec {
        let title: String
        let value: String
        let subtitle: String
        let dotColor: Color
    }

    private var currentModuleKPITiles: [KPITileSpec] {
        switch activeModule {
        case .packetCapture:
            if captureSubMode == .xrayFlowSniffer {
                return [
                    KPITileSpec(
                        title: tr("嗅探捕获流"),
                        value: "\(flowMonitor.totalCapturedCount)",
                        subtitle: store.connectionStatus == .connected
                            ? (flowMonitor.isPaused ? tr("已暂停捕获") : tr("实时监听 access.log"))
                            : tr("等待隧道开启"),
                        dotColor: store.connectionStatus == .connected && !flowMonitor.isPaused ? .green : .secondary
                    ),
                    KPITileSpec(
                        title: tr("代理分流命中"),
                        value: "\(flowMonitor.proxyHitCount)",
                        subtitle: "PROXY / BALANCER",
                        dotColor: SuperRayBrandPalette.themeBlueLight
                    ),
                    KPITileSpec(
                        title: tr("直连分流命中"),
                        value: "\(flowMonitor.directHitCount)",
                        subtitle: "DIRECT / LAN",
                        dotColor: .teal
                    ),
                    KPITileSpec(
                        title: tr("拦截与阻断"),
                        value: "\(flowMonitor.blockHitCount)",
                        subtitle: "BLOCK / REJECTED",
                        dotColor: SuperRayBrandPalette.failureCrimson
                    ),
                ]
            } else {
                let completedCount = captureProxy.records.filter(\.isCompleted).count
                let avgMs: Int? = {
                    let vals = captureProxy.records.compactMap(\.latencyMs)
                    return vals.isEmpty ? nil : (vals.reduce(0, +) / vals.count)
                }()
                let totalDown = captureProxy.records.reduce(Int64(0)) { $0 + $1.downloadBytes }
                return [
                    KPITileSpec(
                        title: tr("深度抓包状态"),
                        value: captureProxy.isRunning ? ":\(captureProxy.listeningPort)" : tr("待机"),
                        subtitle: captureProxy.isRunning
                            ? (captureProxy.hijackingSystemProxy ? tr("已接管系统代理") : "127.0.0.1")
                            : tr("点击下方启动监听"),
                        dotColor: captureProxy.isRunning ? .green : .secondary
                    ),
                    KPITileSpec(
                        title: tr("捕获 HTTP 报文"),
                        value: "\(captureProxy.records.count)",
                        subtitle: "\(tr("已完成")) \(completedCount)",
                        dotColor: SuperRayBrandPalette.themeBlueLight
                    ),
                    KPITileSpec(
                        title: tr("平均首包延迟"),
                        value: avgMs.map { "\($0) ms" } ?? "—",
                        subtitle: "HTTP / CONNECT TTFB",
                        dotColor: SuperRayBrandPalette.geminiIndigo
                    ),
                    KPITileSpec(
                        title: tr("累计捕获下行"),
                        value: TrafficFormatter.formatBytes(totalDown),
                        subtitle: store.connectionStatus == .connected ? tr("级联代理隧道") : tr("本机物理直连"),
                        dotColor: .teal
                    ),
                ]
            }

        case .httpBenchmark:
            let proxyRep = benchmarkReports.first(where: \.isProxyPath)
            let directRep = benchmarkReports.first(where: { !$0.isProxyPath })
            let bestMbps = benchmarkReports.compactMap(\.throughputMbps).max()
            return [
                KPITileSpec(
                    title: tr("代理隧道首包"),
                    value: proxyRep?.ttfbMs.map { "\($0) ms" } ?? "—",
                    subtitle: proxyRep?.statusCode.map { "HTTP \($0) · \(proxyRep?.protocolName ?? "")" } ?? tr("待测试"),
                    dotColor: SuperRayBrandPalette.themeBlueLight
                ),
                KPITileSpec(
                    title: tr("物理直连首包"),
                    value: directRep?.ttfbMs.map { "\($0) ms" } ?? "—",
                    subtitle: directRep?.statusCode.map { "HTTP \($0) · \(directRep?.protocolName ?? "")" } ?? tr("待测试"),
                    dotColor: .teal
                ),
                KPITileSpec(
                    title: tr("代理总耗时"),
                    value: (proxyRep != nil && proxyRep?.errorText == nil) ? "\(proxyRep!.totalMs) ms" : "—",
                    subtitle: proxyRep?.tlsHandshakeMs.map { "TLS \($0) ms" } ?? "DNS + TCP + TLS",
                    dotColor: SuperRayBrandPalette.geminiIndigo
                ),
                KPITileSpec(
                    title: tr("峰值实测吞吐"),
                    value: bestMbps.map { String(format: "%.1f Mbps", $0) } ?? "—",
                    subtitle: tr("选 5MB 带宽包可测吞吐"),
                    dotColor: .green
                ),
            ]

        case .dnsInspector:
            let okSources = dnsResults.filter { !$0.records.isEmpty }
            let fastest = okSources.min(by: { $0.latencyMs < $1.latencyMs })
            let uniqueIPs = Set(dnsResults.flatMap(\.records)).count
            let poisoned = dnsResults.contains(where: \.suspectedPoisoned)
            return [
                KPITileSpec(
                    title: tr("并发解析源"),
                    value: dnsResults.isEmpty ? "5" : "\(okSources.count) / \(dnsResults.count)",
                    subtitle: "System · UDP 53 · DoH",
                    dotColor: SuperRayBrandPalette.themeBlueLight
                ),
                KPITileSpec(
                    title: tr("最快解析耗时"),
                    value: fastest.map { "\($0.latencyMs) ms" } ?? "—",
                    subtitle: fastest?.resolverName ?? tr("待查询"),
                    dotColor: .green
                ),
                KPITileSpec(
                    title: tr("去重记录总数"),
                    value: dnsResults.isEmpty ? "—" : "\(uniqueIPs)",
                    subtitle: "\(tr("记录类型")) \(dnsRecordType.rawValue)",
                    dotColor: SuperRayBrandPalette.geminiIndigo
                ),
                KPITileSpec(
                    title: tr("污染安全诊断"),
                    value: dnsResults.isEmpty ? "—" : (poisoned ? tr("发现异常") : tr("正常")),
                    subtitle: poisoned ? tr("含 FakeIP 或保留地址") : tr("无空洞地址特征"),
                    dotColor: poisoned ? SuperRayBrandPalette.failureCrimson : .teal
                ),
            ]

        case .portAndTrace:
            let openPorts = portScanResults.filter(\.isOpen)
            return [
                KPITileSpec(
                    title: tr("开放端口数"),
                    value: portScanResults.isEmpty ? "—" : "\(openPorts.count) / \(portScanResults.count)",
                    subtitle: targetHostInput,
                    dotColor: openPorts.isEmpty ? .secondary : .green
                ),
                KPITileSpec(
                    title: tr("平均握手延迟"),
                    value: jitterSummary?.avgMs.map { "\($0) ms" } ?? (openPorts.compactMap(\.rttMs).min().map { "\($0) ms" } ?? "—"),
                    subtitle: jitterSummary?.minMs.map { "Min \($0) ms / Max \(jitterSummary?.maxMs ?? 0) ms" } ?? "TCP SYN/ACK",
                    dotColor: SuperRayBrandPalette.themeBlueLight
                ),
                KPITileSpec(
                    title: tr("链路抖动 Jitter"),
                    value: jitterSummary?.jitterMs.map { "\($0) ms" } ?? "—",
                    subtitle: "\(tr("丢包率 Loss")) \(jitterSummary?.packetLossPercent ?? 0)%",
                    dotColor: SuperRayBrandPalette.geminiIndigo
                ),
                KPITileSpec(
                    title: tr("路由追踪跳数"),
                    value: tracerouteHops.isEmpty ? "—" : "\(tracerouteHops.count)",
                    subtitle: isRunningTraceroute ? tr("正在逐跳探测…") : "ICMP / UDP Hops",
                    dotColor: isRunningTraceroute ? .orange : .teal
                ),
            ]

        case .routeSandboxAndNIC:
            let listeningCount = localPortStatuses.filter(\.isListening).count
            let activeNICs = nicRecords.filter(\.isUpAndRunning).count
            return [
                KPITileSpec(
                    title: tr("当前分流模式"),
                    value: store.routing.mode.title,
                    subtitle: store.routing.normalizedRegions.isEmpty
                        ? tr("未限定特定国家")
                        : trFormat("%d 个分流地区", store.routing.normalizedRegions.count),
                    dotColor: SuperRayBrandPalette.themeBlueLight
                ),
                KPITileSpec(
                    title: tr("自定义分流规则"),
                    value: "\(store.routing.customRules.filter(\.isEnabled).count)",
                    subtitle: "\(tr("总计")) \(store.routing.customRules.count)",
                    dotColor: SuperRayBrandPalette.geminiIndigo
                ),
                KPITileSpec(
                    title: tr("本地监听就绪端口"),
                    value: localPortStatuses.isEmpty ? "—" : "\(listeningCount) / \(localPortStatuses.count)",
                    subtitle: store.preferences.macPro.bindLoopbackOnly ? "127.0.0.1" : "0.0.0.0",
                    dotColor: listeningCount > 0 ? .green : .secondary
                ),
                KPITileSpec(
                    title: tr("活跃网络接口"),
                    value: "\(activeNICs)",
                    subtitle: nicRecords.map(\.name).prefix(3).joined(separator: " · "),
                    dotColor: .teal
                ),
            ]
        }
    }

    private func kpiSummaryCard(_ spec: KPITileSpec) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5.5) {
                Circle()
                    .fill(spec.dotColor)
                    .frame(width: 6.5, height: 6.5)
                Text(spec.title)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(spec.value)
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(spec.subtitle)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                }
        }
    }

    // MARK: - Module 1: Packet Capture & Live Flow Sniffer

    private var packetCaptureAndSnifferWorkspace: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Sub-Mode Switcher + Unified Search Bar on a Single Harmonious Row
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    captureSubModeGlassBar
                    Spacer(minLength: 10)
                    if captureSubMode == .xrayFlowSniffer {
                        flowDispositionFilterBar
                        unifiedSearchField(
                            placeholder: tr("过滤域名、目标 IP、端口或出站标签…"),
                            text: $flowSearchText
                        )
                        .frame(minWidth: 220, maxWidth: 300)
                    } else {
                        unifiedSearchField(
                            placeholder: tr("按请求方法 (GET/POST/CONNECT)、主机、URL 或状态码过滤…"),
                            text: $packetSearchText
                        )
                        .frame(minWidth: 260, maxWidth: 360)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        captureSubModeGlassBar
                        Spacer(minLength: 0)
                        if captureSubMode == .xrayFlowSniffer {
                            flowDispositionFilterBar
                        }
                    }
                    if captureSubMode == .xrayFlowSniffer {
                        unifiedSearchField(
                            placeholder: tr("过滤域名、目标 IP、端口或出站标签…"),
                            text: $flowSearchText
                        )
                    } else {
                        unifiedSearchField(
                            placeholder: tr("按请求方法 (GET/POST/CONNECT)、主机、URL 或状态码过滤…"),
                            text: $packetSearchText
                        )
                    }
                }
            }

            if captureSubMode == .xrayFlowSniffer {
                xrayFlowSnifferCard
            } else {
                deepHTTPPacketCaptureWorkspace
            }
        }
    }

    private var captureSubModeGlassBar: some View {
        HStack(spacing: 4) {
            ForEach(CaptureSubMode.allCases) { item in
                let active = captureSubMode == item
                Button {
                    captureSubMode = item
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.icon)
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(width: 14)
                        Text(item.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(active ? .primary : .secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 11.5, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        )
    }

    private var flowDispositionFilterBar: some View {
        HStack(spacing: 3) {
            ForEach(FlowDispositionFilter.allCases) { f in
                let sel = flowFilter == f
                Button {
                    flowFilter = f
                } label: {
                    Text(f.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(sel ? SuperRayBrandPalette.themeBlueLight : .secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background {
                            if sel {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                    }
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        )
    }

    private var filteredFlows: [CapturedXrayFlowItem] {
        let q = flowSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return flowMonitor.items.filter { item in
            switch flowFilter {
            case .all: break
            case .proxy: if item.disposition != .proxy { return false }
            case .direct: if item.disposition != .direct { return false }
            case .block: if item.disposition != .block { return false }
            }
            if q.isEmpty { return true }
            return item.targetHost.lowercased().contains(q)
                || "\(item.targetPort)".contains(q)
                || item.outboundTag.lowercased().contains(q)
                || item.inboundTag.lowercased().contains(q)
        }
    }

    private var xrayFlowSnifferCard: some View {
        let rows = filteredFlows

        return SurfaceGroup(
            title: "实时连接与分流决策嗅探器",
            trailingHeaderText: trFormat("显示 %d 条", rows.count),
            footer: "点击任意连接右侧菜单，可一键将该域名或 IP 转为直连、代理或阻断分流规则。",
            contentPadding: EdgeInsets(top: 6, leading: 16, bottom: 8, trailing: 16)
        ) {
            // Structured Table Column Header
            HStack(spacing: 10) {
                Text(tr("时间"))
                    .frame(width: 84, alignment: .leading)
                Text(tr("协议"))
                    .frame(width: 52, alignment: .leading)
                Text(tr("目标主机与端口"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(tr("入站通道"))
                    .frame(width: 104, alignment: .trailing)
                Text(tr("分流决策"))
                    .frame(width: 78, alignment: .trailing)
                Color.clear
                    .frame(width: 26, height: 1)
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 6)
            .padding(.vertical, 8)

            SurfaceDivider(leadingInset: 0)

            if rows.isEmpty {
                VStack(spacing: 12) {
                    TonalIconWell(systemImage: "waveform.path.ecg")

                    VStack(spacing: 4) {
                        Text(
                            store.connectionStatus == .connected
                                ? tr("正在等待新的网络请求经过代理隧道…")
                                : tr("当前未开启隧道连接")
                        )
                        .font(AppTheme.rowTitleMediumFont)
                        .foregroundStyle(.primary)

                        Text(
                            store.connectionStatus == .connected
                                ? tr("浏览器或应用发起网络访问时，连接与命中规则将实时滚动显示在此处")
                                : tr("开启节点连接即可捕获实时分流轨迹；也可切换至 HTTP / HTTPS 深度抓包代理在未连接状态下直接抓包")
                        )
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                    }

                    if store.connectionStatus != .connected {
                        HStack(spacing: 10) {
                            if !store.nodes.isEmpty {
                                glassCommandPill(title: tr("开启连接"), icon: "bolt.horizontal.fill", isPrimary: true) {
                                    Task { await store.connect() }
                                }
                            }
                            glassCommandPill(title: tr("切换到深度抓包代理"), icon: "network") {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                                    captureSubMode = .deepHTTPProxy
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, item in
                            if idx > 0 {
                                SurfaceDivider(leadingInset: 6)
                            }
                            let isHovered = hoveredFlowID == item.id
                            HStack(spacing: 10) {
                                Text(item.timestampText)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 84, alignment: .leading)

                                Text(item.transportProto)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44)
                                    .padding(.vertical, 2.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                            .fill(AppTheme.subtleFill(for: colorScheme))
                                    )
                                    .frame(width: 52, alignment: .leading)

                                Text(item.targetPort > 0 ? "\(item.targetHost):\(item.targetPort)" : item.targetHost)
                                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Text(item.inboundTag.isEmpty ? "—" : item.inboundTag)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .frame(width: 104, alignment: .trailing)

                                dispositionBadge(item.disposition, rawTag: item.outboundTag)
                                    .frame(width: 78, alignment: .trailing)

                                MacNativeMenuButton {
                                    [
                                        .item(tr("复制目标地址"), systemImage: "doc.on.doc") {
                                            PlatformClipboard.setString(item.targetHost)
                                            store.showBanner(tr("已复制目标主机地址"), tone: .success)
                                        },
                                        .divider,
                                        .item(tr("一键加入「代理」自定义规则"), systemImage: "bolt.shield.fill") {
                                            quickAppendRouteRule(host: item.targetHost, action: .proxy)
                                        },
                                        .item(tr("一键加入「直连」自定义规则"), systemImage: "arrow.turn.up.right") {
                                            quickAppendRouteRule(host: item.targetHost, action: .direct)
                                        },
                                        .item(tr("一键加入「阻断」自定义规则"), systemImage: "hand.raised.slash.fill", isDestructive: true) {
                                            quickAppendRouteRule(host: item.targetHost, action: .block)
                                        },
                                    ]
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 14))
                                        .foregroundStyle(isHovered ? .primary : .secondary)
                                        .frame(width: 26, height: 26)
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 8)
                            .background {
                                if isHovered {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                }
                            }
                            .onHover { hovering in
                                hoveredFlowID = hovering ? item.id : (hoveredFlowID == item.id ? nil : hoveredFlowID)
                            }
                        }
                    }
                }
                .frame(minHeight: 280, maxHeight: 450)
            }
        }
    }

    private func dispositionBadge(_ disp: CapturedXrayFlowItem.RouteDisposition, rawTag: String) -> some View {
        let (title, color): (String, Color) = {
            switch disp {
            case .proxy: return ("PROXY", SuperRayBrandPalette.themeBlueLight)
            case .direct: return ("DIRECT", Color.teal)
            case .block: return ("BLOCK", SuperRayBrandPalette.failureCrimson)
            case .dns: return ("DNS", SuperRayBrandPalette.geminiIndigo)
            case .other: return (String(rawTag.uppercased().prefix(7)), Color.secondary)
            }
        }()

        return Text(title)
            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(
                Capsule()
                    .fill(color.opacity(colorScheme == .dark ? 0.18 : 0.11))
            )
    }

    private func quickAppendRouteRule(host: String, action: RouteAction) {
        let clean = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var v4 = in_addr()
        var v6 = in6_addr()
        let isIP = inet_pton(AF_INET, clean, &v4) == 1 || inet_pton(AF_INET6, clean, &v6) == 1
        let rule = CustomRouteRule(
            name: "抓包规则 · \(clean)",
            matchField: isIP ? .ipCIDR : .domainSuffix,
            value: isIP ? (clean.contains(":") ? clean : "\(clean)/32") : clean,
            action: action,
            isEnabled: true
        )
        store.routing.customRules.insert(rule, at: 0)
        store.savePersistedState()
        store.showBanner(trFormat("已将 %@ 加入「%@」分流规则", clean, action.title), tone: .success)
    }

    // MARK: - Submode B: Deep HTTP / HTTPS CONNECT Packet Capture Master-Detail Workspace

    private var filteredPackets: [CapturedHTTPPacketRecord] {
        let q = packetSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return captureProxy.records }
        return captureProxy.records.filter { rec in
            rec.host.lowercased().contains(q)
                || rec.urlOrPath.lowercased().contains(q)
                || rec.method.lowercased().contains(q)
                || "\(rec.statusCode ?? 0)".contains(q)
        }
    }

    private var deepHTTPPacketCaptureWorkspace: some View {
        let packets = filteredPackets
        let selectedPacket = packets.first(where: { $0.id == selectedPacketID }) ?? packets.first

        return VStack(alignment: .leading, spacing: 16) {
            // Unified Control Card
            SurfaceGroup(
                contentPadding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
            ) {
                HStack(spacing: 14) {
                    TonalIconWell(
                        systemImage: captureProxy.isRunning ? "waveform.circle.fill" : "record.circle",
                        active: captureProxy.isRunning
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr("内置 HTTP / HTTPS 深度抓包代理器"))
                            .font(AppTheme.rowTitleMediumFont)
                        Text(
                            captureProxy.isRunning
                                ? "127.0.0.1:\(captureProxy.listeningPort) · \(store.connectionStatus == .connected ? tr("上游已级联代理隧道") : tr("上游直连物理网络"))"
                                : tr("启动后可自动接管系统代理捕获请求头、响应头与载荷预览，停止时自动还原代理配置")
                        )
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 12)

                    HStack(spacing: 7) {
                        Text(tr("自动接管系统代理抓包"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Toggle("", isOn: $autoHijackSystemProxyForCapture)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .disabled(captureProxy.isRunning)
                    }

                    Button {
                        toggleDeepPacketCapture()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: captureProxy.isRunning ? "stop.fill" : "play.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(
                                captureProxy.isRunning
                                    ? trFormat("停止抓包 (:%d)", captureProxy.listeningPort)
                                    : trFormat("启动深度抓包 (:%d)", store.preferences.macPro.captureProxyPort)
                            )
                            .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .frame(height: 34)
                        .background(
                            Capsule().fill(
                                captureProxy.isRunning
                                    ? SuperRayBrandPalette.failureCrimson
                                    : SuperRayBrandPalette.themeBlueLight
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }

                if let err = captureProxy.lastError {
                    SurfaceDivider(leadingInset: 0)
                        .padding(.vertical, 6)
                    Text(err)
                        .font(AppTheme.metaFont)
                        .foregroundStyle(SuperRayBrandPalette.failureCrimson)
                }
            }

            // Master-Detail Widescreen Split (2-column on wide desktop, vertical stack on compact width)
            if packets.isEmpty {
                SurfaceGroup(title: "实时 HTTP / HTTPS 报文列表") {
                    VStack(spacing: 10) {
                        TonalIconWell(systemImage: "tray.and.arrow.down")
                        Text(
                            captureProxy.isRunning
                                ? tr("抓包监听已就绪，请在浏览器访问网页或执行 curl 命令查看实时报文")
                                : tr("点击上方「启动深度抓包」开始捕获 HTTP 请求头、响应头与 HTTPS CONNECT 隧道")
                        )
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 38)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        packetStreamListCard(packets: packets, selectedPacket: selectedPacket)
                            .frame(minWidth: 480, maxWidth: .infinity)

                        if let pkt = selectedPacket {
                            packetDetailInspectorCard(pkt: pkt)
                                .frame(minWidth: 380, idealWidth: 430, maxWidth: 480)
                        }
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        packetStreamListCard(packets: packets, selectedPacket: selectedPacket)
                        if let pkt = selectedPacket {
                            packetDetailInspectorCard(pkt: pkt)
                        }
                    }
                }
            }
        }
    }

    private func packetStreamListCard(
        packets: [CapturedHTTPPacketRecord],
        selectedPacket: CapturedHTTPPacketRecord?
    ) -> some View {
        SurfaceGroup(
            title: "实时 HTTP / HTTPS 报文列表",
            trailingHeaderText: trFormat("%d 条报文", packets.count),
            contentPadding: EdgeInsets(top: 6, leading: 12, bottom: 8, trailing: 12)
        ) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(packets.enumerated()), id: \.element.id) { idx, pkt in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 8)
                        }
                        let isSel = selectedPacket?.id == pkt.id
                        Button {
                            selectedPacketID = pkt.id
                        } label: {
                            HStack(spacing: 10) {
                                httpMethodBadge(pkt.method)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pkt.isHTTPSConnect ? "\(pkt.host):\(pkt.port)" : pkt.urlOrPath)
                                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    Text("\(pkt.formattedTime) · \(pkt.upstreamLabel) · ↑\(TrafficFormatter.formatBytes(pkt.uploadBytes)) ↓\(TrafficFormatter.formatBytes(pkt.downloadBytes))")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 6)

                                if let ms = pkt.latencyMs {
                                    Text("\(ms) ms")
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                }

                                statusCodeBadge(pkt.statusCode)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .background {
                                if isSel {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.16 : 0.09))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(minHeight: 320, maxHeight: 460)
        }
    }

    private func packetDetailInspectorCard(pkt: CapturedHTTPPacketRecord) -> some View {
        SurfaceGroup(
            title: "报文详情检视器",
            trailingHeaderText: "\(pkt.method) · \(pkt.statusCode.map(String.init) ?? "···")",
            contentPadding: EdgeInsets(top: 10, leading: 14, bottom: 12, trailing: 14)
        ) {
            // Custom Concentric Tab Bar
            HStack(spacing: 3) {
                ForEach(PacketInspectorTab.allCases) { tab in
                    let sel = packetDetailTab == tab
                    Button {
                        packetDetailTab = tab
                    } label: {
                        Text(tab.title)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(sel ? .primary : .secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background {
                                if sel {
                                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                        }
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    switch packetDetailTab {
                    case .requestHeaders:
                        Text("\(pkt.method) \(pkt.urlOrPath) \(pkt.httpVersion)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            .textSelection(.enabled)
                            .padding(.bottom, 2)
                        ForEach(Array(pkt.requestHeaders.enumerated()), id: \.offset) { _, pair in
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(pair.0):")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text(pair.1)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)
                            }
                        }

                    case .responseHeaders:
                        Text("HTTP \(pkt.statusCode.map(String.init) ?? "—") \(pkt.statusReason)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.teal)
                            .textSelection(.enabled)
                            .padding(.bottom, 2)
                        if pkt.responseHeaders.isEmpty {
                            Text(
                                pkt.isHTTPSConnect
                                    ? tr("HTTPS CONNECT 为端到端 TLS 加密隧道，应用层载荷不落地解密以保障证书安全。")
                                    : tr("暂无响应头字段")
                            )
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                        } else {
                            ForEach(Array(pkt.responseHeaders.enumerated()), id: \.offset) { _, pair in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("\(pair.0):")
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text(pair.1)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.primary)
                                        .textSelection(.enabled)
                                }
                            }
                        }

                    case .responseBody:
                        if pkt.isHTTPSConnect {
                            Text(tr("HTTPS CONNECT 为端到端 TLS 加密隧道，应用层载荷不落地解密以保障证书安全。"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        } else if pkt.responseBodyPreview.isEmpty {
                            Text(tr("当前报文无明文文本响应体或为二进制载荷"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(pkt.responseBodyPreview)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }

                    case .curlCommand:
                        Text(pkt.curlCommand)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .frame(minHeight: 240, maxHeight: 370)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            )
            .padding(.top, 8)

            HStack(spacing: 10) {
                Button {
                    PlatformClipboard.setString(pkt.curlCommand)
                    store.showBanner(tr("已复制 cURL 复现命令"), tone: .success)
                } label: {
                    Label(tr("复制 cURL"), systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                }
                .buttonStyle(.plain)

                Spacer()

                MacNativeMenuButton {
                    [
                        .item(tr("一键加入「代理」自定义规则"), systemImage: "bolt.shield.fill") {
                            quickAppendRouteRule(host: pkt.host, action: .proxy)
                        },
                        .item(tr("一键加入「直连」自定义规则"), systemImage: "arrow.turn.up.right") {
                            quickAppendRouteRule(host: pkt.host, action: .direct)
                        },
                        .item(tr("一键加入「阻断」自定义规则"), systemImage: "hand.raised.slash.fill", isDestructive: true) {
                            quickAppendRouteRule(host: pkt.host, action: .block)
                        },
                    ]
                } label: {
                    Label(tr("转为分流规则"), systemImage: "plus.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)
        }
    }

    private func toggleDeepPacketCapture() {
        let bypass = store.preferences.macPro.parsedSystemProxyBypassDomains
        if captureProxy.isRunning {
            captureProxy.stop(
                restoreNormalProxy: store.connectionStatus == .connected && store.preferences.macConfigureSystemProxy,
                bypassDomains: bypass
            )
            store.showBanner(tr("已停止深度抓包并还原代理设置"), tone: .info)
        } else {
            Task {
                let authorized = await store.licenseManager.ensureAuthorizedForConnection()
                guard authorized else {
                    store.showingLicenseGateSheet = true
                    store.showBanner(tr("尚未检测到 App Store 正版购买凭证，请先验证或购买授权"), tone: .error)
                    return
                }
                let upstream = (store.connectionStatus == .connected) ? store.activeLocalHttpPort : nil
                let sPort = store.activeLocalSocksPort ?? store.preferences.macPro.preferredSocksPort
                let hPort = store.activeLocalHttpPort ?? store.preferences.macPro.preferredHttpPort
                captureProxy.start(
                    port: store.preferences.macPro.captureProxyPort,
                    upstreamXrayHttpPort: upstream,
                    hijackSystemProxy: autoHijackSystemProxyForCapture,
                    wasSystemProxyActive: store.connectionStatus == .connected && store.preferences.macConfigureSystemProxy,
                    normalSocksPort: sPort,
                    normalHttpPort: hPort,
                    bypassDomains: bypass
                )
                if captureProxy.isRunning {
                    store.showBanner(trFormat("深度抓包代理已在 127.0.0.1:%d 启动", captureProxy.listeningPort), tone: .success)
                }
            }
        }
    }

    private func httpMethodBadge(_ method: String) -> some View {
        let color: Color = {
            switch method.uppercased() {
            case "GET": return SuperRayBrandPalette.themeBlueLight
            case "POST": return Color.teal
            case "CONNECT": return SuperRayBrandPalette.geminiIndigo
            case "DELETE": return SuperRayBrandPalette.failureCrimson
            default: return Color.orange
            }
        }()
        return Text(method.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .frame(width: 58)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(color.opacity(colorScheme == .dark ? 0.18 : 0.11))
            )
    }

    private func statusCodeBadge(_ code: Int?) -> some View {
        let text = code.map(String.init) ?? "···"
        let color: Color = {
            guard let c = code else { return .secondary }
            if (200...299).contains(c) { return .green }
            if (300...399).contains(c) { return .orange }
            return SuperRayBrandPalette.failureCrimson
        }()
        return Text(text)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .frame(width: 40)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(color.opacity(colorScheme == .dark ? 0.16 : 0.10)))
    }

    // MARK: - Module 2: HTTP / TLS Timing Waterfall & Proxy Throughput Benchmark

    private var httpBenchmarkWorkspace: some View {
        let presets: [(String, String)] = [
            ("Google 204", "https://www.google.com/generate_204"),
            ("Cloudflare Trace", "https://www.cloudflare.com/cdn-cgi/trace"),
            ("GitHub API", "https://api.github.com/zen"),
            ("Apple Captive", "https://captive.apple.com/hotspot-detect.html"),
            (tr("Cloudflare 5MB 带宽包"), "https://speed.cloudflare.com/__down?bytes=5000000"),
        ]

        return VStack(alignment: .leading, spacing: 16) {
            SurfaceGroup(
                title: "HTTP / TLS 阶段耗时瀑布与代理吞吐基准测试",
                footer: "支持同屏对比「代理隧道」与「物理直连」的 DNS、TCP 握手、TLS 握手、TTFB 首包延迟及实际下载带宽（Mbps）。"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(presets, id: \.0) { preset in
                                let active = benchmarkURL == preset.1
                                Button {
                                    benchmarkURL = preset.1
                                } label: {
                                    Text(preset.0)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(active ? SuperRayBrandPalette.themeBlueLight : .primary)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 5.5)
                                        .background(
                                            Capsule().fill(
                                                active
                                                    ? SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.20 : 0.12)
                                                    : AppTheme.subtleFill(for: colorScheme)
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        unifiedMonospacedInputField(
                            icon: "link",
                            placeholder: "https://www.google.com/generate_204",
                            text: $benchmarkURL,
                            onSubmit: { runHTTPBenchmark() }
                        )

                        MacNativeMenuButton {
                            HTTPBenchmarkMode.allCases.map { mode in
                                .item(mode.title, isChecked: benchmarkMode == mode) {
                                    benchmarkMode = mode
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(benchmarkMode.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            )
                        }

                        glassCommandPill(
                            title: isRunningBenchmark ? tr("测试中…") : tr("开始测试"),
                            icon: "play.fill",
                            isPrimary: true,
                            height: 36,
                            disabled: isRunningBenchmark
                        ) {
                            runHTTPBenchmark()
                        }
                    }
                }
                .padding(.vertical, 10)
            }

            if !benchmarkReports.isEmpty {
                if benchmarkReports.count == 2 {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            benchmarkReportCard(benchmarkReports[0])
                                .frame(minWidth: 380, maxWidth: .infinity)
                            benchmarkReportCard(benchmarkReports[1])
                                .frame(minWidth: 380, maxWidth: .infinity)
                        }
                        VStack(spacing: 16) {
                            benchmarkReportCard(benchmarkReports[0])
                            benchmarkReportCard(benchmarkReports[1])
                        }
                    }
                } else {
                    ForEach(benchmarkReports) { rep in
                        benchmarkReportCard(rep)
                    }
                }
            }
        }
    }

    private func benchmarkReportCard(_ rep: MacHTTPProbeReport) -> some View {
        let showHeaders = expandedHeadersReportIDs.contains(rep.id)
        return SurfaceGroup(
            title: rep.pathLabel,
            trailingHeaderText: rep.statusCode.map { "HTTP \($0) · \(rep.protocolName)" } ?? tr("未完成")
        ) {
            if let err = rep.errorText {
                HStack(alignment: .top, spacing: 10) {
                    TonalIconWell(systemImage: "exclamationmark.triangle", destructive: true)
                    Text(err)
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
                .padding(.vertical, 12)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    // Phase Metrics Row
                    HStack(spacing: 12) {
                        phaseMetricChip(title: "DNS", value: rep.dnsMs.map { "\($0) ms" } ?? "—", tint: .cyan)
                        phaseMetricChip(title: "TCP", value: rep.tcpConnectMs.map { "\($0) ms" } ?? "—", tint: SuperRayBrandPalette.themeBlueLight)
                        phaseMetricChip(title: "TLS", value: rep.tlsHandshakeMs.map { "\($0) ms" } ?? "—", tint: SuperRayBrandPalette.geminiIndigo)
                        phaseMetricChip(title: "TTFB", value: rep.ttfbMs.map { "\($0) ms" } ?? "—", tint: .teal)
                        phaseMetricChip(title: tr("总耗时"), value: "\(rep.totalMs) ms", tint: .primary)
                        if let mbps = rep.throughputMbps {
                            phaseMetricChip(
                                title: tr("实测带宽"),
                                value: String(format: "%.1f Mbps", mbps),
                                tint: .green
                            )
                        }
                    }

                    // Visual Proportional Timing Waterfall Bar
                    timingWaterfallBar(rep: rep)

                    HStack {
                        Text("\(tr("远端端点"))：\(rep.remoteEndpoint) · \(TrafficFormatter.formatBytes(rep.downloadedBytes))\(rep.serverHeaderSummary.isEmpty ? "" : " · \(rep.serverHeaderSummary)")")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        if !rep.headers.isEmpty {
                            Button(showHeaders ? tr("收起响应头") : tr("查看响应头")) {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    if showHeaders {
                                        expandedHeadersReportIDs.remove(rep.id)
                                    } else {
                                        expandedHeadersReportIDs.insert(rep.id)
                                    }
                                }
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            .buttonStyle(.plain)
                        }
                    }

                    if showHeaders {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(rep.headers.enumerated()), id: \.offset) { _, pair in
                                Text("\(pair.0): \(pair.1)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }

                    if !rep.bodySnippet.isEmpty && rep.downloadedBytes < 32_768 {
                        Text(rep.bodySnippet)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                    }
                }
                .padding(.vertical, 12)
            }
        }
    }

    private func timingWaterfallBar(rep: MacHTTPProbeReport) -> some View {
        let d = CGFloat(max(0, rep.dnsMs ?? 0))
        let c = CGFloat(max(0, rep.tcpConnectMs ?? 0))
        let s = CGFloat(max(0, rep.tlsHandshakeMs ?? 0))
        let w = CGFloat(max(1, rep.ttfbMs ?? rep.totalMs))
        let sum = max(1, d + c + s + w)

        return GeometryReader { geo in
            let width = max(20, geo.size.width)
            HStack(spacing: 2) {
                if d > 0 {
                    Capsule().fill(Color.cyan).frame(width: max(6, width * (d / sum)))
                }
                if c > 0 {
                    Capsule().fill(SuperRayBrandPalette.themeBlueLight).frame(width: max(6, width * (c / sum)))
                }
                if s > 0 {
                    Capsule().fill(SuperRayBrandPalette.geminiIndigo).frame(width: max(6, width * (s / sum)))
                }
                Capsule().fill(Color.teal).frame(maxWidth: .infinity)
            }
        }
        .frame(height: 6)
    }

    private func phaseMetricChip(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func runHTTPBenchmark() {
        isRunningBenchmark = true
        benchmarkReports = []
        let connected = store.connectionStatus == .connected
        let utun = store.activeSessionUsedKernelUtun
        let proxyPort = connected ? (store.activeLocalHttpPort ?? store.preferences.macPro.preferredHttpPort) : nil
        let target = benchmarkURL
        let mode = benchmarkMode

        Task {
            var out: [MacHTTPProbeReport] = []
            switch mode {
            case .abCompare:
                async let proxyRep = MacHTTPBenchmarkInspector.runProbe(
                    urlString: target,
                    useProxy: true,
                    isTunnelConnected: connected,
                    usesKernelUtun: utun,
                    localHttpProxyPort: proxyPort
                )
                async let directRep = MacHTTPBenchmarkInspector.runProbe(
                    urlString: target,
                    useProxy: false,
                    isTunnelConnected: connected,
                    usesKernelUtun: false,
                    localHttpProxyPort: nil
                )
                out = await [proxyRep, directRep]
            case .proxyOnly:
                out = [await MacHTTPBenchmarkInspector.runProbe(
                    urlString: target,
                    useProxy: true,
                    isTunnelConnected: connected,
                    usesKernelUtun: utun,
                    localHttpProxyPort: proxyPort
                )]
            case .directOnly:
                out = [await MacHTTPBenchmarkInspector.runProbe(
                    urlString: target,
                    useProxy: false,
                    isTunnelConnected: connected,
                    usesKernelUtun: false,
                    localHttpProxyPort: nil
                )]
            }
            benchmarkReports = out
            isRunningBenchmark = false
        }
    }

    // MARK: - Module 3: Multi-Resolver DNS Comparison & Poisoning Verdict

    private var dnsInspectorWorkspace: some View {
        let presets = ["www.google.com", "api.openai.com", "github.com", "www.apple.com", "www.bilibili.com"]

        return VStack(alignment: .leading, spacing: 16) {
            SurfaceGroup(
                title: "多源 DNS 解析对比与污染诊断器",
                footer: "并发查询系统默认 DNS、国内直连 UDP 53（阿里 / 腾讯 DNSPod）及加密 DoH（Cloudflare / Google），支持 A / AAAA / CNAME 对比。"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(presets, id: \.self) { dom in
                                    let active = dnsDomainInput == dom
                                    Button {
                                        dnsDomainInput = dom
                                        runDNSInspection()
                                    } label: {
                                        Text(dom)
                                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                                            .foregroundStyle(active ? SuperRayBrandPalette.themeBlueLight : .primary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(
                                                Capsule().fill(
                                                    active
                                                        ? SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.20 : 0.12)
                                                        : AppTheme.subtleFill(for: colorScheme)
                                                )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Spacer(minLength: 8)

                        // A / AAAA / CNAME Concentric Glass Switcher
                        HStack(spacing: 3) {
                            ForEach(MacDNSRecordQueryType.allCases) { rtype in
                                let sel = dnsRecordType == rtype
                                Button {
                                    dnsRecordType = rtype
                                    if !dnsResults.isEmpty {
                                        runDNSInspection()
                                    }
                                } label: {
                                    Text(rtype.rawValue)
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(sel ? .primary : .secondary)
                                        .padding(.horizontal, 10)
                                        .frame(height: 28)
                                        .background {
                                            if sel {
                                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                                    .overlay {
                                                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                                    }
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(RoundedRectangle(cornerRadius: 10).fill(AppTheme.subtleFill(for: colorScheme)))
                    }

                    HStack(spacing: 10) {
                        unifiedMonospacedInputField(
                            icon: "globe",
                            placeholder: "www.google.com",
                            text: $dnsDomainInput,
                            onSubmit: { runDNSInspection() }
                        )

                        glassCommandPill(
                            title: isQueryingDNS ? tr("测试中…") : tr("并发解析"),
                            icon: "magnifyingglass",
                            isPrimary: true,
                            height: 36,
                            disabled: isQueryingDNS
                        ) {
                            runDNSInspection()
                        }
                    }
                }
                .padding(.vertical, 10)
            }

            if !dnsResults.isEmpty {
                let verdict = MacMultiDNSInspector.evaluateConsistencySummary(dnsResults)
                SurfaceGroup(
                    contentPadding: EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
                ) {
                    HStack(spacing: 12) {
                        TonalIconWell(
                            systemImage: verdict.isWarning ? "exclamationmark.shield" : "checkmark.shield",
                            destructive: verdict.isWarning
                        )
                        Text(verdict.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                }

                SurfaceGroup(title: "各解析源返回记录对比", trailingHeaderText: dnsRecordType.rawValue) {
                    ForEach(Array(dnsResults.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text(item.resolverName)
                                    .font(.system(size: 14, weight: .medium))
                                Text(item.protocolBadge)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))

                                if item.suspectedPoisoned {
                                    Text(tr("FakeIP / 疑似污染地址"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(SuperRayBrandPalette.failureCrimson)
                                        .padding(.horizontal, 7.5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(SuperRayBrandPalette.failureCrimson.opacity(0.12)))
                                }

                                Spacer()

                                if item.latencyMs > 0 {
                                    Text("\(item.latencyMs) ms")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if let err = item.errorText, item.records.isEmpty {
                                Text(err)
                                    .font(AppTheme.metaFont)
                                    .foregroundStyle(.secondary)
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(item.records, id: \.self) { rec in
                                            Button {
                                                PlatformClipboard.setString(rec)
                                                store.showBanner(trFormat("已复制解析记录 %@", rec), tone: .success)
                                            } label: {
                                                HStack(spacing: 5) {
                                                    Text(rec)
                                                        .font(.system(size: 12, design: .monospaced))
                                                    Image(systemName: "doc.on.doc")
                                                        .font(.system(size: 9.5))
                                                        .foregroundStyle(.tertiary)
                                                }
                                                .padding(.horizontal, 9.5)
                                                .padding(.vertical, 4.5)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 10)
                    }
                }
            }
        }
    }

    private func runDNSInspection() {
        isQueryingDNS = true
        let domain = dnsDomainInput
        let rtype = dnsRecordType
        let proxyPort = (store.connectionStatus == .connected) ? store.activeLocalHttpPort : nil
        Task {
            dnsResults = await MacMultiDNSInspector.inspectDomain(domain, recordType: rtype, localHttpProxyPort: proxyPort)
            isQueryingDNS = false
        }
    }

    // MARK: - Module 4: Multi-Port Scanner, TCP Jitter Waveform & Structured Traceroute

    private var portAndTracerouteWorkspace: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    portAndJitterConfigCard
                    if let jit = jitterSummary {
                        tcpJitterWaveformCard(jit)
                    }
                    if !portScanResults.isEmpty {
                        portMatrixCard
                    }
                }
                .frame(minWidth: 440, maxWidth: .infinity)

                structuredTracerouteCard
                    .frame(minWidth: 400, maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 16) {
                portAndJitterConfigCard
                if let jit = jitterSummary {
                    tcpJitterWaveformCard(jit)
                }
                if !portScanResults.isEmpty {
                    portMatrixCard
                }
                structuredTracerouteCard
            }
        }
    }

    private var portAndJitterConfigCard: some View {
        SurfaceGroup(
            title: "TCP 并发端口探测与链路抖动配置",
            footer: "纯 TCP 三次握手精准测量，不掺杂 ICMP 回退，准确反映目标防火墙开放端口与真实链路波动。"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text(tr("目标主机"))
                        .font(.system(size: 13.5))
                        .frame(width: 72, alignment: .leading)

                    unifiedMonospacedInputField(
                        icon: "server.rack",
                        placeholder: "1.1.1.1",
                        text: $targetHostInput
                    )

                    if let selHost = store.selectedNode?.address, !selHost.isEmpty, store.selectedNode?.kind == .outbound {
                        Button(tr("填入当前节点主机")) {
                            targetHostInput = selHost
                            if let p = store.selectedNode?.port, p > 0 {
                                jitterPortInput = "\(p)"
                                if !targetPortsInput.contains("\(p)") {
                                    targetPortsInput = "\(p), 80, 443"
                                }
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 10) {
                    Text(tr("扫描端口"))
                        .font(.system(size: 13.5))
                        .frame(width: 72, alignment: .leading)

                    unifiedMonospacedInputField(
                        icon: "number",
                        placeholder: "22, 53, 80, 443, 8080, 8443",
                        text: $targetPortsInput,
                        onSubmit: { runPortScan() }
                    )

                    glassCommandPill(
                        title: isScanningPorts ? tr("扫描中…") : tr("端口扫描"),
                        icon: "magnifyingglass",
                        isPrimary: true,
                        height: 36,
                        disabled: isScanningPorts
                    ) {
                        runPortScan()
                    }
                }

                HStack(spacing: 10) {
                    Text(tr("抖动端口"))
                        .font(.system(size: 13.5))
                        .frame(width: 72, alignment: .leading)

                    TextField("443", text: $jitterPortInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, design: .monospaced))
                        .frame(width: 72)
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                }
                        )

                    MacNativeMenuButton {
                        [6, 12, 20].map { n in
                            .item(trFormat("%d 次采样", n), isChecked: jitterSampleCount == n) {
                                jitterSampleCount = n
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(trFormat("%d 次采样", jitterSampleCount))
                                .font(.system(size: 12.5, weight: .medium))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }

                    glassCommandPill(
                        title: isMeasuringJitter ? tr("采样中…") : tr("开始抖动采样"),
                        icon: "waveform",
                        height: 36,
                        disabled: isMeasuringJitter
                    ) {
                        runJitterTest()
                    }

                    Spacer(minLength: 0)
                }
            }
            .padding(.vertical, 10)
        }
    }

    private func tcpJitterWaveformCard(_ jit: MacTCPJitterSummary) -> some View {
        let maxSample = max(1, jit.samplesMs.compactMap { $0 }.max() ?? 100)

        return SurfaceGroup(title: "TCP 连续握手延迟与抖动分析") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    phaseMetricChip(title: tr("最低 Min"), value: jit.minMs.map { "\($0) ms" } ?? "—", tint: .green)
                    phaseMetricChip(title: tr("平均 Avg"), value: jit.avgMs.map { "\($0) ms" } ?? "—", tint: SuperRayBrandPalette.themeBlueLight)
                    phaseMetricChip(title: tr("最高 Max"), value: jit.maxMs.map { "\($0) ms" } ?? "—", tint: .orange)
                    phaseMetricChip(title: tr("抖动 Jitter"), value: jit.jitterMs.map { "\($0) ms" } ?? "—", tint: SuperRayBrandPalette.geminiIndigo)
                    phaseMetricChip(title: tr("丢包率 Loss"), value: "\(jit.packetLossPercent)%", tint: jit.packetLossPercent == 0 ? .teal : SuperRayBrandPalette.failureCrimson)
                }

                // Sample Latency Bar Sparkline
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(jit.samplesMs.enumerated()), id: \.offset) { idx, val in
                        VStack(spacing: 4) {
                            Text(val.map { "\($0)" } ?? "×")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(val == nil ? SuperRayBrandPalette.failureCrimson : .secondary)

                            let norm = val.map { max(0.14, CGFloat($0) / CGFloat(maxSample)) } ?? 1.0
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(
                                    val == nil
                                        ? SuperRayBrandPalette.failureCrimson.opacity(0.45)
                                        : SuperRayBrandPalette.themeBlueLight.opacity(0.82)
                                )
                                .frame(height: 44 * norm)

                            Text("#\(idx + 1)")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )
            }
            .padding(.vertical, 10)
        }
    }

    private var portMatrixCard: some View {
        SurfaceGroup(title: "端口开放状态矩阵") {
            ForEach(Array(portScanResults.enumerated()), id: \.element.id) { idx, item in
                if idx > 0 { SurfaceDivider(leadingInset: 0) }
                HStack(spacing: 10) {
                    Circle()
                        .fill(item.isOpen ? Color.green : Color.secondary.opacity(0.32))
                        .frame(width: 8, height: 8)
                    Text("TCP \(item.port)")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .frame(width: 84, alignment: .leading)
                    Text(item.serviceHint)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(item.isOpen ? "\(tr("开放")) · \(item.rttMs ?? 0) ms" : tr("关闭 / 超时"))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(item.isOpen ? Color.green : .secondary)
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var structuredTracerouteCard: some View {
        let maxRTT = max(1.0, tracerouteHops.compactMap(\.rttMs).max() ?? 100.0)

        return SurfaceGroup(
            title: "逐跳路由路径 (Traceroute)",
            trailingHeaderText: targetHostInput
        ) {
            HStack {
                Text(tr("探测数据包到达目标主机所经过的各级骨干网路由节点"))
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.secondary)
                Spacer()
                if !tracerouteHops.isEmpty {
                    Button {
                        let raw = tracerouteHops.map(\.rawLine).joined(separator: "\n")
                        PlatformClipboard.setString(raw)
                        store.showBanner(tr("已复制 Traceroute 路由路径"), tone: .success)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                glassCommandPill(
                    title: isRunningTraceroute ? tr("停止追踪") : tr("启动追踪"),
                    icon: isRunningTraceroute ? "stop.fill" : "play.fill",
                    isPrimary: !isRunningTraceroute,
                    tint: isRunningTraceroute ? SuperRayBrandPalette.failureCrimson : .white,
                    height: 30
                ) {
                    toggleTraceroute()
                }
            }
            .padding(.vertical, 8)

            SurfaceDivider(leadingInset: 0)

            if tracerouteHops.isEmpty {
                VStack(spacing: 8) {
                    TonalIconWell(systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    Text(isRunningTraceroute ? tr("正在等待第 1 跳路由响应…") : tr("点击右上角「启动追踪」实时测绘逐跳路由节点与延迟"))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(tracerouteHops.enumerated()), id: \.element.id) { idx, hop in
                            if idx > 0 { SurfaceDivider(leadingInset: 0) }
                            HStack(spacing: 10) {
                                Text("#\(hop.hopNumber)")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 32, alignment: .leading)

                                Button {
                                    if !hop.isTimeout {
                                        PlatformClipboard.setString(hop.hostOrIP)
                                        store.showBanner(trFormat("已复制解析记录 %@", hop.hostOrIP), tone: .success)
                                    }
                                } label: {
                                    Text(hop.hostOrIP)
                                        .font(.system(size: 12.5, design: .monospaced))
                                        .foregroundStyle(hop.isTimeout ? .tertiary : .primary)
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)

                                Spacer(minLength: 8)

                                if let rtt = hop.rttMs {
                                    let frac = min(1.0, max(0.08, rtt / maxRTT))
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.65))
                                        .frame(width: 64 * frac, height: 5)

                                    Text(String(format: "%.1f ms", rtt))
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                        .frame(width: 64, alignment: .trailing)
                                } else {
                                    Text("*")
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 64, alignment: .trailing)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                .frame(minHeight: 250, maxHeight: 420)
            }
        }
    }

    private func runPortScan() {
        let ports = targetPortsInput
            .components(separatedBy: CharacterSet(charactersIn: ",; "))
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard !ports.isEmpty else { return }
        isScanningPorts = true
        let host = targetHostInput
        Task {
            portScanResults = await MacPortAndRouteDiagnosticService.scanPorts(host: host, ports: ports)
            isScanningPorts = false
        }
    }

    private func runJitterTest() {
        let port = Int(jitterPortInput.filter(\.isNumber)) ?? 443
        let count = jitterSampleCount
        isMeasuringJitter = true
        let host = targetHostInput
        Task {
            jitterSummary = await MacPortAndRouteDiagnosticService.measureTCPJitter(host: host, port: port, count: count)
            isMeasuringJitter = false
        }
    }

    private func toggleTraceroute() {
        if isRunningTraceroute {
            tracerouteTask?.cancel()
            tracerouteTask = nil
            isRunningTraceroute = false
            return
        }
        tracerouteHops = []
        isRunningTraceroute = true
        let host = targetHostInput
        tracerouteTask = Task { @MainActor in
            await MacPortAndRouteDiagnosticService.runStructuredTraceroute(host: host) { hop in
                tracerouteHops.append(hop)
            }
            isRunningTraceroute = false
        }
    }

    // MARK: - Module 5: Routing Rule Sandbox, Local Listening Port Matrix & Hardware/utun NICs

    private var routeSandboxAndNICWorkspace: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                routeSandboxCard
                    .frame(minWidth: 420, maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 16) {
                    localListeningPortMatrixCard
                    hardwareNICMatrixCard
                }
                .frame(minWidth: 420, maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 16) {
                routeSandboxCard
                localListeningPortMatrixCard
                hardwareNICMatrixCard
            }
        }
    }

    private var routeSandboxCard: some View {
        let sampleTargets = ["api.openai.com", "github.com", "192.168.1.1", "doubleclick.net", "223.5.5.5"]

        return SurfaceGroup(
            title: "分流规则仿真沙盒",
            footer: "输入任意域名或 IP 地址，即时推演当前分流模式、自定义规则及国家/地区策略下的实际出站走向。"
        ) {
            VStack(alignment: .leading, spacing: 12) {
                let activeRegions = store.routing.normalizedRegions
                if store.routing.mode == .smart && !activeRegions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text(store.routing.regionPolicy.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                                )

                            ForEach(activeRegions, id: \.self) { code in
                                HStack(spacing: 5) {
                                    RegionFlagBadge(code: code, width: 18, height: 12, cornerRadius: 2.5)
                                    Text(GeoIPRegionCatalog.displayName(for: code))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            }
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(sampleTargets, id: \.self) { t in
                            Button(t) {
                                sandboxInput = t
                                runRouteSimulation()
                            }
                            .font(.system(size: 11.5, design: .monospaced))
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 10) {
                    unifiedMonospacedInputField(
                        icon: "arrow.triangle.branch",
                        placeholder: "api.openai.com",
                        text: $sandboxInput,
                        onSubmit: { runRouteSimulation() }
                    )

                    glassCommandPill(
                        title: tr("推演分流走向"),
                        icon: "play.fill",
                        isPrimary: true,
                        height: 36,
                        disabled: isSimulatingRoute
                    ) {
                        runRouteSimulation()
                    }
                }

                if let sim = simulatedOutcome {
                    SurfaceDivider(leadingInset: 0)

                    let actionColor: Color = {
                        switch sim.finalAction {
                        case .proxy: return SuperRayBrandPalette.themeBlueLight
                        case .direct: return .teal
                        case .block: return SuperRayBrandPalette.failureCrimson
                        }
                    }()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            TonalIconWell(systemImage: sim.finalAction.symbolName, destructive: sim.finalAction == .block)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(sim.targetInput)  →  \(sim.finalAction.title)")
                                    .font(.system(size: 14.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(actionColor)
                                Text("\(tr("命中规则"))：\(sim.matchedRuleSummary)")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.primary)
                            }
                            Spacer()

                            MacNativeMenuButton {
                                [
                                    .item(tr("一键加入「代理」自定义规则"), systemImage: "bolt.shield.fill") {
                                        quickAppendRouteRule(host: sim.targetInput, action: .proxy)
                                    },
                                    .item(tr("一键加入「直连」自定义规则"), systemImage: "arrow.turn.up.right") {
                                        quickAppendRouteRule(host: sim.targetInput, action: .direct)
                                    },
                                    .item(tr("一键加入「阻断」自定义规则"), systemImage: "hand.raised.slash.fill", isDestructive: true) {
                                        quickAppendRouteRule(host: sim.targetInput, action: .block)
                                    },
                                ]
                            } label: {
                                Label(tr("转为分流规则"), systemImage: "plus.circle")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(Array(sim.traceSteps.enumerated()), id: \.offset) { idx, step in
                                Text("\(idx + 1). \(step)")
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.vertical, 10)
        }
    }

    private var localListeningPortMatrixCard: some View {
        SurfaceGroup(title: "本地代理与抓包端口监听实时自检") {
            ForEach(Array(localPortStatuses.enumerated()), id: \.element.id) { idx, p in
                if idx > 0 { SurfaceDivider(leadingInset: 0) }
                HStack(spacing: 10) {
                    Circle()
                        .fill(p.isListening ? Color.green : Color.secondary.opacity(0.32))
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.serviceTitle)
                            .font(.system(size: 13.5, weight: .medium))
                        Text(p.listenAddress)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        PlatformClipboard.setString(p.listenAddress)
                        store.showBanner(tr("已复制本地代理地址"), tone: .success)
                    } label: {
                        Text(p.isListening ? tr("监听就绪") : tr("未启动"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(p.isListening ? Color.green : .secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(
                                    p.isListening
                                        ? Color.green.opacity(colorScheme == .dark ? 0.16 : 0.10)
                                        : AppTheme.subtleFill(for: colorScheme)
                                )
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var hardwareNICMatrixCard: some View {
        SurfaceGroup(title: "本机物理网卡与虚拟隧道接口矩阵 (getifaddrs)") {
            ForEach(Array(nicRecords.enumerated()), id: \.element.id) { idx, nic in
                if idx > 0 { SurfaceDivider(leadingInset: 0) }
                HStack(spacing: 10) {
                    Circle()
                        .fill(nic.isUpAndRunning ? Color.green : Color.secondary.opacity(0.35))
                        .frame(width: 8, height: 8)

                    Text(nic.name)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .frame(width: 60, alignment: .leading)

                    Text(nic.kindBadge)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 2) {
                        if !nic.ipv4.isEmpty {
                            Text(nic.ipv4)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        if !nic.ipv6.isEmpty {
                            Text(nic.ipv6)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }

    private func runRouteSimulation() {
        isSimulatingRoute = true
        let target = sandboxInput
        let routingSnap = store.routing
        Task {
            simulatedOutcome = await MacRoutingAndInterfaceInspector.simulateRoutingDecision(
                target: target,
                routing: routingSnap
            )
            isSimulatingRoute = false
        }
    }

    // MARK: - Shared Unified Glass Controls (Exact Match to ServersView & MacProConnectDashboardView)

    private func unifiedSearchField(placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !text.wrappedValue.isEmpty {
                Button {
                    text.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                }
        )
    }

    private func unifiedMonospacedInputField(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        onSubmit: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .monospaced))
                .onSubmit { onSubmit?() }
            if !text.wrappedValue.isEmpty {
                Button {
                    text.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                }
        )
    }

    private func glassCommandPill(
        title: String,
        icon: String,
        isPrimary: Bool = false,
        tint: Color = .primary,
        height: CGFloat = 35,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: isPrimary ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 12.5, weight: isPrimary ? .semibold : .medium))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(
                disabled
                    ? Color.secondary.opacity(0.45)
                    : (isPrimary ? Color.white : tint)
            )
            .padding(.horizontal, 13)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                    .fill(
                        isPrimary
                            ? (disabled ? AppTheme.subtleFill(for: colorScheme) : SuperRayBrandPalette.themeBlueLight)
                            : AppTheme.elevatedCardFill(for: colorScheme)
                    )
                    .overlay {
                        if !isPrimary {
                            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                        }
                    }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func glassIconCommandButton(
        icon: String,
        tint: Color = .primary,
        helpText: String = "",
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 35, height: 35)
                .background(
                    RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                        }
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}
#endif
