#if os(macOS)
import SwiftUI

// MARK: - macOS Dedicated Widescreen Professional Data Dashboard & Command Console
// Multi-dimensional live Xray telemetry (Outbound Proxy/Direct/Block split ratio, Inbound SOCKS5/HTTP/LAN breakdown,
// Go runtime Heap/Sys/GC metrics, hover-crosshair waveform inspector, developer CLI snippet menu, and 1-click Kernel Tuning & Toolbox access).

struct MacProConnectDashboardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var onNavigateToServers: () -> Void
    var onNavigateToRouting: () -> Void
    var onNavigateToSettings: () -> Void
    var onNavigateToToolbox: () -> Void = {}

    enum WaveformChannelMode: String, CaseIterable, Identifiable {
        case totalDownUp
        case proxyVsDirect

        var id: String { rawValue }

        var title: String {
            switch self {
            case .totalDownUp: return tr("总吞吐 (↓/↑)")
            case .proxyVsDirect: return tr("分流对比 (代理/直连)")
            }
        }
    }

    @State private var waveformMode: WaveformChannelMode = .totalDownUp
    @State private var showingServerPicker = false
    @State private var showingAddSubscription = false
    @State private var showingQRScanner = false
    @State private var macQRScanFallbackState: QRScannerSheet.MacScreenQRScanOutcomeState?
    @State private var showingRegionConfirmPrompt = false
    @State private var showingCreateLoadBalancer = false
    @State private var showingCreateManualNode = false
    @State private var showingKernelTuningSheet = false
    @State private var showingPerAppPickerSheet = false

    private var isConnected: Bool { store.connectionStatus == .connected }
    private var isFailed: Bool { store.connectionStatus == .failed }
    private var isTestingSelectedNode: Bool {
        if store.isPinging {
            if let sel = store.selectedNode {
                return store.pingingNodeIDs.contains(sel.id) || store.isPinging
            }
            return true
        }
        return false
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                topDesktopCommandBar

                HStack(alignment: .top, spacing: 18) {
                    // Left Stage: Central Crystal Glass Block + Status + Server & Speed-Test Bar + Node Pool Health
                    leftOrbCommandColumn
                        .frame(width: 316)

                    // Right Stage: Multi-Dimensional Telemetry Cockpit + Cycle Traffic Quota + Ports/IP + Routing/Kernel + Quick Node Matrix
                    VStack(alignment: .leading, spacing: 16) {
                        liveThroughputWaveformCard

                        activeCycleTrafficQuotaCard

                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 16) {
                                localProxyAndPublicIPCard
                                    .frame(minWidth: 275, maxWidth: .infinity)
                                routingAndEngineQuickControlCard
                                    .frame(minWidth: 275, maxWidth: .infinity)
                            }

                            VStack(alignment: .leading, spacing: 16) {
                                localProxyAndPublicIPCard
                                routingAndEngineQuickControlCard
                            }
                        }

                        quickNodeMatrixCard
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 2)
            .padding(.bottom, 24)
            .frame(maxWidth: 1320)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showingServerPicker) {
            ServerPickerSheet()
                .environment(store)
        }
        .sheet(isPresented: $showingAddSubscription) {
            SubscriptionSheet()
                .environment(store)
        }
        .sheet(isPresented: $showingQRScanner) {
            QRScannerSheet(
                autoScanMacScreenOnAppear: macQRScanFallbackState == nil,
                initialMacOutcome: macQRScanFallbackState
            ) { code in
                Task {
                    await store.importScannedQRText(code)
                }
            }
            .environment(store)
        }
        .sheet(isPresented: $showingRegionConfirmPrompt) {
            RegionConfirmBeforeConnectSheet {
                Task { await store.connect() }
            }
            .environment(store)
        }
        .sheet(isPresented: $showingCreateLoadBalancer) {
            LoadBalancerEditorSheet(existingNode: nil)
                .environment(store)
        }
        .sheet(isPresented: $showingCreateManualNode) {
            ServerDetailSheet(existingNode: nil)
                .environment(store)
        }
        .sheet(isPresented: $showingKernelTuningSheet) {
            MacProKernelTuningView(isPresentedAsSheet: true)
                .environment(store)
        }
        .sheet(isPresented: $showingPerAppPickerSheet) {
            MacApplicationMultiPickerSheet(
                existingApps: store.routing.macPerAppVPN.selectedApps
            ) { updatedApps in
                store.routing.macPerAppVPN.selectedApps = updatedApps
                if !updatedApps.isEmpty && !store.routing.macPerAppVPN.isEnabled {
                    store.routing.macPerAppVPN.isEnabled = true
                }
                store.savePersistedState()
                if store.connectionStatus == .connected {
                    Task { await store.reapplyRoutingChanges() }
                }
            }
        }
    }

    // MARK: - Active Cycle / Pool Traffic Quota & Billing Card

    private var activeCycleTrafficQuotaCard: some View {
        let snap = store.activeTrafficSnapshotForCurrentSelection()

        return SurfaceGroup(
            contentPadding: EdgeInsets(top: 13, leading: 16, bottom: 13, trailing: 16)
        ) {
            HStack(alignment: .center, spacing: 14) {
                TrafficPlanProgressTile(snapshot: snap, compact: true)

                Button {
                    store.triggerMacManageTrafficPlans(preselectedNodeID: nil)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chart.pie")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(tr("套餐设置"))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Top In-Page Command Header

    private var topDesktopCommandBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                routingModeSegmentedBar
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 10)
                quickOperationsStrip
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    routingModeSegmentedBar
                    Spacer(minLength: 0)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    quickOperationsStrip
                }
            }
        }
    }

    private var routingModeSegmentedBar: some View {
        HStack(spacing: 4) {
            ForEach(RoutingMode.allCases) { mode in
                let active = store.routing.mode == mode
                Button {
                    changeRoutingMode(mode)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbolName)
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 15)
                        Text(mode.title)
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

    private var quickOperationsStrip: some View {
        HStack(spacing: 8) {
            desktopActionPill(title: tr("手动创建"), icon: "square.and.pencil") {
                showingCreateManualNode = true
            }

            desktopActionPill(title: tr("剪贴板导入"), icon: "doc.on.clipboard") {
                Task { await store.importFromClipboard() }
            }

            desktopActionPill(title: tr("抓包与工具箱"), icon: "cube") {
                onNavigateToToolbox()
            }

            desktopActionPill(title: tr("网络调优"), icon: "slider.horizontal.3") {
                showingKernelTuningSheet = true
            }

            Button {
                if store.isPinging {
                    store.cancelPing()
                } else {
                    store.pingNodes(store.nodes)
                }
            } label: {
                HStack(spacing: 6) {
                    SpeedTestIconView(
                        size: 19,
                        isTesting: store.isPinging,
                        isDisabled: store.nodes.isEmpty
                    )
                    Text(store.isPinging ? tr("停止测速") : tr("全量测速"))
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(store.nodes.isEmpty ? .tertiary : .primary)
                .padding(.horizontal, 12)
                .frame(height: 35)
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
            .disabled(store.nodes.isEmpty)

            Button {
                triggerMacDirectScreenScan()
            } label: {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.primary)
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
            .help(tr("扫描屏幕二维码"))
        }
    }

    private func triggerMacDirectScreenScan() {
        Task {
            let outcome = await MacScreenQRScanner.scanAllScreens()
            switch outcome {
            case let .found(payloads):
                HapticsManager.playLightTap()
                await store.importScannedQRText(payloads.joined(separator: "\n"))
            case .permissionRequired:
                macQRScanFallbackState = .permissionRequired
                showingQRScanner = true
            case .noQRCodeOnScreen:
                macQRScanFallbackState = .noQRCodeFound
                showingQRScanner = true
            }
        }
    }

    private func desktopActionPill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .medium))
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(.primary)
            .padding(.horizontal, 11.5)
            .frame(height: 35)
            .background {
                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Left Hero Stage Column + Node Latency Health Mini Summary

    private var leftOrbCommandColumn: some View {
        let testedLatencies = store.nodes.filter { $0.kind != .loadBalancer }.compactMap(\.latencyMs)
        let minLatency = testedLatencies.min()
        let avgLatency = testedLatencies.isEmpty ? nil : (testedLatencies.reduce(0, +) / testedLatencies.count)

        return VStack(spacing: 15) {
            SuperRayWordmarkView(status: store.connectionStatus, height: 28)

            SculpturalLiquidOrb(
                status: store.connectionStatus,
                failureSequence: store.connectionFailureSequence,
                diameter: 154
            ) {
                handlePrimaryAction()
            }

            VStack(spacing: 6) {
                GeminiStatusTitleView(
                    status: store.connectionStatus,
                    font: .system(size: 20, weight: .semibold)
                )
                .frame(height: 26)

                Group {
                    if isConnected, let start = store.connectedAt {
                        Text(start, style: .timer)
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .contentTransition(.numericText())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(store.routing.liveSummary)
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                }
                .frame(height: 34, alignment: .top)
            }

            SurfaceDivider(leadingInset: 0)

            // Server Selector + Enlarged Right-Side Speed Test Button
            HStack(spacing: 8) {
                Button {
                    if store.nodes.isEmpty {
                        onNavigateToServers()
                    } else {
                        showingServerPicker = true
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(AppTheme.statusColor(for: store.connectionStatus))
                            .frame(width: 7.5, height: 7.5)

                        Text(store.selectedNode?.name ?? tr("添加或选择服务器…"))
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if let ms = store.selectedNode?.latencyMs {
                            Text("\(ms) ms")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .contentTransition(.numericText())
                                .animation(.snappy, value: ms)
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 45)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                    )
                    .overlay {
                        GeminiTravellingRimShimmer(
                            isActive: store.connectionStatus == .connecting || isTestingSelectedNode,
                            cornerRadius: 13,
                            isCapsule: false
                        )
                    }
                }
                .buttonStyle(.plain)

                Button {
                    if isTestingSelectedNode {
                        store.cancelPing()
                    } else {
                        store.pingSelectedNodeQuick()
                    }
                } label: {
                    SpeedTestIconView(
                        size: 27,
                        isTesting: isTestingSelectedNode,
                        isDisabled: store.selectedNode == nil && !isTestingSelectedNode
                    )
                    .frame(width: 45, height: 45)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.14 : 0.08))
                    )
                    .overlay {
                        GeminiTravellingRimShimmer(
                            isActive: isTestingSelectedNode,
                            cornerRadius: 13,
                            isCapsule: false
                        )
                    }
                }
                .buttonStyle(.plain)
                .disabled(store.selectedNode == nil && !isTestingSelectedNode)
                .help(tr("测试当前节点延迟（Google URL / TCP Ping）"))
            }

            // Node Pool Health Strip (Min / Avg Latency & Active Engine Mode)
            HStack(spacing: 0) {
                miniStageStat(
                    title: tr("最快延迟"),
                    value: minLatency.map { "\($0) ms" } ?? "—"
                )
                Divider().frame(height: 22)
                miniStageStat(
                    title: tr("平均延迟"),
                    value: avgLatency.map { "\($0) ms" } ?? "—"
                )
                Divider().frame(height: 22)
                miniStageStat(
                    title: tr("工作模式"),
                    value: (store.activeSessionUsedKernelUtun || (!isConnected && store.tunnel.workMode == .vpnTUN))
                        ? tr("虚拟网卡")
                        : (store.preferences.macConfigureSystemProxy ? tr("系统代理") : tr("本地端口"))
                )
            }
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            )
        }
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 20, leading: 18, bottom: 16, trailing: 18))
        .background {
            RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                .fill(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.78 : 0.90))
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                }
        }
    }

    private func miniStageStat(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Right Card 1: Multi-Dimensional Real-Time Telemetry & Interactive Hover Waveform Cockpit

    private var liveThroughputWaveformCard: some View {
        let activeSamples = store.throughputHistory
        let nonZeroDown = activeSamples.map(\.downlinkBps).filter { $0 > 0 }
        let nonZeroUp = activeSamples.map(\.uplinkBps).filter { $0 > 0 }
        let avgDown = nonZeroDown.isEmpty ? 0 : (nonZeroDown.reduce(0, +) / Int64(nonZeroDown.count))
        let avgUp = nonZeroUp.isEmpty ? 0 : (nonZeroUp.reduce(0, +) / Int64(nonZeroUp.count))

        let proxyBytes = store.telemetry.totalProxyBytes
        let directBytes = store.telemetry.totalDirectBytes
        let blockedBytes = store.telemetry.blockedUplinkBytes
        let totalOutBytes = max(1, proxyBytes + directBytes + blockedBytes)
        let hasOutboundTraffic = (proxyBytes + directBytes + blockedBytes) > 0
        let proxyRatio = hasOutboundTraffic ? Double(proxyBytes) / Double(totalOutBytes) : 0
        let directRatio = hasOutboundTraffic ? Double(directBytes) / Double(totalOutBytes) : 0

        let mDown = (
            label: tr("实时下行"),
            value: TrafficFormatter.formatSpeed(isConnected ? store.telemetry.downlinkRateBytesPerSec : 0),
            sub: "\(tr("均")) \(TrafficFormatter.formatSpeed(avgDown)) · \(TrafficFormatter.formatBytes(store.telemetry.downlinkBytes))",
            tint: SuperRayBrandPalette.themeBlueLight
        )
        let mUp = (
            label: tr("实时上行"),
            value: TrafficFormatter.formatSpeed(isConnected ? store.telemetry.uplinkRateBytesPerSec : 0),
            sub: "\(tr("均")) \(TrafficFormatter.formatSpeed(avgUp)) · \(TrafficFormatter.formatBytes(store.telemetry.uplinkBytes))",
            tint: Color.purple
        )
        let mPeak = (
            label: tr("峰值吞吐"),
            value: TrafficFormatter.formatSpeed(store.peakDownlinkRateBps),
            sub: "↑ \(TrafficFormatter.formatSpeed(store.peakUplinkRateBps)) · \(store.preferences.macPro.telemetryIntervalMs)ms",
            tint: Color.cyan
        )
        let mProxy = (
            label: tr("代理分流 (Proxy)"),
            value: TrafficFormatter.formatBytes(proxyBytes),
            sub: hasOutboundTraffic
                ? String(format: "↓ %@ · %.0f%%", TrafficFormatter.formatSpeed(store.telemetry.proxyDownlinkRateBps), proxyRatio * 100)
                : "↓ \(TrafficFormatter.formatSpeed(0))",
            tint: SuperRayBrandPalette.geminiIndigo
        )
        let mDirect = (
            label: tr("直连分流 (Direct)"),
            value: TrafficFormatter.formatBytes(directBytes),
            sub: blockedBytes > 0
                ? "\(tr("已拦截")) \(TrafficFormatter.formatBytes(blockedBytes))"
                : (hasOutboundTraffic ? String(format: "↓ %@ · %.0f%%", TrafficFormatter.formatSpeed(store.telemetry.directDownlinkRateBps), directRatio * 100) : tr("本地直通流量")),
            tint: Color.teal
        )
        let mCore = (
            label: tr("运行内存占用"),
            value: store.telemetry.coreHeapAllocBytes > 0
                ? TrafficFormatter.formatBytes(store.telemetry.coreHeapAllocBytes)
                : "v\(SuperRayConstants.appVersion)",
            sub: store.telemetry.coreSysMemoryBytes > 0
                ? "Sys \(TrafficFormatter.formatBytes(store.telemetry.coreSysMemoryBytes)) · GC \(store.telemetry.coreGCCycles)"
                : "\(tr("总计")) \(TrafficFormatter.formatBytes(store.telemetry.downlinkBytes + store.telemetry.uplinkBytes))",
            tint: Color.orange
        )

        return SurfaceGroup(
            contentPadding: EdgeInsets(top: 14, leading: 18, bottom: 16, trailing: 18)
        ) {
            VStack(alignment: .leading, spacing: 14) {
                // Custom Pro Dashboard Header with Channel Switcher & Live Sampling Indicator
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isConnected ? Color.green : Color.secondary.opacity(0.45))
                            .frame(width: 7, height: 7)
                        Text(tr("专业多维吞吐与分流遥测看板"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 3) {
                        ForEach(WaveformChannelMode.allCases) { mode in
                            let selected = waveformMode == mode
                            Button {
                                waveformMode = mode
                            } label: {
                                Text(mode.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(selected ? .primary : .secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background {
                                        if selected {
                                            Capsule()
                                                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                                .overlay {
                                                    Capsule()
                                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                                }
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2.5)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                }

                // 6-Metric Responsive Grid (3x2 or 6x1 depending on desktop window width)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        telemetryMetricBlock(mDown).frame(minWidth: 118)
                        telemetryMetricBlock(mUp).frame(minWidth: 118)
                        telemetryMetricBlock(mPeak).frame(minWidth: 118)
                        telemetryMetricBlock(mProxy).frame(minWidth: 118)
                        telemetryMetricBlock(mDirect).frame(minWidth: 118)
                        telemetryMetricBlock(mCore).frame(minWidth: 118)
                    }

                    VStack(spacing: 12) {
                        HStack(alignment: .top, spacing: 14) {
                            telemetryMetricBlock(mDown)
                            telemetryMetricBlock(mUp)
                            telemetryMetricBlock(mPeak)
                        }
                        HStack(alignment: .top, spacing: 14) {
                            telemetryMetricBlock(mProxy)
                            telemetryMetricBlock(mDirect)
                            telemetryMetricBlock(mCore)
                        }
                    }
                }

                // Interactive Hover-Crosshair Waveform Chart
                ProInteractiveThroughputChart(
                    samples: store.throughputHistory,
                    mode: waveformMode,
                    sampleIntervalMs: store.preferences.macPro.telemetryIntervalMs
                )
                .frame(height: 112)

                // Outbound Split-Routing Ratio Bar & Inbound Channel Breakdown Strip
                splitRoutingAndInboundDistributionStrip(
                    proxyBytes: proxyBytes,
                    directBytes: directBytes,
                    blockedBytes: blockedBytes,
                    hasOutboundTraffic: hasOutboundTraffic
                )
            }
        }
    }

    private func splitRoutingAndInboundDistributionStrip(
        proxyBytes: Int64,
        directBytes: Int64,
        blockedBytes: Int64,
        hasOutboundTraffic: Bool
    ) -> some View {
        let total = max(1, proxyBytes + directBytes + blockedBytes)
        let pFrac = hasOutboundTraffic ? CGFloat(proxyBytes) / CGFloat(total) : 0.5
        let dFrac = hasOutboundTraffic ? CGFloat(directBytes) / CGFloat(total) : 0.5
        let bFrac = hasOutboundTraffic ? CGFloat(blockedBytes) / CGFloat(total) : 0.0

        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let w = max(10, geo.size.width)
                HStack(spacing: 2) {
                    if hasOutboundTraffic {
                        if pFrac > 0.005 {
                            Capsule()
                                .fill(SuperRayBrandPalette.themeBlueLight)
                                .frame(width: max(6, w * pFrac))
                        }
                        if dFrac > 0.005 {
                            Capsule()
                                .fill(Color.teal)
                                .frame(width: max(6, w * dFrac))
                        }
                        if bFrac > 0.002 {
                            Capsule()
                                .fill(SuperRayBrandPalette.failureCrimson)
                                .frame(width: max(5, w * bFrac))
                        }
                    } else {
                        Capsule()
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 6)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    channelMicroTag(
                        dot: SuperRayBrandPalette.themeBlueLight,
                        text: "\(tr("代理")) \(TrafficFormatter.formatBytes(proxyBytes))"
                    )
                    channelMicroTag(
                        dot: Color.teal,
                        text: "\(tr("直连")) \(TrafficFormatter.formatBytes(directBytes))"
                    )
                    if blockedBytes > 0 {
                        channelMicroTag(
                            dot: SuperRayBrandPalette.failureCrimson,
                            text: "\(tr("阻断")) \(TrafficFormatter.formatBytes(blockedBytes))"
                        )
                    }
                    Spacer(minLength: 8)
                    Text("SOCKS/TUN \(TrafficFormatter.formatBytes(store.telemetry.socksInboundBytes)) · HTTP \(TrafficFormatter.formatBytes(store.telemetry.httpInboundBytes))\(store.routing.enableLanShare ? " · LAN \(TrafficFormatter.formatBytes(store.telemetry.lanInboundBytes))" : "")")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        channelMicroTag(
                            dot: SuperRayBrandPalette.themeBlueLight,
                            text: "\(tr("代理")) \(TrafficFormatter.formatBytes(proxyBytes))"
                        )
                        channelMicroTag(
                            dot: Color.teal,
                            text: "\(tr("直连")) \(TrafficFormatter.formatBytes(directBytes))"
                        )
                    }
                    Text("SOCKS/TUN \(TrafficFormatter.formatBytes(store.telemetry.socksInboundBytes)) · HTTP \(TrafficFormatter.formatBytes(store.telemetry.httpInboundBytes))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if !store.telemetry.balancerMemberBytes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text(tr("均衡成员分布："))
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                        ForEach(store.telemetry.balancerMemberBytes.keys.sorted(), id: \.self) { key in
                            let val = store.telemetry.balancerMemberBytes[key] ?? 0
                            Text("\(key): \(TrafficFormatter.formatBytes(val))")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                        }
                    }
                }
            }
        }
    }

    private func channelMicroTag(dot: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dot)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func telemetryMetricBlock(_ item: (label: String, value: String, sub: String, tint: Color)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle()
                    .fill(item.tint)
                    .frame(width: 6, height: 6)
                Text(item.label)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(item.value)
                .font(.system(size: 17.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Text(item.sub)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Right Card 2: Local Proxy Ports, Developer CLI Copy Menu & Dual Public/Exit IP Comparison

    private var localProxyAndPublicIPCard: some View {
        @Bindable var bindableStore = store
        let socksPort = store.activeLocalSocksPort ?? store.preferences.macPro.preferredSocksPort
        let httpPort = store.activeLocalHttpPort ?? store.preferences.macPro.preferredHttpPort
        let listenHost = store.preferences.macPro.bindLoopbackOnly ? "127.0.0.1" : "0.0.0.0"

        return SurfaceGroup(
            title: "本地端口矩阵、开发者终端集成与公网 IP",
            contentPadding: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)
        ) {
            HStack(spacing: 8) {
                Text(tr("接管系统全局代理"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                Text(store.preferences.macConfigureSystemProxy ? tr("自动生效") : tr("仅本地端口"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { store.preferences.macConfigureSystemProxy },
                        set: { store.setMacSystemProxyEnabled($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(.vertical, 7)

            SurfaceDivider(leadingInset: 0)

            HStack(spacing: 8) {
                Text(trFormat("%@ 端口", listenHost))
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 8)

                MacNativeMenuButton {
                    [
                        .item(tr("复制终端 export 代理命令"), systemImage: "terminal") {
                            let cmd = "export https_proxy=http://127.0.0.1:\(httpPort) http_proxy=http://127.0.0.1:\(httpPort) all_proxy=socks5://127.0.0.1:\(socksPort)"
                            PlatformClipboard.setString(cmd)
                            store.showBanner(tr("已复制终端代理环境变量命令"), tone: .success)
                        },
                        .item(tr("复制 Git 全局代理配置命令"), systemImage: "chevron.left.forwardslash.chevron.right") {
                            let cmd = "git config --global http.proxy socks5h://127.0.0.1:\(socksPort) && git config --global https.proxy socks5h://127.0.0.1:\(socksPort)"
                            PlatformClipboard.setString(cmd)
                            store.showBanner(tr("已复制 Git 代理配置命令"), tone: .success)
                        },
                        .item(tr("复制 cURL 代理测试命令"), systemImage: "network") {
                            let cmd = "curl -I -x http://127.0.0.1:\(httpPort) https://www.google.com"
                            PlatformClipboard.setString(cmd)
                            store.showBanner(tr("已复制 cURL 代理测试命令"), tone: .success)
                        },
                        .divider,
                        .item(tr("修改默认监听端口与绑定策略…"), systemImage: "slider.horizontal.3") {
                            showingKernelTuningSheet = true
                        },
                    ]
                } label: {
                    HStack(spacing: 5) {
                        Text("SOCKS :\(socksPort) / HTTP :\(httpPort)")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                        Image(systemName: "chevron.down.circle")
                            .font(.system(size: 11.5))
                    }
                    .foregroundStyle(isConnected ? SuperRayBrandPalette.themeBlueLight : .secondary)
                }
            }
            .padding(.vertical, 7.5)

            SurfaceDivider(leadingInset: 0)

            HStack(spacing: 8) {
                Text(tr("局域网共享入站"))
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                Text("0.0.0.0:\(store.routing.lanSharePort)")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                Toggle("", isOn: $bindableStore.routing.enableLanShare)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .onChange(of: store.routing.enableLanShare) { _, _ in
                        store.savePersistedState()
                        if store.connectionStatus == .connected {
                            Task { await store.reapplyRoutingChanges() }
                        }
                    }
            }
            .padding(.vertical, 7)

            SurfaceDivider(leadingInset: 0)

            // Dual Local vs Proxy Exit IP Inspector Row
            HStack(spacing: 8) {
                let displayedIP = isConnected ? (store.connectedExitIP ?? store.detectedPublicIP) : store.detectedPublicIP
                let isProbing = isConnected ? store.isDetectingExitIP : store.isDetectingPublicIP

                if let ipInfo = displayedIP {
                    let showingExit = isConnected && store.connectedExitIP != nil
                    RegionFlagBadge(code: ipInfo.countryCode, width: 24, height: 16, cornerRadius: 3.5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(showingExit ? tr("代理出口") : tr("本机直连")) · \(GeoIPRegionCatalog.displayName(for: ipInfo.countryCode)) \(ipInfo.ip)")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(showingExit ? .primary : .secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if showingExit, let localIP = store.detectedPublicIP {
                            HStack(spacing: 5) {
                                RegionFlagBadge(code: localIP.countryCode, width: 15, height: 10, cornerRadius: 2)
                                Text("\(tr("本机物理 IP"))：\(GeoIPRegionCatalog.displayName(for: localIP.countryCode)) \(localIP.ip)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }
                    }
                } else {
                    Text(
                        isProbing
                            ? (isConnected ? tr("正在核验代理出口 IP…") : tr("正在识别当前网络所在地…"))
                            : tr("点击右侧刷新公网与代理出口 IP")
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 6)
                if isConnected && store.selectedNode?.engineKind == .torOnion {
                    Button {
                        Task { await store.rotateTorOnionCircuit() }
                    } label: {
                        HStack(spacing: 4.5) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11, weight: .semibold))
                            Text(tr("切换新洋葱链路"))
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.16 : 0.10))
                        )
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    Task {
                        if isConnected {
                            await store.refreshConnectedExitIP(force: true)
                        } else {
                            await store.refreshDetectedPublicIP(force: true)
                        }
                    }
                } label: {
                    if isProbing {
                        ProgressView()
                            .controlSize(.mini)
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 7)
        }
    }

    // MARK: - Right Card 3: IP Routing, Kernel TCP/Mux Quick Controls & Toolbox Shortcut

    private var routingAndEngineQuickControlCard: some View {
        @Bindable var bindableStore = store
        let regions = store.routing.normalizedRegions
        let pro = store.preferences.macPro

        return SurfaceGroup(
            title: "IP 分流、底层栈速控与诊断入口",
            contentPadding: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)
        ) {
            Button {
                onNavigateToRouting()
            } label: {
                HStack(spacing: 8) {
                    Text(tr("分流国家与地区"))
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Spacer(minLength: 6)
                    if regions.isEmpty {
                        Text(tr("未选择地区"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        HStack(spacing: 4) {
                            ForEach(Array(regions.prefix(4)), id: \.self) { code in
                                RegionFlagBadge(code: code, width: 21, height: 14, cornerRadius: 3)
                            }
                            if regions.count > 4 {
                                Text("+\(regions.count - 4)")
                                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider(leadingInset: 0)

            Button {
                if store.routing.macPerAppVPN.selectedApps.isEmpty {
                    showingPerAppPickerSheet = true
                } else {
                    onNavigateToRouting()
                }
            } label: {
                let perApp = store.routing.macPerAppVPN
                let activeApps = perApp.activeApps
                HStack(spacing: 8) {
                    Text(tr("指定应用全局 VPN"))
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Spacer(minLength: 6)
                    if !perApp.isEnabled || activeApps.isEmpty {
                        Text(tr("按应用配置"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        HStack(spacing: 4) {
                            ForEach(Array(activeApps.prefix(4))) { app in
                                Image(nsImage: MacApplicationCatalogService.shared.appIcon(for: app.bundlePath))
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 17, height: 17)
                            }
                            Text(trFormat("%d 个应用", activeApps.count))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .lineLimit(1)
                        }
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider(leadingInset: 0)

            HStack(spacing: 8) {
                Text(tr("局域网设备互通"))
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                Toggle("", isOn: $bindableStore.routing.bypassLAN)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .onChange(of: store.routing.bypassLAN) { _, _ in
                        store.savePersistedState()
                        if store.connectionStatus == .connected {
                            Task { await store.reapplyRoutingChanges() }
                        }
                    }
            }
            .padding(.vertical, 7)

            SurfaceDivider(leadingInset: 0)

            HStack(spacing: 8) {
                Text(tr("广告与追踪拦截"))
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                Toggle("", isOn: $bindableStore.routing.blockAds)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .onChange(of: store.routing.blockAds) { _, _ in
                        store.savePersistedState()
                    }
            }
            .padding(.vertical, 7)

            SurfaceDivider(leadingInset: 0)

            Button {
                showingKernelTuningSheet = true
            } label: {
                HStack(spacing: 8) {
                    Text(tr("连接池与传输调优"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Spacer(minLength: 6)
                    Text("\(pro.bufferSizeKB)KB · \(pro.tcpNoDelay ? "NoDelay" : "Nagle")\(pro.overrideGlobalMux ? " · Mux×\(pro.globalMuxConcurrency)" : "")")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Right Card 4: Quick Node Switcher & Inline Speed-Test Matrix

    private var quickNodeMatrixCard: some View {
        let previewNodes = Array(store.sortedNodes().prefix(5))

        return SurfaceGroup(
            title: "服务器快速操控面板",
            trailingHeaderText: trFormat("%d 个节点", store.nodes.count),
            contentPadding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        ) {
            if previewNodes.isEmpty {
                HStack(spacing: 12) {
                    TonalIconWell(systemImage: "server.rack")
                    Text(tr("暂未导入服务器节点，可点击右上角从剪贴板导入或添加订阅链接"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Button {
                        onNavigateToServers()
                    } label: {
                        Text(tr("前往节点页"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(SuperRayBrandPalette.themeBlueLight)
                            )
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .padding(12)
            } else {
                ForEach(Array(previewNodes.enumerated()), id: \.element.id) { index, node in
                    let isSelected = store.selectedNode?.id == node.id
                    if index > 0 {
                        SurfaceDivider(leadingInset: 38)
                    }
                    HStack(spacing: 10) {
                        Button {
                            Task { await store.selectNode(node) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 16))
                                    .foregroundStyle(isSelected ? SuperRayBrandPalette.themeBlueLight : Color.secondary.opacity(0.35))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.name)
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Text(node.conciseMetadata)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        LatencyIndicatorView(
                            node: node,
                            isPinging: store.pingingNodeIDs.contains(node.id)
                        )
                        .fixedSize(horizontal: true, vertical: false)

                        Button {
                            store.pingNodes([node], announceSingleResult: true)
                        } label: {
                            SpeedTestIconView(
                                size: 20,
                                isTesting: store.pingingNodeIDs.contains(node.id)
                            )
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                        }
                        .buttonStyle(.plain)
                        .help(tr("测试节点延迟"))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.14 : 0.08))
                        }
                    }
                }

                SurfaceDivider(leadingInset: 8)
                HStack(spacing: 14) {
                    Button {
                        showingCreateLoadBalancer = true
                    } label: {
                        Label(tr("创建负载均衡节点"), systemImage: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 12.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)

                    Button {
                        onNavigateToToolbox()
                    } label: {
                        Label(tr("实时抓包与连通性测试"), systemImage: "waveform.and.magnifyingglass")
                            .font(.system(size: 12.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)

                    Spacer(minLength: 8)

                    Button {
                        onNavigateToServers()
                    } label: {
                        HStack(spacing: 4) {
                            Text(tr("管理全部节点与订阅"))
                                .lineLimit(1)
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
        }
    }

    // MARK: - Actions

    private func handlePrimaryAction() {
        if store.nodes.isEmpty && !store.connectionStatus.isActiveOrTransitioning {
            if let clip = PlatformClipboard.getString()?.trimmingCharacters(in: .whitespacesAndNewlines),
               !clip.isEmpty {
                Task { await store.importFromClipboard() }
            } else {
                Task { await store.connect() }
            }
            return
        }
        if !store.connectionStatus.isActiveOrTransitioning
            && store.routing.mode == .smart
            && store.routing.normalizedRegions.isEmpty {
            showingRegionConfirmPrompt = true
            return
        }
        Task { await store.toggleConnection() }
    }

    private func changeRoutingMode(_ mode: RoutingMode) {
        guard store.routing.mode != mode else { return }
        store.routing.mode = mode
        store.savePersistedState()
        if store.connectionStatus == .connected {
            Task {
                await store.disconnect()
                try? await Task.sleep(nanoseconds: 300_000_000)
                await store.connect()
            }
        }
    }
}

// MARK: - Interactive Hover-Crosshair Dual-Channel Throughput Chart (Zero TimelineView, 0% Idle CPU!)

private struct ProInteractiveThroughputChart: View {
    let samples: [ThroughputSample]
    let mode: MacProConnectDashboardView.WaveformChannelMode
    let sampleIntervalMs: Int

    @Environment(\.colorScheme) private var colorScheme
    @State private var hoverX: CGFloat? = nil

    private var primaryColor: Color {
        mode == .totalDownUp ? SuperRayBrandPalette.themeBlueLight : SuperRayBrandPalette.themeBlueLight
    }

    private var secondaryColor: Color {
        mode == .totalDownUp ? Color.purple : Color.teal
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let maxRate = max(
                65_536,
                samples.map { s in
                    mode == .totalDownUp
                        ? max(s.downlinkBps, s.uplinkBps)
                        : max(s.proxyDownlinkBps, s.directDownlinkBps)
                }.max() ?? 65_536
            )

            let hoveredIndex: Int? = {
                guard let hx = hoverX, samples.count >= 2, w > 1 else { return nil }
                let clamped = min(max(0, hx), w)
                let idx = Int(round((clamped / w) * CGFloat(samples.count - 1)))
                return min(max(0, idx), samples.count - 1)
            }()

            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let cw = size.width
                    let ch = size.height
                    guard cw > 10, ch > 10, samples.count >= 2 else { return }

                    let gridColor = colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)
                    for row in 0...2 {
                        let y = CGFloat(row) / 2.0 * (ch - 10) + 5
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: cw, y: y))
                        context.stroke(line, with: .color(gridColor), style: StrokeStyle(lineWidth: 0.7, dash: [4, 4]))
                    }

                    func makePoints(extractor: (ThroughputSample) -> Int64) -> [CGPoint] {
                        samples.enumerated().map { idx, sample in
                            let x = (CGFloat(idx) / CGFloat(samples.count - 1)) * cw
                            let norm = min(1.0, CGFloat(max(0, extractor(sample))) / CGFloat(maxRate))
                            let y = (ch - 6) - norm * (ch - 14)
                            return CGPoint(x: x, y: y)
                        }
                    }

                    let seriesA = makePoints { mode == .totalDownUp ? $0.downlinkBps : $0.proxyDownlinkBps }
                    let seriesB = makePoints { mode == .totalDownUp ? $0.uplinkBps : $0.directDownlinkBps }

                    func strokeAndFill(_ pts: [CGPoint], strokeColor: Color, fillTopOpacity: Double) {
                        var curve = Path()
                        curve.move(to: pts[0])
                        for i in 1..<pts.count {
                            let prev = pts[i - 1]
                            let curr = pts[i]
                            let midX = (prev.x + curr.x) * 0.5
                            curve.addCurve(
                                to: curr,
                                control1: CGPoint(x: midX, y: prev.y),
                                control2: CGPoint(x: midX, y: curr.y)
                            )
                        }

                        var area = curve
                        area.addLine(to: CGPoint(x: cw, y: ch))
                        area.addLine(to: CGPoint(x: 0, y: ch))
                        area.closeSubpath()

                        context.fill(
                            area,
                            with: .linearGradient(
                                Gradient(colors: [strokeColor.opacity(fillTopOpacity), strokeColor.opacity(0.0)]),
                                startPoint: CGPoint(x: cw * 0.5, y: 0),
                                endPoint: CGPoint(x: cw * 0.5, y: ch)
                            )
                        )
                        context.stroke(curve, with: .color(strokeColor), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                    }

                    strokeAndFill(seriesB, strokeColor: secondaryColor.opacity(0.88), fillTopOpacity: 0.14)
                    strokeAndFill(seriesA, strokeColor: primaryColor, fillTopOpacity: 0.24)

                    if let idx = hoveredIndex, idx < seriesA.count {
                        let px = seriesA[idx].x
                        var vLine = Path()
                        vLine.move(to: CGPoint(x: px, y: 3))
                        vLine.addLine(to: CGPoint(x: px, y: ch - 3))
                        context.stroke(
                            vLine,
                            with: .color(Color.primary.opacity(0.28)),
                            style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                        )

                        let ptA = seriesA[idx]
                        let ptB = seriesB[idx]
                        context.fill(Path(ellipseIn: CGRect(x: ptB.x - 3.5, y: ptB.y - 3.5, width: 7, height: 7)), with: .color(secondaryColor))
                        context.fill(Path(ellipseIn: CGRect(x: ptA.x - 4, y: ptA.y - 4, width: 8, height: 8)), with: .color(primaryColor))
                    }
                }

                // Subtle Y-axis scale caption (Top-Left) & Time Window caption (Bottom-Right)
                VStack {
                    HStack {
                        Text(TrafficFormatter.formatSpeed(maxRate))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 6)
                            .padding(.top, 4)
                        Spacer()
                    }
                    Spacer()
                    HStack {
                        Text("-\(Int(Double(samples.count * sampleIntervalMs) / 1000.0))s")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.quaternary)
                        Spacer()
                        Text(tr("实时"))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.quaternary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.bottom, 3)
                }
                .allowsHitTesting(false)

                // Floating Hover Inspector Pill
                if let idx = hoveredIndex, idx < samples.count {
                    let s = samples[idx]
                    let secsAgo = Int(round(Double((samples.count - 1 - idx) * sampleIntervalMs) / 1000.0))
                    let labelA = mode == .totalDownUp
                        ? "↓ \(TrafficFormatter.formatSpeed(s.downlinkBps))"
                        : "\(tr("代理")) \(TrafficFormatter.formatSpeed(s.proxyDownlinkBps))"
                    let labelB = mode == .totalDownUp
                        ? "↑ \(TrafficFormatter.formatSpeed(s.uplinkBps))"
                        : "\(tr("直连")) \(TrafficFormatter.formatSpeed(s.directDownlinkBps))"

                    HStack(spacing: 8) {
                        Text(secsAgo == 0 ? tr("当前") : "-\(secsAgo)s")
                            .foregroundStyle(.secondary)
                        Text(labelA)
                            .foregroundStyle(primaryColor)
                        Text(labelB)
                            .foregroundStyle(secondaryColor)
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        Capsule()
                            .fill(AppTheme.elevatedCardFill(for: colorScheme).opacity(0.95))
                            .overlay {
                                Capsule()
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )
                    .padding(.top, 6)
                    .padding(.trailing, 8)
                    .frame(maxWidth: .infinity, alignment: .topTrailing)
                    .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(loc):
                    hoverX = loc.x
                case .ended:
                    hoverX = nil
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        )
    }
}
#endif
