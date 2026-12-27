#if !os(macOS)
import SwiftUI

// MARK: - Root Tab Entry for iPad & Unfolded Regular-Width Devices

struct MobileNetworkToolboxRootView: View {
    var body: some View {
        NavigationStack {
            MobileNetworkToolboxContent()
                .rootPageTitle("工具箱")
                .inlineNavigationBarIfSupported()
        }
    }
}

// MARK: - Push Subpage Entry for Compact iPhone (From Settings & Routing)

struct MobileNetworkToolboxSubpage: View {
    var body: some View {
        MobileNetworkToolboxContent()
            .subpageHeader(tr("网络诊断工具箱"))
    }
}

// MARK: - Touch-Optimized Apple Liquid Glass Network Diagnostic Suite (iPhone / iPhone Duo / iPad)

struct MobileNetworkToolboxContent: View {
    private enum ToolSection: String, CaseIterable, Identifiable {
        case routeSandbox
        case multiDNS
        case portAndJitter
        case httpBenchmark
        case liveFlows

        var id: String { rawValue }

        var title: String {
            switch self {
            case .routeSandbox: return tr("分流沙盒")
            case .multiDNS: return tr("DNS 对比")
            case .portAndJitter: return tr("端口与抖动")
            case .httpBenchmark: return tr("链路基准")
            case .liveFlows: return tr("实时流")
            }
        }

        var icon: String {
            switch self {
            case .routeSandbox: return "point.topleft.down.curvedto.point.bottomright.up"
            case .multiDNS: return "globe.badge.chevron.backward"
            case .portAndJitter: return "waveform.path.ecg"
            case .httpBenchmark: return "gauge.with.dots.needle.67percent"
            case .liveFlows: return "list.bullet.waveform"
            }
        }
    }

    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedTool: ToolSection = .routeSandbox

    // 1. Route Sandbox & Local NICs
    @State private var sandboxTarget: String = "openai.com"
    @State private var isSimulatingRoute: Bool = false
    @State private var simulatedOutcome: MacSimulatedRouteOutcome?
    @State private var localNICs: [MacLocalNICRecord] = []

    // 2. Multi-Resolver DNS Inspector
    @State private var dnsDomain: String = "www.google.com"
    @State private var dnsRecordType: MacDNSRecordQueryType = .a
    @State private var isQueryingDNS: Bool = false
    @State private var dnsResults: [MacDNSResolverResult] = []

    // 3. Port Scanner & TCP Jitter
    @State private var tcpTargetHost: String = "1.1.1.1"
    @State private var tcpPortsText: String = "80, 443, 8080, 8443"
    @State private var jitterPortText: String = "443"
    @State private var isScanningPorts: Bool = false
    @State private var portResults: [MacPortScanItem] = []
    @State private var isMeasuringJitter: Bool = false
    @State private var jitterSummary: MacTCPJitterSummary?

    // 4. Dual-Path HTTP / Proxy Benchmark
    @State private var benchmarkURL: String = "https://cp.cloudflare.com/generate_204"
    @State private var isRunningBenchmark: Bool = false
    @State private var proxyBenchmarkReport: MacHTTPProbeReport?
    @State private var directBenchmarkReport: MacHTTPProbeReport?

    // 5. Live Xray Flow Sniffer
    @State private var flowMonitor = MacAccessLogStreamMonitor()
    @State private var flowSearchText: String = ""

    var body: some View {
        CenteredPageScroll {
            toolSelectorPillBar

            switch selectedTool {
            case .routeSandbox:
                routeSandboxWorkspace
            case .multiDNS:
                multiDNSWorkspace
            case .portAndJitter:
                portAndJitterWorkspace
            case .httpBenchmark:
                httpBenchmarkWorkspace
            case .liveFlows:
                liveFlowsWorkspace
            }
        }
        .onAppear {
            localNICs = MacRoutingAndInterfaceInspector.enumerateLocalInterfaces()
            if let node = store.selectedNode, node.kind == .outbound, !node.address.isEmpty, node.port > 0 {
                if tcpTargetHost == "1.1.1.1" {
                    tcpTargetHost = node.address
                    jitterPortText = "\(node.port)"
                }
            }
        }
        .onChange(of: selectedTool) { _, next in
            if next == .liveFlows {
                flowMonitor.startMonitoring()
            } else {
                flowMonitor.stopMonitoring()
            }
            if next == .routeSandbox {
                localNICs = MacRoutingAndInterfaceInspector.enumerateLocalInterfaces()
            }
        }
        .onDisappear {
            flowMonitor.stopMonitoring()
        }
    }

