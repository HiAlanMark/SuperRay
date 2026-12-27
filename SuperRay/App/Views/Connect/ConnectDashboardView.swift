import SwiftUI

struct ConnectDashboardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var onNavigateToServers: () -> Void
    var onNavigateToRouting: () -> Void

    private var isPhoneCompactLandscape: Bool {
        !DeviceLayoutMetrics.isPadIdiom && verticalSizeClass == .compact
    }

    @Namespace private var controlDockNamespace
    @State private var showingServerPicker = false
    @State private var showingAddSubscription = false
    @State private var showingQRScanner = false
    @State private var showingRegionConfirmPrompt = false
    @State private var showingCreateLoadBalancer = false
    @State private var showingCreateManualNode = false
    @State private var showingTrafficQuotaSheet = false
    @State private var topAnchorGlobalMinY: CGFloat = 100

    private var isConnected: Bool {
        store.connectionStatus == .connected
    }

    private var isFailed: Bool {
        store.connectionStatus == .failed
    }

    private var isTestingSelectedNode: Bool {
        if store.isPinging {
            if let sel = store.selectedNode {
                return store.pingingNodeIDs.contains(sel.id) || store.isPinging
            }
            return true
        }
        return false
    }

    /// Guarantees the top SuperRay logo NEVER collides with iPadOS 26/27's floating top TabView pill bar
    /// even if UIKit temporarily under-reports top safeAreaInsets right after a cross-tab transition.
    private var ipadFloatingTabBarExtraTopInset: CGFloat {
        guard DeviceLayoutMetrics.isPadIdiom else { return 0 }
        let minimumSafeTopY: CGFloat = 78
        if topAnchorGlobalMinY > 0 && topAnchorGlobalMinY < minimumSafeTopY {
            return minimumSafeTopY - topAnchorGlobalMinY
        }
        return 0
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 0)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).minY
                } action: { minY in
                    if abs(topAnchorGlobalMinY - minY) > 0.5 {
                        topAnchorGlobalMinY = minY
                    }
                }

            GeometryReader { geo in
                let isPad = DeviceLayoutMetrics.isPadIdiom
                let isPadPortraitStage = isPad && geo.size.width >= 540 && geo.size.height > geo.size.width
                let isWideDualStage = !isPadPortraitStage && (
                    (isPad && geo.size.width >= geo.size.height && geo.size.width >= 680)
                    || (!isPad && (geo.size.width >= 650 || (geo.size.width > geo.size.height && geo.size.width >= 580)))
                )
                let headerMaxWidth: CGFloat = isPadPortraitStage
                    ? 620
                    : (isWideDualStage ? (isPad ? 1040 : 920) : .infinity)

                VStack(spacing: 0) {
                    // Enlarged Theme-Blue Brand Wordmark + Routing Mode Header Bar
                    topBrandAndModeHeaderBar
                        .frame(maxWidth: headerMaxWidth)
                        .padding(.horizontal, isPad ? 32 : 18)
                        .padding(.top, ipadFloatingTabBarExtraTopInset + (isPad ? 12 : (isPhoneCompactLandscape ? 4 : 8)))
                        .padding(.bottom, isPad ? 10 : (isPhoneCompactLandscape ? 2 : 6))
                        .frame(maxWidth: .infinity)

                    GeometryReader { stageGeo in
                        Group {
                            if isPadPortraitStage {
                                ipadPortraitHeroDashboard(in: stageGeo.size)
                            } else if isWideDualStage {
                                wideAdaptiveDashboard(in: stageGeo.size)
                            } else {
                                compactAdaptiveDashboard(in: stageGeo.size)
                            }
                        }
                        .frame(width: stageGeo.size.width, height: stageGeo.size.height)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            CosmicBreathingBackground(
                status: store.connectionStatus,
                isSynthesizing: store.isPinging
            )
        }
        .sheet(isPresented: $showingServerPicker) {
            ServerPickerSheet()
        }
        .sheet(isPresented: $showingAddSubscription) {
            SubscriptionSheet()
        }
        .sheet(isPresented: $showingQRScanner) {
            QRScannerSheet { code in
                Task {
                    await store.importScannedQRText(code)
                }
            }
        }
        .sheet(isPresented: $showingRegionConfirmPrompt) {
            RegionConfirmBeforeConnectSheet {
                Task { await store.connect() }
            }
        }
        .sheet(isPresented: $showingCreateLoadBalancer) {
            LoadBalancerEditorSheet(existingNode: nil)
                .environment(store)
        }
        .sheet(isPresented: $showingCreateManualNode) {
            ServerDetailSheet(existingNode: nil)
        }
        .sheet(isPresented: $showingTrafficQuotaSheet) {
            TrafficQuotaManagementSheet(preselectedNodeID: store.selectedNode?.id)
                .environment(store)
        }
    }

    // MARK: - Top Enlarged Stacked Brand Wordmark + Routing Mode Selector Bar

    private var topWordmarkHeight: CGFloat {
        if isPhoneCompactLandscape { return 23 }
        return horizontalSizeClass == .regular ? 36 : 31
    }

    private var topBrandAndModeHeaderBar: some View {
        HStack(alignment: .top) {
            // Equal balancing spacer so the center wordmark & mode pill align 100% over the central orb
            Color.clear
                .frame(width: 38, height: 38)

            Spacer(minLength: 8)

            routingModeBrandMenu

            Spacer(minLength: 8)

            quickActionsGlassButton
                .padding(.top, 2)
        }
    }

    private var routingModeBrandMenu: some View {
        Menu {
            Section(tr("代理分流模式")) {
                ForEach(RoutingMode.allCases) { mode in
                    Button {
                        changeRoutingMode(mode)
                    } label: {
                        if store.routing.mode == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            }

            Divider()

            Button {
                onNavigateToRouting()
            } label: {
                Label(tr("分流与隧道设置…"), systemImage: "slider.horizontal.3")
            }
        } label: {
            Group {
                if isPhoneCompactLandscape {
                    HStack(spacing: 10) {
                        SuperRayWordmarkView(
                            status: store.connectionStatus,
                            height: topWordmarkHeight
                        )
                        routingModePillChip
                    }
                } else {
                    VStack(spacing: 7) {
                        SuperRayWordmarkView(
                            status: store.connectionStatus,
                            height: topWordmarkHeight
                        )
                        routingModePillChip
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, isPhoneCompactLandscape ? 2 : 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var routingModePillChip: some View {
        HStack(spacing: 5.5) {
            Circle()
                .fill(modePillIndicatorColor)
                .frame(width: 6, height: 6)

            Text(store.routing.mode.title)
                .font(.system(size: isPhoneCompactLandscape ? 12.5 : 13, weight: .medium))
                .foregroundStyle(.secondary)

            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isPhoneCompactLandscape ? 3.5 : 4)
        .background {
            Capsule(style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color.white.opacity(0.08)
                        : Color.black.opacity(0.045)
                )
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            colorScheme == .dark
                                ? Color.white.opacity(0.12)
                                : Color.black.opacity(0.07),
                            lineWidth: 0.7
                        )
                }
        }
    }

    private var modePillIndicatorColor: Color {
        switch store.connectionStatus {
        case .connected:
            return SuperRayBrandPalette.themeBlueLight
        case .failed:
            return SuperRayBrandPalette.failureCrimson
        case .connecting, .disconnecting:
            return SuperRayBrandPalette.themeBlueLight
        case .disconnected:
            return SuperRayBrandPalette.themeBlueLight.opacity(0.80)
        }
    }

    private var quickActionsGlassButton: some View {
        Menu {
            Button {
                showingCreateManualNode = true
            } label: {
                Label(tr("手动创建节点"), systemImage: "square.and.pencil")
            }

            Button {
                showingCreateLoadBalancer = true
            } label: {
                Label(tr("创建负载均衡节点"), systemImage: "point.3.connected.trianglepath.dotted")
            }

            Divider()

            Button {
                Task { await store.importFromClipboard() }
            } label: {
                Label(tr("从剪贴板导入"), systemImage: "doc.on.clipboard")
            }

            Button {
                showingAddSubscription = true
            } label: {
                Label(tr("添加订阅链接"), systemImage: "link.badge.plus")
            }

            Button {
                showingQRScanner = true
            } label: {
                Label(tr("扫描二维码"), systemImage: "qrcode.viewfinder")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 38, height: 38)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Compact Portrait Layout (Standard iPhone, Folded iPhone Duo 466x678, iPad Slide Over)

    private func compactAdaptiveDashboard(in size: CGSize) -> some View {
        let orbDiameter = min(164, max(116, size.height * 0.27))
        let stageSpacing: CGFloat = size.height < 540 ? 14 : 20

        return VStack(spacing: 0) {
            Spacer(minLength: 6)

            VStack(spacing: stageSpacing) {
                SculpturalLiquidOrb(
                    status: store.connectionStatus,
                    failureSequence: store.connectionFailureSequence,
                    diameter: orbDiameter
                ) {
                    handlePrimaryAction()
                }

                VStack(spacing: 6) {
                    GeminiStatusTitleView(status: store.connectionStatus)
                        .frame(height: 30)

                    statusSubtitleView
                        .frame(height: 34, alignment: .top)
                }

                VStack(spacing: 5) {
                    liveSpeedStrip
                    connectedTrafficInlineStrip
                }

                // Invariant 30pt reserved slot so the orb NEVER shifts upward by even 0.1pt on connect/disconnect!
                ZStack {
                    if isConnected {
                        HStack(spacing: 6) {
                            if let exitInfo = store.connectedExitIP {
                                connectedExitIPBadgePill(exitInfo: exitInfo)
                            } else if let socksPort = store.activeLocalSocksPort {
                                compactLocalProxyMenuPill(socksPort: socksPort, httpPort: store.activeLocalHttpPort)
                            } else if store.isDetectingExitIP {
                                HStack(spacing: 6) {
                                    ProgressView()
                                        .controlSize(.mini)
                                    Text(tr("正在核验代理出口 IP…"))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            }

                            if store.selectedNode?.engineKind == .torOnion {
                                torRotateCircuitPillButton
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .frame(height: 30)
                .animation(.easeInOut(duration: 0.25), value: isConnected)
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 14)

            bottomServerAndPingDock()
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
    }

    // MARK: - iPad Portrait Centered Spatial Hero Stage (744x1133 / 820x1180 / 1024x1366 Portrait)

    private func ipadPortraitHeroDashboard(in size: CGSize) -> some View {
        let orbDiameter = min(208, max(172, size.height * 0.215))
        let cardWidth: CGFloat = min(560, size.width - 64)

        return VStack(spacing: 0) {
            Spacer(minLength: 18)

            // Centered Hero Liquid Glass Orb + Live Status
            VStack(spacing: 22) {
                SculpturalLiquidOrb(
                    status: store.connectionStatus,
                    failureSequence: store.connectionFailureSequence,
                    diameter: orbDiameter
                ) {
                    handlePrimaryAction()
                }

                VStack(spacing: 8) {
                    GeminiStatusTitleView(status: store.connectionStatus)
                        .frame(height: 32)

                    statusSubtitleView
                        .frame(maxWidth: 480)
                        .frame(minHeight: 24, alignment: .top)
                }
            }

            Spacer(minLength: 22)

            // Centered Spacious Telemetry + Active Routing Cards + Bottom Floating Dock (Flush 560pt Width!)
            VStack(spacing: 14) {
                wideTelemetryCard

                wideRoutingQuickCard

                bottomServerAndPingDock(maxDockWidth: .infinity)
            }
            .frame(width: cardWidth)
            .padding(.bottom, max(24, size.height * 0.035))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Symmetric Widescreen Landscape Cockpit & Foldable Dual-Wing Layout (iPad Landscape & Unfolded iPhone Duo)

    private func wideAdaptiveDashboard(in size: CGSize) -> some View {
        let isPad = DeviceLayoutMetrics.isPadIdiom
        let compactLandscape = isPhoneCompactLandscape || (!isPad && size.height < 420)
        let floatingTabClearance: CGFloat = compactLandscape ? 54 : 0
        let usableStageHeight = max(210, size.height - floatingTabClearance)
        let orbDiameter: CGFloat = {
            if isPad {
                return min(204, max(158, min(size.height * 0.34, size.width * 0.19)))
            }
            if compactLandscape {
                return min(124, max(98, usableStageHeight * 0.45))
            }
            return min(168, max(118, min(size.height * 0.30, size.width * 0.21)))
        }()
        let centerCreaseGutter = isPad
            ? min(56, max(32, size.width * 0.045))
            : min(44, max(24, size.width * 0.038))
        let horizontalMargin: CGFloat = isPad ? 36 : (size.width < 720 ? 18 : 24)
        let stageMaxWidth: CGFloat = isPad ? 1040 : 920

        return ScrollView(.vertical, showsIndicators: false) {
            HStack(alignment: .center, spacing: centerCreaseGutter) {
                // Left Wing: Liquid Glass Connection Orb & Gemini Live Status
                VStack(spacing: isPad ? 20 : (compactLandscape ? 10 : 16)) {
                    SculpturalLiquidOrb(
                        status: store.connectionStatus,
                        failureSequence: store.connectionFailureSequence,
                        diameter: orbDiameter
                    ) {
                        handlePrimaryAction()
                    }

                    VStack(spacing: compactLandscape ? 4 : 8) {
                        GeminiStatusTitleView(status: store.connectionStatus)
                            .frame(height: compactLandscape ? 26 : 30)

                        statusSubtitleView
                            .frame(maxWidth: 360)
                            .frame(minHeight: compactLandscape ? 20 : 38, alignment: .top)
                    }
                }
                .frame(maxWidth: isPad ? 420 : .infinity)
                .frame(maxWidth: .infinity)

                // Right Wing: Flush-Aligned Live Telemetry + Routing Quick Card + Unified Server & Speed Test Dock
                VStack(alignment: .leading, spacing: isPad ? 16 : (compactLandscape ? 9 : 14)) {
                    wideTelemetryCard

                    wideRoutingQuickCard

                    bottomServerAndPingDock(maxDockWidth: .infinity)
                }
                .frame(maxWidth: isPad ? 540 : .infinity)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, horizontalMargin)
            .padding(.top, isPad ? 18 : (compactLandscape ? 6 : 14))
            .padding(.bottom, isPad ? 18 : (compactLandscape ? 56 : 14))
            .frame(maxWidth: stageMaxWidth)
            .frame(minHeight: max(220, size.height - 4))
            .frame(maxWidth: .infinity)
        }
    }

    private var wideTelemetryCard: some View {
        let vPad: CGFloat = isPhoneCompactLandscape ? 10 : 14
        return SurfaceGroup(contentPadding: EdgeInsets(top: vPad, leading: 16, bottom: vPad, trailing: 16)) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: isPhoneCompactLandscape ? 2 : 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(tr("下行速率"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Text(TrafficFormatter.formatSpeed(isConnected ? store.telemetry.downlinkRateBytesPerSec : 0))
                        .font(.system(size: isPhoneCompactLandscape ? 17 : 19, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isConnected ? .primary : .tertiary)
                    Text(TrafficFormatter.formatBytes(store.telemetry.downlinkBytes))
                        .font(AppTheme.tabularMetaFont)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(AppTheme.hairlineColor(for: colorScheme))
                    .frame(width: 0.75, height: isPhoneCompactLandscape ? 40 : 48)

                VStack(alignment: .leading, spacing: isPhoneCompactLandscape ? 2 : 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(tr("上行速率"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Text(TrafficFormatter.formatSpeed(isConnected ? store.telemetry.uplinkRateBytesPerSec : 0))
                        .font(.system(size: isPhoneCompactLandscape ? 17 : 19, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isConnected ? .primary : .tertiary)
                    Text(TrafficFormatter.formatBytes(store.telemetry.uplinkBytes))
                        .font(AppTheme.tabularMetaFont)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isConnected {
                SurfaceDivider(leadingInset: 0)
                    .padding(.vertical, 10)
                wideConnectedTrafficRow
            }

            if isConnected, let exitInfo = store.connectedExitIP {
                SurfaceDivider(leadingInset: 0)
                    .padding(.vertical, 10)
                HStack(spacing: 8) {
                    RegionFlagBadge(code: exitInfo.countryCode, width: 24, height: 16, cornerRadius: 3.5)
                    Text("\(tr("出口 IP")) · \(GeoIPRegionCatalog.displayName(for: exitInfo.countryCode))")
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    Text(exitInfo.ip)
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.primary)
                    if store.selectedNode?.engineKind == .torOnion {
                        torRotateCircuitPillButton
                    }
                    Button {
                        Task { await store.refreshConnectedExitIP(force: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if isConnected, let socksPort = store.activeLocalSocksPort {
                SurfaceDivider(leadingInset: 0)
                    .padding(.vertical, 10)
                wideLocalProxyRow(socksPort: socksPort, httpPort: store.activeLocalHttpPort)
            }
        }
    }

    private var wideConnectedTrafficRow: some View {
        let snap = store.activeTrafficSnapshotForCurrentSelection()
        let remainingTint: Color = {
            if snap.isUnlimited { return .secondary }
            if snap.usageFraction >= 0.90 { return SuperRayBrandPalette.failureCrimson }
            if snap.usageFraction >= 0.75 { return .orange }
            return .primary
        }()

        return Button {
            HapticsManager.playLightTap()
            showingTrafficQuotaSheet = true
        } label: {
            HStack(spacing: 12) {
                Text("\(tr("已用")) \(TrafficFormatter.formatBytes(snap.usedBytes))")
                    .font(AppTheme.tabularMetaFont)
                    .foregroundStyle(.secondary)

                Divider()
                    .frame(height: 11)

                if snap.isUnlimited {
                    Text(tr("无限流量"))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(tr("剩余")) \(TrafficFormatter.formatBytes(snap.remainingBytes))")
                        .font(AppTheme.tabularMetaFont)
                        .foregroundStyle(remainingTint)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .adaptivePointerHover()
    }

    private var wideRoutingQuickCard: some View {
        SurfaceGroup {
            Button {
                onNavigateToRouting()
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(systemImage: store.routing.mode.symbolName)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.routing.mode.title)
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(store.routing.liveSummary)
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    if store.routing.mode == .smart {
                        let previewCodes = Array(store.routing.normalizedRegions.prefix(3))
                        if !previewCodes.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(previewCodes, id: \.self) { code in
                                    RegionFlagBadge(code: code, width: 21, height: 14, cornerRadius: 3)
                                }
                            }
                        }
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 10.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Local Proxy Ports Helper

    private func wideLocalProxyRow(socksPort: Int, httpPort: Int?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "terminal")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)

            Text(tr("本地代理端口"))
                .font(AppTheme.metaFont)
                .foregroundStyle(.secondary)

            Spacer(minLength: 6)

            localProxyCopyMenu(socksPort: socksPort, httpPort: httpPort) {
                HStack(spacing: 6) {
                    Text(httpPort != nil ? "SOCKS5 :\(socksPort) · HTTP :\(httpPort!)" : "SOCKS5 :\(socksPort)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.primary)
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
            }
        }
    }

    private func connectedExitIPBadgePill(exitInfo: DetectedPublicIPInfo) -> some View {
        Button {
            PlatformClipboard.setString(exitInfo.ip)
            store.showBanner(trFormat("已复制出口 IP：%@", exitInfo.ip), tone: .success)
        } label: {
            HStack(spacing: 6.5) {
                RegionFlagBadge(code: exitInfo.countryCode, width: 21, height: 14, cornerRadius: 3)
                Text("\(GeoIPRegionCatalog.displayName(for: exitInfo.countryCode)) · \(exitInfo.ip)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background {
                Capsule(style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                    }
            }
        }
        .buttonStyle(.plain)
    }

    private var torRotateCircuitPillButton: some View {
        Button {
            Task { await store.rotateTorOnionCircuit() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(tr("换新洋葱链路"))
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
            .padding(.horizontal, 9.5)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.16 : 0.10))
            )
        }
        .buttonStyle(.plain)
    }

    private func compactLocalProxyMenuPill(socksPort: Int, httpPort: Int?) -> some View {
        localProxyCopyMenu(socksPort: socksPort, httpPort: httpPort) {
            HStack(spacing: 6) {
                Image(systemName: "network")
                    .font(.system(size: 11, weight: .medium))
                Text(httpPort != nil ? "SOCKS5 127.0.0.1:\(socksPort) · HTTP :\(httpPort!)" : "SOCKS5 127.0.0.1:\(socksPort)")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10.5))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
        }
    }

    private func localProxyCopyMenu<LabelView: View>(
        socksPort: Int,
        httpPort: Int?,
        @ViewBuilder label: () -> LabelView
    ) -> some View {
        Menu {
            Button {
                PlatformClipboard.setString("127.0.0.1:\(socksPort)")
                store.showBanner(tr("已复制本地代理地址"), tone: .success)
            } label: {
                Label(tr("复制 SOCKS5 地址"), systemImage: "network")
            }

            if let httpPort {
                Button {
                    PlatformClipboard.setString("http://127.0.0.1:\(httpPort)")
                    store.showBanner(tr("已复制本地代理地址"), tone: .success)
                } label: {
                    Label(tr("复制 HTTP 代理地址"), systemImage: "globe")
                }
            }

            Divider()

            Button {
                let httpPart = httpPort ?? socksPort
                let cmd = "export https_proxy=http://127.0.0.1:\(httpPart) http_proxy=http://127.0.0.1:\(httpPart) all_proxy=socks5://127.0.0.1:\(socksPort)"
                PlatformClipboard.setString(cmd)
                store.showBanner(tr("已复制终端代理环境变量命令"), tone: .success)
            } label: {
                Label(tr("复制终端代理命令"), systemImage: "terminal")
            }
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Center Status Subtitle & Quiet Tabular Telemetry

    @ViewBuilder
    private var statusSubtitleView: some View {
        if isConnected, let start = store.connectedAt {
            HStack(spacing: 6) {
                Text(start, style: .timer)
                    .font(AppTheme.secondaryValueFont.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let activeName = store.activeServerSnapshotName {
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(activeName)
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        } else if store.nodes.isEmpty {
            Button {
                Task { await store.importFromClipboard() }
            } label: {
                Text(tr("轻触粘贴节点链接，或点右上角 + 添加订阅"))
                    .font(AppTheme.secondaryValueFont)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(.plain)
        } else {
            Text(store.routing.liveSummary)
                .font(AppTheme.secondaryValueFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
    }

    private var liveSpeedStrip: some View {
        HStack(spacing: 20) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text(TrafficFormatter.formatSpeed(isConnected ? store.telemetry.downlinkRateBytesPerSec : 0))
                    .font(AppTheme.tabularSpeedFont)
                    .foregroundStyle(isConnected ? .primary : .tertiary)
            }

            Divider()
                .frame(height: 12)

            HStack(spacing: 5) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text(TrafficFormatter.formatSpeed(isConnected ? store.telemetry.uplinkRateBytesPerSec : 0))
                    .font(AppTheme.tabularSpeedFont)
                    .foregroundStyle(isConnected ? .primary : .tertiary)
            }
        }
        .frame(height: 24)
        .animation(.easeInOut(duration: 0.25), value: isConnected)
    }

    private var connectedTrafficInlineStrip: some View {
        ZStack {
            if isConnected {
                let snap = store.activeTrafficSnapshotForCurrentSelection()
                let remainingColor: Color = {
                    if snap.isUnlimited { return .secondary }
                    if snap.usageFraction >= 0.90 { return SuperRayBrandPalette.failureCrimson }
                    if snap.usageFraction >= 0.75 { return .orange }
                    return .secondary
                }()

                Button {
                    HapticsManager.playLightTap()
                    showingTrafficQuotaSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Text("\(tr("已用")) \(TrafficFormatter.formatBytes(snap.usedBytes))")
                            .font(AppTheme.tabularMetaFont)
                            .foregroundStyle(.secondary)

                        Divider()
                            .frame(height: 10)

                        if snap.isUnlimited {
                            Text(tr("无限流量"))
                                .font(AppTheme.tabularMetaFont)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("\(tr("剩余")) \(TrafficFormatter.formatBytes(snap.remainingBytes))")
                                .font(AppTheme.tabularMetaFont)
                                .foregroundStyle(remainingColor)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }
        }
        .frame(height: 18)
        .animation(.easeInOut(duration: 0.25), value: isConnected)
    }

    // MARK: - Bottom Floating Liquid Glass Server Bar + Right-Side Speed Test Button

    private func bottomServerAndPingDock(maxDockWidth: CGFloat = 520) -> some View {
        let dockHeight: CGFloat = DeviceLayoutMetrics.isPadIdiom ? 56 : (isPhoneCompactLandscape ? 46 : 54)
        return GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if store.nodes.isEmpty {
                        onNavigateToServers()
                    } else {
                        showingServerPicker = true
                    }
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(AppTheme.statusColor(for: store.connectionStatus))
                            .frame(width: 8, height: 8)

                        if let node = store.selectedNode {
                            Text(node.name)
                                .font(AppTheme.rowTitleMediumFont)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            if let ms = node.latencyMs {
                                Text("\(ms) ms")
                                    .font(AppTheme.tabularMetaFont)
                                    .contentTransition(.numericText())
                                    .animation(.snappy, value: ms)
                                    .foregroundStyle(
                                        node.latencyTier == .fast
                                            ? Color.green
                                            : Color.secondary
                                    )
                            } else if node.lastTestError != nil {
                                Text(tr("超时"))
                                    .font(AppTheme.metaFont)
                                    .foregroundStyle(Color.red.opacity(0.85))
                            } else {
                                Text(node.protocolName)
                                    .font(AppTheme.metaFont)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text(tr("添加或选择服务器…"))
                                .font(AppTheme.rowTitleFont)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.84)
                            Spacer(minLength: 4)
                        }

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 18)
                    .frame(height: dockHeight)
                    .frame(maxWidth: .infinity)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .overlay {
                    GeminiTravellingRimShimmer(
                        isActive: store.connectionStatus == .connecting || isTestingSelectedNode,
                        isCapsule: true
                    )
                }
                .glassEffectID("dock-server-pill", in: controlDockNamespace)

                // Dedicated Real-Time Latency Test Button (Custom Large Bespoke Speed Gauge Icon!)
                Button {
                    HapticsManager.playLightTap()
                    if isTestingSelectedNode {
                        store.cancelPing()
                    } else {
                        store.pingSelectedNodeQuick()
                    }
                } label: {
                    SpeedTestIconView(
                        size: 29,
                        isTesting: isTestingSelectedNode,
                        isDisabled: store.selectedNode == nil && !isTestingSelectedNode
                    )
                    .frame(width: dockHeight, height: dockHeight)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(store.selectedNode == nil && !isTestingSelectedNode)
                .glassEffect(.regular.interactive(), in: .circle)
                .overlay {
                    GeminiTravellingRimShimmer(
                        isActive: isTestingSelectedNode,
                        cornerRadius: dockHeight / 2,
                        isCapsule: false
                    )
                }
                .glassEffectID("dock-ping-orb", in: controlDockNamespace)
                .accessibilityLabel(tr("测试当前节点延迟"))
            }
        }
        .frame(maxWidth: maxDockWidth)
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