    // MARK: - Top Horizontal Tool Pill Switcher

    private var toolSelectorPillBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ToolSection.allCases) { section in
                    let isSelected = selectedTool == section
                    Button {
                        HapticsManager.playLightTap()
                        selectedTool = section
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: section.icon)
                                .font(.system(size: 12.5, weight: .medium))
                            Text(section.title)
                                .font(.system(size: 13.5, weight: .medium))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8.5)
                        .foregroundStyle(
                            isSelected
                                ? Color.white
                                : Color.primary
                        )
                        .background {
                            Capsule(style: .continuous)
                                .fill(
                                    isSelected
                                        ? SuperRayBrandPalette.themeBlueLight
                                        : AppTheme.elevatedCardFill(for: colorScheme)
                                )
                                .overlay {
                                    if !isSelected {
                                        Capsule(style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                                }
                        }
                    }
                    .buttonStyle(.plain)
                    .adaptivePointerHover()
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - 1. Routing Rule Sandbox & Hardware / utun NIC Matrix

    private var routeSandboxWorkspace: some View {
        FoldableDualWingSplit(thresholdWidth: 660, creaseGutter: 24, verticalSpacing: 18) {
            SurfaceGroup(
                title: "分流规则命中模拟器",
                footer: "输入任意目标域名或 IP，实时推演在当前分流模式、GeoIP 国家池与自定义规则下将走代理、直连还是拦截。"
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 9) {
                        TextField(tr("输入域名或 IP，如 openai.com"), text: $sandboxTarget)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .disableAutocapitalizationIfSupported()
                            .autocorrectionDisabled()
                            .onSubmit { runRouteSimulation() }

                        primaryRunButton(
                            title: tr("推演"),
                            isLoading: isSimulatingRoute,
                            disabled: sandboxTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) {
                            runRouteSimulation()
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(["openai.com", "google.com", "github.com", "apple.com", "bilibili.com", "192.168.1.1"], id: \.self) { sample in
                                presetSampleChip(sample) {
                                    sandboxTarget = sample
                                    runRouteSimulation()
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 10)

                if let outcome = simulatedOutcome {
                    SurfaceDivider(leadingInset: 0)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            routeActionBadge(outcome.finalAction)
                            Text(outcome.targetInput)
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                        }

                        Text(outcome.matchedRuleSummary)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)

                        if !outcome.resolvedIPs.isEmpty {
                            Text("DNS IP: \(outcome.resolvedIPs.prefix(3).joined(separator: ", "))")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(Array(outcome.traceSteps.enumerated()), id: \.offset) { idx, step in
                                HStack(alignment: .top, spacing: 7) {
                                    Text("\(idx + 1).")
                                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                    Text(step)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }
                    .padding(.vertical, 10)
                }
            }
        } rightWing: {
            SurfaceGroup(
                title: "本机活跃网络接口与虚拟网卡 (NIC)",
                trailingHeaderText: "\(localNICs.count)"
            ) {
                HStack {
                    Text(tr("实时检视 Wi-Fi、蜂窝数据与 utun 虚拟隧道接口分配状态"))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        HapticsManager.playLightTap()
                        localNICs = MacRoutingAndInterfaceInspector.enumerateLocalInterfaces()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 8)

                ForEach(localNICs) { nic in
                    SurfaceDivider(leadingInset: 0)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(nic.isUpAndRunning ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)

                            Text(nic.name)
                                .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)

                            Text(nic.kindBadge)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(nic.name.hasPrefix("utun") ? SuperRayBrandPalette.themeBlueLight : .secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(
                                        nic.name.hasPrefix("utun")
                                            ? SuperRayBrandPalette.themeBlueLight.opacity(0.14)
                                            : AppTheme.subtleFill(for: colorScheme)
                                    )
                                )

                            Spacer()
                        }

                        if !nic.ipv4.isEmpty {
                            Text("IPv4: \(nic.ipv4)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        if !nic.ipv6.isEmpty {
                            Text("IPv6: \(nic.ipv6)")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 9)
                }
            }
        }
    }

    // MARK: - 2. Multi-Resolver DNS Comparison & Poisoning Verdict

    private var multiDNSWorkspace: some View {
        FoldableDualWingSplit(thresholdWidth: 660, creaseGutter: 24, verticalSpacing: 18) {
            SurfaceGroup(
                title: "多源 DNS 解析与污染对比",
                footer: "并发查询系统 DNS、国内公共 UDP 53 与海外加密 DoH (Cloudflare / Google)，快速定位 DNS 抢答污染或 FakeIP 映射。"
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 9) {
                        TextField(tr("输入待检测域名，如 www.google.com"), text: $dnsDomain)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .disableAutocapitalizationIfSupported()
                            .autocorrectionDisabled()
                            .onSubmit { runDNSInspection() }

                        Picker(tr("记录类型"), selection: $dnsRecordType) {
                            ForEach(MacDNSRecordQueryType.allCases) { q in
                                Text(q.rawValue).tag(q)
                            }
                        }
                        .pickerStyle(.menu)
                        .fixedSize()

                        primaryRunButton(
                            title: tr("查询"),
                            isLoading: isQueryingDNS,
                            disabled: dnsDomain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) {
                            runDNSInspection()
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(["www.google.com", "api.openai.com", "github.com", "x.com", "www.apple.com"], id: \.self) { sample in
                                presetSampleChip(sample) {
                                    dnsDomain = sample
                                    runDNSInspection()
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 10)

                if !dnsResults.isEmpty {
                    let verdict = MacMultiDNSInspector.evaluateConsistencySummary(dnsResults)
                    SurfaceDivider(leadingInset: 0)
                    HStack(spacing: 9) {
                        Image(systemName: verdict.isWarning ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                            .foregroundStyle(verdict.isWarning ? Color.orange : Color.green)
                            .font(.system(size: 15, weight: .semibold))
                        Text(verdict.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.vertical, 10)
                }
            }
        } rightWing: {
            if !dnsResults.isEmpty {
                SurfaceGroup(title: "各解析源响应详情") {
                    ForEach(Array(dnsResults.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                Text(item.resolverName)
                                    .font(AppTheme.rowTitleMediumFont)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(item.protocolBadge)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))

                                Spacer()

                                if item.latencyMs > 0 {
                                    Text("\(item.latencyMs) ms")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(item.latencyMs < 100 ? Color.green : .secondary)
                                }
                            }

                            if !item.records.isEmpty {
                                FlowRecordChipsView(records: item.records, poisoned: item.suspectedPoisoned) { tappedIP in
                                    PlatformClipboard.setString(tappedIP)
                                    store.showBanner(trFormat("已复制解析记录：%@", tappedIP), tone: .success)
                                }
                            } else if let err = item.errorText {
                                Text(err)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 10)
                    }
                }
            }
        }
    }

    // MARK: - 3. Multi-Port TCP Scanner & Handshake Jitter Analyzer

    private var portAndJitterWorkspace: some View {
        FoldableDualWingSplit(thresholdWidth: 660, creaseGutter: 24, verticalSpacing: 18) {
            SurfaceGroup(
                title: "TCP 端口连通性与握手抖动",
                footer: "使用纯 BSD 非阻塞套接字测试目标服务器多端口开放状态及连续 8 次 TCP 握手延迟抖动与丢包率。"
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        TextField(tr("目标主机或 IP"), text: $tcpTargetHost)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .disableAutocapitalizationIfSupported()
                            .autocorrectionDisabled()

                        if let sel = store.selectedNode, sel.kind == .outbound, !sel.address.isEmpty {
                            Button {
                                HapticsManager.playLightTap()
                                tcpTargetHost = sel.address
                                if sel.port > 0 {
                                    jitterPortText = "\(sel.port)"
                                    if !tcpPortsText.contains("\(sel.port)") {
                                        tcpPortsText = "80, 443, \(sel.port)"
                                    }
                                }
                            } label: {
                                Text(tr("填入当前节点"))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 8) {
                        TextField("22, 80, 443, 8443", text: $tcpPortsText)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .disableAutocapitalizationIfSupported()

                        primaryRunButton(
                            title: tr("扫描端口"),
                            isLoading: isScanningPorts,
                            disabled: tcpTargetHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) {
                            runPortScan()
                        }
                    }

                    SurfaceDivider(leadingInset: 0)

                    HStack(spacing: 8) {
                        Text(tr("抖动测试端口"))
                            .font(AppTheme.rowTitleFont)

                        TextField("443", text: $jitterPortText)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .multilineTextAlignment(.center)
                            .applyKeyboardKind(.number)
                            .frame(width: 74)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )

                        Spacer()

                        primaryRunButton(
                            title: tr("测抖动 (8次)"),
                            isLoading: isMeasuringJitter,
                            disabled: tcpTargetHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) {
                            runJitterTest()
                        }
                    }
                }
                .padding(.vertical, 10)
            }
        } rightWing: {
            if let jitter = jitterSummary {
                SurfaceGroup(title: "TCP 握手延迟与抖动分布") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            metricMiniBox(label: tr("最低"), value: jitter.minMs.map { "\($0)ms" } ?? "—")
                            metricMiniBox(label: tr("平均"), value: jitter.avgMs.map { "\($0)ms" } ?? "—")
                            metricMiniBox(label: tr("抖动"), value: jitter.jitterMs.map { "±\($0)ms" } ?? "—")
                            metricMiniBox(
                                label: tr("丢包率"),
                                value: "\(jitter.packetLossPercent)%",
                                highlightRed: jitter.packetLossPercent > 0
                            )
                        }

                        let maxSample = max(1, jitter.samplesMs.compactMap { $0 }.max() ?? 100)
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(Array(jitter.samplesMs.enumerated()), id: \.offset) { idx, ms in
                                VStack(spacing: 4) {
                                    Text(ms.map { "\($0)" } ?? "×")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(ms == nil ? Color.red : .secondary)

                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(
                                            ms == nil
                                                ? Color.red.opacity(0.45)
                                                : SuperRayBrandPalette.themeBlueLight
                                        )
                                        .frame(
                                            height: ms == nil
                                                ? 14
                                                : max(12, 54 * CGFloat(ms!) / CGFloat(maxSample))
                                        )

                                    Text("#\(idx + 1)")
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .padding(.vertical, 10)
                }
            }

            if !portResults.isEmpty {
                SurfaceGroup(title: "端口扫描结果") {
                    ForEach(Array(portResults.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        HStack {
                            Circle()
                                .fill(item.isOpen ? Color.green : Color.red.opacity(0.75))
                                .frame(width: 7.5, height: 7.5)
                            Text("TCP \(item.port)")
                                .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            Text(item.serviceHint)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if let ms = item.rttMs {
                                Text("\(tr("开放")) · \(ms) ms")
                                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.green)
                            } else {
                                Text(tr("未响应 / 关闭"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 9)
                    }
                }
            }
        }
    }

    // MARK: - 4. Dual-Path HTTP / Proxy Transaction & Throughput Benchmark

    private var httpBenchmarkWorkspace: some View {
        FoldableDualWingSplit(thresholdWidth: 660, creaseGutter: 24, verticalSpacing: 18) {
            SurfaceGroup(
                title: "代理 vs 直连双链路基准剖析",
                footer: "精确拆解 DNS 解析、TCP 握手、TLS 协商、首字节响应 (TTFB) 及下行吞吐速率。"
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 8) {
                        TextField("https://...", text: $benchmarkURL)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .disableAutocapitalizationIfSupported()
                            .autocorrectionDisabled()

                        primaryRunButton(
                            title: tr("开始对比"),
                            isLoading: isRunningBenchmark,
                            disabled: benchmarkURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) {
                            runHTTPBenchmark()
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            presetSampleChip("Cloudflare 204") {
                                benchmarkURL = "https://cp.cloudflare.com/generate_204"
                            }
                            presetSampleChip("Google 204") {
                                benchmarkURL = "https://www.gstatic.com/generate_204"
                            }
                            presetSampleChip("Cloudflare 1MB 吞吐") {
                                benchmarkURL = "https://speed.cloudflare.com/__down?bytes=1000000"
                            }
                            presetSampleChip("Apple 连通性") {
                                benchmarkURL = "https://captive.apple.com/hotspot-detect.html"
                            }
                        }
                    }
                }
                .padding(.vertical, 10)
            }
        } rightWing: {
            if let proxyRep = proxyBenchmarkReport {
                httpProbeReportCard(proxyRep)
            }
            if let directRep = directBenchmarkReport {
                httpProbeReportCard(directRep)
            }
        }
    }

    private func httpProbeReportCard(_ rep: MacHTTPProbeReport) -> some View {
        SurfaceGroup(title: rep.pathLabel) {
            VStack(alignment: .leading, spacing: 10) {
                if let err = rep.errorText {
                    HStack(spacing: 8) {
                        Image(systemName: "xmark.octagon.fill")
                            .foregroundStyle(Color.red)
                        Text(err)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    HStack(spacing: 8) {
                        if let code = rep.statusCode {
                            Text("HTTP \(code)")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(code < 400 ? Color.green : Color.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill((code < 400 ? Color.green : Color.orange).opacity(0.14)))
                        }
                        Text(rep.protocolName)
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let mbps = rep.throughputMbps {
                            Text(String(format: "%.1f Mbps", mbps))
                                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        } else {
                            Text("\(rep.totalMs) ms")
                                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.primary)
                        }
                    }

                    HStack(spacing: 8) {
                        metricMiniBox(label: "DNS", value: rep.dnsMs.map { "\($0)ms" } ?? "—")
                        metricMiniBox(label: "TCP", value: rep.tcpConnectMs.map { "\($0)ms" } ?? "—")
                        metricMiniBox(label: "TLS", value: rep.tlsHandshakeMs.map { "\($0)ms" } ?? "—")
                        metricMiniBox(label: "TTFB", value: rep.ttfbMs.map { "\($0)ms" } ?? "\(rep.totalMs)ms")
                    }

                    Text("\(rep.remoteEndpoint) · \(rep.serverHeaderSummary)")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 10)
        }
    }

    // MARK: - 5. Live Xray Flow Sniffer

    private var liveFlowsWorkspace: some View {
        let filtered = flowMonitor.items.filter { item in
            let q = flowSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return true }
            return item.targetHost.lowercased().contains(q) || item.outboundTag.lowercased().contains(q)
        }

        return VStack(spacing: 16) {
            SurfaceGroup(title: "实时分流命中监控") {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        metricMiniBox(label: tr("总连接"), value: "\(flowMonitor.totalCapturedCount)")
                        metricMiniBox(label: tr("代理"), value: "\(flowMonitor.proxyHitCount)")
                        metricMiniBox(label: tr("直连"), value: "\(flowMonitor.directHitCount)")
                        metricMiniBox(label: tr("拦截"), value: "\(flowMonitor.blockHitCount)")
                    }

                    HStack(spacing: 8) {
                        TextField(tr("过滤目标域名或出站标签…"), text: $flowSearchText)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .disableAutocapitalizationIfSupported()

                        Button {
                            flowMonitor.isPaused.toggle()
                        } label: {
                            Image(systemName: flowMonitor.isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                        }
                        .buttonStyle(.plain)

                        Button {
                            flowMonitor.clear()
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 10)
            }

            SurfaceGroup(title: "最近连接流记录", trailingHeaderText: "\(filtered.count)") {
                if filtered.isEmpty {
                    Text(
                        store.connectionStatus == .connected
                            ? tr("正在等待新的网络请求命中日志…")
                            : tr("开启代理连接并启用运行日志后，此处将实时滚动展示每一条请求的代理/直连走向。")
                    )
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 18)
                } else {
                    ForEach(Array(filtered.prefix(60).enumerated()), id: \.element.id) { idx, flow in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        HStack(spacing: 9) {
                            flowDispositionPill(flow.disposition)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(flow.targetHost):\(flow.targetPort)")
                                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text("\(flow.timestampText) · \(flow.transportProto.uppercased()) · \(flow.outboundTag)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 7.5)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func runRouteSimulation() {
        let target = sandboxTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, !isSimulatingRoute else { return }
        isSimulatingRoute = true
        let routingSnap = store.routing
        Task {
            let result = await MacRoutingAndInterfaceInspector.simulateRoutingDecision(
                target: target,
                routing: routingSnap
            )
            simulatedOutcome = result
            localNICs = MacRoutingAndInterfaceInspector.enumerateLocalInterfaces()
            isSimulatingRoute = false
        }
    }

    private func runDNSInspection() {
        let domain = dnsDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !domain.isEmpty, !isQueryingDNS else { return }
        isQueryingDNS = true
        let qType = dnsRecordType
        let httpPort = store.connectionStatus == .connected ? store.activeLocalHttpPort : nil
        Task {
            dnsResults = await MacMultiDNSInspector.inspectDomain(
                domain,
                recordType: qType,
                localHttpProxyPort: httpPort
            )
            isQueryingDNS = false
        }
    }

    private func runPortScan() {
        let host = tcpTargetHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, !isScanningPorts else { return }
        let ports = tcpPortsText
            .components(separatedBy: CharacterSet(charactersIn: ",; "))
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .filter { (1...65535).contains($0) }
        guard !ports.isEmpty else { return }
        isScanningPorts = true
        Task {
            portResults = await MacPortAndRouteDiagnosticService.scanPorts(host: host, ports: ports)
            isScanningPorts = false
        }
    }

    private func runJitterTest() {
        let host = tcpTargetHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = Int(jitterPortText.trimmingCharacters(in: .whitespaces)) ?? 443
        guard !host.isEmpty, (1...65535).contains(port), !isMeasuringJitter else { return }
        isMeasuringJitter = true
        Task {
            jitterSummary = await MacPortAndRouteDiagnosticService.measureTCPJitter(host: host, port: port, count: 8)
            isMeasuringJitter = false
        }
    }

    private func runHTTPBenchmark() {
        let url = benchmarkURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty, !isRunningBenchmark else { return }
        isRunningBenchmark = true
        let connected = store.connectionStatus == .connected
        let usesUtun = store.activeSessionUsedKernelUtun || (!store.usesInProcessProxyRuntime && connected && store.tunnel.workMode == .vpnTUN)
        let hPort = store.activeLocalHttpPort
        Task {
            async let proxyTask = MacHTTPBenchmarkInspector.runProbe(
                urlString: url,
                useProxy: true,
                isTunnelConnected: connected,
                usesKernelUtun: usesUtun,
                localHttpProxyPort: hPort
            )
            async let directTask = MacHTTPBenchmarkInspector.runProbe(
                urlString: url,
                useProxy: false,
                isTunnelConnected: connected,
                usesKernelUtun: usesUtun,
                localHttpProxyPort: hPort
            )
            proxyBenchmarkReport = await proxyTask
            directBenchmarkReport = await directTask
            isRunningBenchmark = false
        }
    }

    // MARK: - Shared Subviews

    private func primaryRunButton(
        title: String,
        isLoading: Bool,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.playLightTap()
            action()
        } label: {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white)
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle((disabled || isLoading) ? Color.secondary : Color.white)
            .padding(.horizontal, 14)
            .frame(height: 35)
            .background(
                Capsule(style: .continuous)
                    .fill((disabled || isLoading) ? AppTheme.subtleFill(for: colorScheme) : SuperRayBrandPalette.themeBlueLight)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled || isLoading)
        .adaptivePointerHover()
    }

    private func presetSampleChip(_ label: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.playLightTap()
            action()
        } label: {
            Text(tr(label))
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )
        }
        .buttonStyle(.plain)
        .adaptivePointerHover()
    }

    private func metricMiniBox(label: String, value: String, highlightRed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                .foregroundStyle(highlightRed ? Color.red : .primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        )
    }

    private func routeActionBadge(_ action: RouteAction) -> some View {
        let tint: Color = {
            switch action {
            case .proxy: return SuperRayBrandPalette.themeBlueLight
            case .direct: return .green
            case .block: return .red
            }
        }()
        return Text(action.title)
            .font(.system(size: 11.5, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(tint.opacity(0.14)))
    }

    private func flowDispositionPill(_ disp: CapturedXrayFlowItem.RouteDisposition) -> some View {
        let (label, tint): (String, Color) = {
            switch disp {
            case .proxy: return ("PROXY", SuperRayBrandPalette.themeBlueLight)
            case .direct: return ("DIRECT", .green)
            case .block: return ("BLOCK", .red)
            case .dns: return ("DNS", .purple)
            case .other: return ("FLOW", .secondary)
            }
        }()
        return Text(label)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(tint.opacity(0.14)))
    }
}

private struct FlowRecordChipsView: View {
    let records: [String]
    let poisoned: Bool
    let onTap: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(records, id: \.self) { rec in
                    Button {
                        onTap(rec)
                    } label: {
                        HStack(spacing: 4) {
                            Text(rec)
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 9.5))
                        }
                        .foregroundStyle(poisoned ? Color.orange : .primary)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(
                                poisoned
                                    ? Color.orange.opacity(0.14)
                                    : AppTheme.subtleFill(for: colorScheme)
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
#endif
