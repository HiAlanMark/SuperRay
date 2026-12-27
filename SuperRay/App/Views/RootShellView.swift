import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

enum SuperRayTab: String, CaseIterable, Identifiable {
    case connect
    case servers
    case routing
    case toolbox
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connect: return tr("连接")
        case .servers: return tr("节点")
        case .routing: return tr("分流")
        case .toolbox: return tr("工具箱")
        case .settings: return tr("设置")
        }
    }

    var icon: String {
        switch self {
        case .connect: return "bolt.horizontal.circle.fill"
        case .servers: return "pointer.arrow.ipad.rays"
        case .routing: return "move.3d"
        case .toolbox: return "cube"
        case .settings: return "gearshape"
        }
    }

    /// Optical font size on macOS Left Rail so wide multi-part glyphs (`pointer.arrow.ipad.rays`, `move.3d`)
    /// match the exact visual mass of `bolt.horizontal.circle.fill`, `cube`, and `gearshape`.
    var macRailOpticalIconSize: CGFloat {
        switch self {
        case .connect: return 16.0
        case .servers: return 14.5
        case .routing: return 15.0
        case .toolbox: return 15.5
        case .settings: return 15.5
        }
    }
}

struct RootShellView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: SuperRayTab = .connect
    @State private var tabResetTokens: [SuperRayTab: Int] = [:]
    @State private var macRailManuallyCollapsed = false
    @State private var isGlobalDropTargeted = false
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    private var usesTabletSidebarTabs: Bool {
        horizontalSizeClass == .regular && verticalSizeClass != .compact
    }

    #if canImport(UIKit)
    private static let portraitOutlinedGearIcon: UIImage = makeOutlinedTabIcon(
        systemName: SuperRayTab.settings.icon,
        pointSize: 17.0,
        weight: .medium,
        scale: .large
    )

    private static let landscapeOutlinedGearIcon: UIImage = makeOutlinedTabIcon(
        systemName: SuperRayTab.settings.icon,
        pointSize: 15.5,
        weight: .medium,
        scale: .medium
    )

    private static let regularNormalizedSidebarIcons: [SuperRayTab: UIImage] = {
        var dict: [SuperRayTab: UIImage] = [:]
        for tab in SuperRayTab.allCases {
            dict[tab] = makeOpticallyNormalizedSidebarIcon(for: tab)
        }
        return dict
    }()
    #endif

    var body: some View {
        @Bindable var bindableStore = store
        let activeLanguageID = "\(store.preferences.language.resolvedLanguageCode)-\(store.systemLocaleRevision)"
        let isUnlicensedLocked = !store.licenseManager.state.isAuthorizedToUseCore
            && store.licenseManager.state != .checking

        if !store.hasAcceptedFirstLaunchDisclaimer {
            FirstLaunchToolDisclaimerOverlay(isMandatoryGate: true)
                .id(activeLanguageID)
                .environment(store)
                .environment(\.locale, store.preferences.language.resolvedLocale)
                #if os(macOS)
                .ignoresSafeArea()
                .onAppear {
                    store.syncMacDockIcon(isDarkAppearance: colorScheme == .dark)
                    MacWindowActivationHelper.registerOpenMainWorkspace {
                        openWindow(id: "main-workspace")
                    }
                    MacWindowActivationHelper.configureMainWorkspaceWindowCloseToResident(store: store)
                }
                #endif
        } else {
        ZStack {
            Group {
                #if os(macOS)
                macUnifiedWorkspace(languageID: activeLanguageID)
                #else
                iosSystemTabShell(languageID: activeLanguageID)
                #endif
            }
        .onChange(of: selectedTab) { oldTab, newTab in
            guard oldTab != newTab else { return }
            // Reset only the departed subpage-capable tab (never reset `.connect` and never recreate `newTab`
            // mid-transition, which on iPadOS would discard UITabBarController's floating top-bar safeAreaInsets!).
            guard oldTab != .connect else { return }
            var resetTx = Transaction()
            resetTx.disablesAnimations = true
            withTransaction(resetTx) {
                tabResetTokens[oldTab, default: 0] &+= 1
            }
        }
        #if !os(macOS)
        .onChange(of: horizontalSizeClass) { _, _ in
            if !usesTabletSidebarTabs && selectedTab == .toolbox {
                selectedTab = .connect
            }
        }
        .onChange(of: verticalSizeClass) { _, _ in
            if !usesTabletSidebarTabs && selectedTab == .toolbox {
                selectedTab = .connect
            }
        }
        .onChange(of: store.pendingIOSTabName) { _, nextName in
            guard let nextName, let target = SuperRayTab(rawValue: nextName) else { return }
            if target == .toolbox && !usesTabletSidebarTabs {
                selectedTab = .settings
            } else if selectedTab != target {
                selectedTab = target
            }
            store.pendingIOSTabName = nil
        }
        .background {
            ipadHardwareKeyboardShortcutCommands
        }
        .onDrop(
            of: [.fileURL, .image, .url, .utf8PlainText, .plainText],
            isTargeted: $isGlobalDropTargeted
        ) { providers in
            handleGlobalDropProviders(providers)
        }
        .overlay {
            if isGlobalDropTargeted {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.16 : 0.10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .strokeBorder(
                                    SuperRayBrandPalette.themeBlueLight,
                                    style: StrokeStyle(lineWidth: 2.5, dash: [10, 6])
                                )
                        }
                        .padding(10)

                    VStack(spacing: 8) {
                        Image(systemName: "arrow.down.doc.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        Text(tr("松手即可导入节点、订阅、分流规则、二维码截图或 .superray 配置包"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(AppTheme.elevatedCardFill(for: colorScheme))
                            .shadow(color: Color.black.opacity(0.18), radius: 18, x: 0, y: 6)
                    )
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .sheet(item: $bindableStore.pendingIOSModalAction) { action in
            switch action {
            case .createManualNode:
                ServerDetailSheet(existingNode: nil)
                    .environment(store)
            case .createLoadBalancer:
                LoadBalancerEditorSheet(existingNode: nil)
                    .environment(store)
            case .editNode(let node):
                if node.kind == .loadBalancer {
                    LoadBalancerEditorSheet(existingNode: node)
                        .environment(store)
                } else {
                    ServerDetailSheet(existingNode: node)
                        .environment(store)
                }
            case .qrScanner:
                QRScannerSheet { scanned in
                    Task { await store.importScannedQRText(scanned) }
                }
                .environment(store)
            case .manageTrafficPlans:
                TrafficQuotaManagementSheet()
                    .environment(store)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if isUnlicensedLocked {
                frostedUnlicensedNoticePill
                    .padding(.top, 4)
                    .padding(.bottom, 2)
            }
        }
        #endif
        .overlay(alignment: .top) {
            if let banner = store.bannerMessage {
                FloatingGlassBanner(notice: banner)
                    .padding(.top, 12)
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $bindableStore.showingLicenseGateSheet) {
            AppStoreLicenseGateSheet()
                .environment(store)
        }
        .sheet(item: $bindableStore.activeShortcutIssue) { issue in
            ShortcutConnectionIssueSheet(issue: issue) {
                selectedTab = .servers
            }
            .environment(store)
        }
        .sheet(item: $bindableStore.activeConnectionDiagnosis) { report in
            ConnectionFaultDiagnosisSheet(report: report) {
                selectedTab = .servers
            }
            .environment(store)
        }
        .sheet(item: $bindableStore.pendingAppUpdateRelease) { release in
            AppVersionUpdatePromptSheet(release: release)
                .environment(store)
        }
        .sheet(isPresented: $bindableStore.showingOpenSourceComponentsSheet) {
            OpenSourceComponentsSheet()
        }
            .onAppear {
                store.consumePendingShortcutIssueIfNeeded()
            }

            if store.showingToolDisclaimerModal {
                FirstLaunchToolDisclaimerOverlay(isMandatoryGate: false)
                    .id(activeLanguageID)
                    .environment(store)
                    .environment(\.locale, store.preferences.language.resolvedLocale)
                    .zIndex(999)
                    .transition(.opacity)
            }
        }
        }
    }

    private var frostedUnlicensedNoticePill: some View {
        Button {
            store.showingLicenseGateSheet = true
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.orange)

                Text(tr("未激活正版授权"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineLimit(1)

                Text(tr("解锁"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight))
            }
            .padding(.leading, 11)
            .padding(.trailing, 5)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.88 : 0.94))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.8)
                    }
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 8, x: 0, y: 2)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func tabContentIdentity(for tab: SuperRayTab, languageID: String) -> String {
        "\(tab.rawValue)-\(languageID)-\(tabResetTokens[tab, default: 0])"
    }

    // MARK: - iOS / iPadOS / iPhone Duo TabView Shell

    #if !os(macOS)
    @ViewBuilder
    private func adaptiveTabLabel(for tab: SuperRayTab) -> some View {
        Label {
            Text(tab.title)
        } icon: {
            if usesTabletSidebarTabs, let uniformIcon = Self.regularNormalizedSidebarIcons[tab] {
                Image(uiImage: uniformIcon)
            } else if tab == .settings {
                Image(uiImage: verticalSizeClass == .compact ? Self.landscapeOutlinedGearIcon : Self.portraitOutlinedGearIcon)
            } else {
                Image(systemName: tab.icon)
            }
        }
    }

    private func iosSystemTabShell(languageID: String) -> some View {
        TabView(selection: $selectedTab) {
            Tab(value: .connect) {
                ConnectDashboardView(
                    onNavigateToServers: { selectedTab = .servers },
                    onNavigateToRouting: { selectedTab = .routing }
                )
                .id(tabContentIdentity(for: .connect, languageID: languageID))
            } label: {
                adaptiveTabLabel(for: .connect)
            }

            Tab(value: .servers) {
                ServersView()
                    .id(tabContentIdentity(for: .servers, languageID: languageID))
            } label: {
                adaptiveTabLabel(for: .servers)
            }

            Tab(value: .routing) {
                RoutingView()
                    .id(tabContentIdentity(for: .routing, languageID: languageID))
            } label: {
                adaptiveTabLabel(for: .routing)
            }

            if usesTabletSidebarTabs {
                Tab(value: .toolbox) {
                    MobileNetworkToolboxRootView()
                        .id(tabContentIdentity(for: .toolbox, languageID: languageID))
                } label: {
                    adaptiveTabLabel(for: .toolbox)
                }
            }

            Tab(value: .settings) {
                SettingsView()
                    .id(tabContentIdentity(for: .settings, languageID: languageID))
            } label: {
                adaptiveTabLabel(for: .settings)
            }
        }
        .id(languageID)
        .tabViewStyle(.sidebarAdaptable)
    }

    // MARK: - iPad Magic Keyboard Shortcuts & Split-View Drag-and-Drop Handler

    @ViewBuilder
    private var ipadHardwareKeyboardShortcutCommands: some View {
        Group {
            Button(tr("切换代理连接")) {
                Task { await store.toggleConnection() }
            }
            .keyboardShortcut("k", modifiers: .command)

            Button(tr("手动创建节点")) {
                selectedTab = .servers
                store.pendingIOSModalAction = .createManualNode
            }
            .keyboardShortcut("n", modifiers: .command)

            Button(tr("创建负载均衡节点")) {
                selectedTab = .servers
                store.pendingIOSModalAction = .createLoadBalancer
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button(tr("从剪贴板导入")) {
                Task { await store.importFromClipboard() }
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])

            Button(tr("节点延迟测速")) {
                if selectedTab == .servers {
                    store.pingNodes(store.nodes)
                } else {
                    store.pingSelectedNodeQuick()
                }
            }
            .keyboardShortcut("r", modifiers: .command)

            Button(SuperRayTab.connect.title) { selectedTab = .connect }
                .keyboardShortcut("1", modifiers: .command)

            Button(SuperRayTab.servers.title) { selectedTab = .servers }
                .keyboardShortcut("2", modifiers: .command)

            Button(SuperRayTab.routing.title) { selectedTab = .routing }
                .keyboardShortcut("3", modifiers: .command)

            Button(usesTabletSidebarTabs ? SuperRayTab.toolbox.title : SuperRayTab.settings.title) {
                selectedTab = usesTabletSidebarTabs ? .toolbox : .settings
            }
            .keyboardShortcut("4", modifiers: .command)

            if usesTabletSidebarTabs {
                Button(SuperRayTab.settings.title) { selectedTab = .settings }
                    .keyboardShortcut("5", modifiers: .command)
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func handleGlobalDropProviders(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        var accepted = false

        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let resolvedURL: URL? = {
                        if let u = item as? URL { return u }
                        if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
                        return nil
                    }()
                    guard let fileURL = resolvedURL else { return }
                    let ext = fileURL.pathExtension.lowercased()
                    if ["png", "jpg", "jpeg", "heic", "webp"].contains(ext),
                       let imgData = try? Data(contentsOf: fileURL) {
                        let qrCodes = QRImageDecodeHelper.decodePayloads(from: imgData)
                        if !qrCodes.isEmpty {
                            Task { @MainActor in
                                await store.importScannedQRText(qrCodes.joined(separator: "\n"))
                            }
                            return
                        }
                    }
                    Task { @MainActor in
                        await store.importFromLocalFileURL(fileURL)
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    let qrCodes = QRImageDecodeHelper.decodePayloads(from: data)
                    Task { @MainActor in
                        if !qrCodes.isEmpty {
                            await store.importScannedQRText(qrCodes.joined(separator: "\n"))
                        } else {
                            store.showBanner(tr("未在拖入的图片中识别到有效的节点或订阅二维码"), tone: .error)
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    let resolvedURL: URL? = {
                        if let u = item as? URL { return u }
                        if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
                        return nil
                    }()
                    guard let url = resolvedURL else { return }
                    let raw = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task { @MainActor in
                        if raw.lowercased().hasPrefix("superray://") {
                            await store.handleIncomingURL(url)
                        } else if raw.lowercased().hasPrefix("https://") || raw.lowercased().hasPrefix("http://") {
                            let host = url.host ?? tr("订阅源")
                            await store.addOrUpdateSubscription(SubscriptionSource(name: host, url: raw), refreshNow: true)
                        } else {
                            await store.importShareText(raw)
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier)
                || provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                accepted = true
                let typeID = provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier)
                    ? UTType.utf8PlainText.identifier
                    : UTType.plainText.identifier
                provider.loadDataRepresentation(forTypeIdentifier: typeID) { data, _ in
                    guard let data,
                          let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !text.isEmpty else {
                        return
                    }
                    Task { @MainActor in
                        if !text.contains("\n"),
                           (text.lowercased().hasPrefix("https://") || text.lowercased().hasPrefix("http://")) {
                            let host = URL(string: text)?.host ?? tr("订阅源")
                            await store.addOrUpdateSubscription(SubscriptionSource(name: host, url: text), refreshNow: true)
                        } else {
                            await store.importShareText(text)
                        }
                    }
                }
            }
        }

        return accepted
    }
    #endif

    // MARK: - macOS Unified Single-Canvas Adaptive Workspace
    // Dedicated 46pt top window header band reserves 100% clear space for macOS traffic-light buttons (0% card overlap!).

    #if os(macOS)
    private func macUnifiedWorkspace(languageID: String) -> some View {
        @Bindable var bindableStore = store

        return GeometryReader { geo in
            let autoCompact = geo.size.width < 920
            let isExpanded = !autoCompact && !macRailManuallyCollapsed
            let railWidth: CGFloat = isExpanded ? 216 : 70

            VStack(spacing: 0) {
                // Dedicated 46pt Top Window Control Strip (macOS 🔴 🟡 🟢 Traffic Lights sit cleanly in x: 14..82, y: 10..28)
                macTopWindowControlStrip(isExpanded: isExpanded, canToggleCollapse: !autoCompact)
                    .frame(height: 46)

                // Main Workspace Strictly Below y = 46pt (Left Card & Right Stage aligned on identical top horizon!)
                HStack(alignment: .top, spacing: 0) {
                    macInPageAdaptiveRail(isExpanded: isExpanded)
                        .frame(width: railWidth)
                        .padding(.leading, 16)
                        .padding(.bottom, 16)

                    Group {
                        switch selectedTab {
                        case .connect:
                            MacProConnectDashboardView(
                                onNavigateToServers: { selectedTab = .servers },
                                onNavigateToRouting: { selectedTab = .routing },
                                onNavigateToSettings: { selectedTab = .settings },
                                onNavigateToToolbox: { selectedTab = .toolbox }
                            )
                        case .servers:
                            ServersView()
                        case .routing:
                            RoutingView()
                        case .toolbox:
                            MacNetworkToolboxView()
                        case .settings:
                            SettingsView()
                        }
                    }
                    .id(tabContentIdentity(for: selectedTab, languageID: languageID))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background {
                CosmicBreathingBackground(
                    status: store.connectionStatus,
                    isSynthesizing: store.isPinging
                )
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.86), value: isExpanded)
            .onAppear {
                store.syncMacDockIcon(isDarkAppearance: colorScheme == .dark)
                MacWindowActivationHelper.registerOpenMainWorkspace {
                    openWindow(id: "main-workspace")
                }
                MacWindowActivationHelper.configureMainWorkspaceWindowCloseToResident(store: store)
            }
            .onChange(of: store.preferences.selectedIcon) { _, _ in
                store.syncMacDockIcon(isDarkAppearance: colorScheme == .dark)
            }
            .onChange(of: store.pendingMacTabRequest) { _, requested in
                guard let requested else { return }
                let target: SuperRayTab = {
                    switch requested {
                    case .connect: return .connect
                    case .servers: return .servers
                    case .routing: return .routing
                    case .toolbox: return .toolbox
                    case .settings: return .settings
                    }
                }()
                if selectedTab != target {
                    selectedTab = target
                }
                store.pendingMacTabRequest = nil
            }
            .sheet(item: $bindableStore.pendingMacModalAction) { action in
                switch action {
                case .createManualNode:
                    ServerDetailSheet(existingNode: nil)
                        .environment(store)
                case .createLoadBalancer:
                    LoadBalancerEditorSheet(existingNode: nil)
                        .environment(store)
                case .createSubscription:
                    SubscriptionSheet(existingSource: nil)
                        .environment(store)
                case .editNode(let node):
                    if node.kind == .loadBalancer {
                        LoadBalancerEditorSheet(existingNode: node)
                            .environment(store)
                    } else {
                        ServerDetailSheet(existingNode: node)
                            .environment(store)
                    }
                case .shareNode(let node):
                    NodeShareExportSheet(node: node)
                        .environment(store)
                case .pickRoutingRegions:
                    RegionMultiPickerSheet(
                        initialCodes: store.routing.normalizedRegions,
                        policy: store.routing.regionPolicy
                    ) { updatedCodes in
                        store.routing.selectedRegionCodes = GeoIPRegionCatalog.normalizeCodes(updatedCodes)
                        store.savePersistedState()
                        if store.connectionStatus == .connected {
                            Task { await store.reapplyRoutingChanges() }
                        }
                    }
                    .environment(store)
                case .manageNetworkAutomation:
                    SmartNetworkAutomationSheet()
                        .environment(store)
                case .manageTrafficPlans(let preselectedNodeID):
                    TrafficQuotaManagementSheet(preselectedNodeID: preselectedNodeID)
                        .environment(store)
                case .updateGeodata:
                    GeodataUpdateSheet()
                        .environment(store)
                }
            }
            .confirmationDialog(
                tr("确认删除当前选中的节点？"),
                isPresented: $bindableStore.confirmDeleteSelectedNodeOnMac,
                titleVisibility: .visible
            ) {
                if let node = store.selectedNode {
                    Button(trFormat("删除「%@」", node.name), role: .destructive) {
                        store.deleteNode(node.id)
                    }
                }
                Button(tr("取消"), role: .cancel) {}
            }
        }
        .ignoresSafeArea()
    }

    private func macTopWindowControlStrip(isExpanded: Bool, canToggleCollapse: Bool) -> some View {
        HStack(spacing: 10) {
            // Clear reserved safe zone for macOS native 🔴 🟡 🟢 window buttons (x: 0..84)
            Color.clear
                .frame(width: 84, height: 46)

            if canToggleCollapse {
                Button {
                    macRailManuallyCollapsed.toggle()
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.82))
                        .frame(width: 30, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.82 : 0.88))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                }
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(isExpanded ? tr("收起导航栏") : tr("展开导航栏"))
            }

            Spacer(minLength: 16)

            // Quiet single-line runtime status pill + optional unlicensed unlock pill + Resident Menu Bar quick trigger
            HStack(spacing: 8) {
                if !store.licenseManager.state.isAuthorizedToUseCore && store.licenseManager.state != .checking {
                    frostedUnlicensedNoticePill
                }

                let isPausedIdle = store.isConnectionPaused && store.connectionStatus == .disconnected

                HStack(spacing: 6) {
                    Circle()
                        .fill(isPausedIdle ? Color.orange : AppTheme.statusColor(for: store.connectionStatus))
                        .frame(width: 6.5, height: 6.5)

                    Text(isPausedIdle ? tr("已暂停") : store.connectionStatus.localizedTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.85))
                        .lineLimit(1)

                    if store.connectionStatus == .connected, let port = store.activeLocalSocksPort {
                        Text("· 127.0.0.1:\(port)")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 4.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.82 : 0.88))
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                        }
                )

                Button {
                    if !store.preferences.showMenuBarExtra {
                        store.preferences.showMenuBarExtra = true
                        store.savePersistedState()
                    }
                    MacStatusBarResidentController.shared.showPopoverFromStatusBar()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "menubar.arrow.up.rectangle")
                            .font(.system(size: 11.5, weight: .medium))
                        Text(tr("常驻栏"))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.82 : 0.88))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tr("打开右上角状态栏常驻快捷控制面板"))
            }
            .padding(.trailing, 24)
        }
    }

    private func macInPageAdaptiveRail(isExpanded: Bool) -> some View {
        VStack(alignment: isExpanded ? .leading : .center, spacing: 10) {
            // In-Card Brand Header (Starts cleanly below y = 46pt — zero overlap with traffic lights!)
            HStack(spacing: 8) {
                if isExpanded {
                    SuperRayWordmarkView(status: store.connectionStatus, height: 23)
                        .padding(.leading, 6)
                    Spacer(minLength: 0)
                } else {
                    SuperRayMarkView(status: store.connectionStatus, width: 27)
                }
            }
            .frame(height: 34)
            .padding(.horizontal, isExpanded ? 6 : 0)
            .padding(.top, 2)

            // 5 Adaptive In-Page Navigation Items (Constant font weight = zero glyph drift or zoom on click!)
            VStack(spacing: 6) {
                ForEach(SuperRayTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        if selectedTab == tab {
                            if tab != .connect {
                                tabResetTokens[tab, default: 0] &+= 1
                            }
                        } else {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: tab.icon)
                                .environment(\.symbolVariants, .none)
                                .font(.system(size: tab.macRailOpticalIconSize, weight: .medium))
                                .foregroundStyle(isSelected ? SuperRayBrandPalette.themeBlueLight : Color.primary.opacity(0.75))
                                .frame(width: 22, height: 22)

                            if isExpanded {
                                Text(tab.title)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                    .lineLimit(1)

                                Spacer(minLength: 4)

                                if tab == .servers && !store.nodes.isEmpty {
                                    Text("\(store.nodes.count)")
                                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .padding(.horizontal, 6.5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                }
                            }
                        }
                        .padding(.horizontal, isExpanded ? 12 : 0)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(
                                        colorScheme == .dark
                                            ? Color.white.opacity(0.11)
                                            : SuperRayBrandPalette.themeBlueLight.opacity(0.12)
                                    )
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(
                                                colorScheme == .dark
                                                    ? Color.white.opacity(0.10)
                                                    : SuperRayBrandPalette.themeBlueLight.opacity(0.18),
                                                lineWidth: 0.75
                                            )
                                    }
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }

            Spacer(minLength: 10)

            // Bottom Mini Runtime Telemetry Card inside Rail (Strictly single-line, zero wrap!)
            macRailBottomStatusCard(isExpanded: isExpanded)
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.72)
                        : Color.white.opacity(0.80)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.26 : 0.04),
                    radius: 14,
                    x: 0,
                    y: 5
                )
        }
    }

    @ViewBuilder
    private func macRailBottomStatusCard(isExpanded: Bool) -> some View {
        let connected = store.connectionStatus == .connected
        if isExpanded {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(AppTheme.statusColor(for: store.connectionStatus))
                        .frame(width: 7.5, height: 7.5)
                    Text(store.connectionStatus.localizedTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                }

                if connected {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("↓ \(TrafficFormatter.formatSpeed(store.telemetry.downlinkRateBytesPerSec))")
                            .lineLimit(1)
                        Text("↑ \(TrafficFormatter.formatSpeed(store.telemetry.uplinkRateBytesPerSec))")
                            .lineLimit(1)
                    }
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)

                    if let socksPort = store.activeLocalSocksPort {
                        Button {
                            PlatformClipboard.setString("127.0.0.1:\(socksPort)")
                            store.showBanner(tr("已复制本地代理地址"), tone: .success)
                        } label: {
                            HStack(spacing: 4) {
                                Text("SOCKS5 :\(socksPort)")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10))
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text("SuperRay v\(SuperRayConstants.appVersion)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(11)
            .background {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            }
        } else {
            Button {
                Task { await store.toggleConnection() }
            } label: {
                Circle()
                    .fill(AppTheme.statusColor(for: store.connectionStatus))
                    .frame(width: 10, height: 10)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
            }
            .buttonStyle(.plain)
            .help(store.connectionStatus.localizedTitle)
        }
    }
    #endif

    #if canImport(UIKit)
    private static func makeOutlinedTabIcon(
        systemName: String,
        pointSize: CGFloat,
        weight: UIImage.SymbolWeight,
        scale: UIImage.SymbolScale
    ) -> UIImage {
        let config = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight, scale: scale)
        guard let symbol = UIImage(systemName: systemName, withConfiguration: config) else {
            return UIImage()
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        format.opaque = false

        let source = symbol.withTintColor(.black, renderingMode: .alwaysOriginal)
        var rendered = UIGraphicsImageRenderer(size: symbol.size, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: symbol.size))
        }

        if let baseline = symbol.baselineOffsetFromBottom {
            rendered = rendered.withBaselineOffset(fromBottom: baseline)
        }

        return rendered
            .withAlignmentRectInsets(symbol.alignmentRectInsets)
            .withRenderingMode(.alwaysTemplate)
    }

    /// Renders every iPad Sidebar navigation icon onto an identical `23×23pt` `@3x` square template canvas,
    /// cropping each SF Symbol to its true visible alpha-ink bounding box and aspect-fitting it to a calibrated
    /// optical target dimension so all 5 left-sidebar icons have 100% uniform visual size and center alignment.
    private static func makeOpticallyNormalizedSidebarIcon(for tab: SuperRayTab) -> UIImage {
        let canvasPt: CGFloat = 23.0
        // Calibrate by visual area (`sqrt(w * h)` / ink density) so wide glyphs (`pointer.arrow.ipad.rays`),
        // solid circles (`bolt.horizontal.circle.fill`), 3D axes (`move.3d`), `cube`, and `gearshape` look identical in size!
        let targetOpticalAreaSidePt: CGFloat = {
            switch tab {
            case .connect: return 18.0   // Solid filled circle has higher visual mass
            case .servers: return 17.8   // Wide multi-part glyph with outer rays
            case .routing: return 18.2   // 3D orthogonal axes
            case .toolbox: return 18.3   // Outlined 3D cube
            case .settings: return 18.4  // Outlined gear
            }
        }()

        let hiResConfig = UIImage.SymbolConfiguration(pointSize: 40, weight: .medium, scale: .medium)
        guard let rawSymbol = UIImage(systemName: tab.icon, withConfiguration: hiResConfig) else {
            return UIImage()
        }
        let tintedSource = rawSymbol.withTintColor(.black, renderingMode: .alwaysOriginal)

        // Step 1: Render via native UIKit `UIGraphicsImageRenderer` (100% upright coordinates) and find tight ink box
        let probeFormat = UIGraphicsImageRendererFormat()
        probeFormat.scale = 3.0
        probeFormat.opaque = false
        let padPt: CGFloat = 6.0
        let probeSizePt = CGSize(width: rawSymbol.size.width + padPt * 2, height: rawSymbol.size.height + padPt * 2)
        let probeUI = UIGraphicsImageRenderer(size: probeSizePt, format: probeFormat).image { _ in
            tintedSource.draw(in: CGRect(origin: CGPoint(x: padPt, y: padPt), size: rawSymbol.size))
        }

        guard let fullCG = probeUI.cgImage else {
            return tintedSource.withRenderingMode(.alwaysTemplate)
        }

        let probeW = fullCG.width
        let probeH = fullCG.height
        var rawBytes = [UInt8](repeating: 0, count: probeW * probeH * 4)
        guard let readCtx = CGContext(
            data: &rawBytes,
            width: probeW,
            height: probeH,
            bitsPerComponent: 8,
            bytesPerRow: probeW * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return tintedSource.withRenderingMode(.alwaysTemplate)
        }
        readCtx.draw(fullCG, in: CGRect(x: 0, y: 0, width: probeW, height: probeH))

        var minX = probeW, minY = probeH, maxX = -1, maxY = -1
        for y in 0..<probeH {
            let rowBase = y * probeW * 4
            for x in 0..<probeW {
                if rawBytes[rowBase + x * 4 + 3] > 16 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }

        guard maxX >= minX, maxY >= minY,
              let croppedCG = fullCG.cropping(to: CGRect(
                  x: minX,
                  y: minY,
                  width: maxX - minX + 1,
                  height: maxY - minY + 1
              )) else {
            return tintedSource.withRenderingMode(.alwaysTemplate)
        }

        // Step 2: Normalize by geometric mean (`sqrt(inkW * inkH)`) with a max-span cap so wide/tall glyphs
        // match square glyphs in true optical size, centered at `(canvasPt/2, canvasPt/2)`
        let inkW = CGFloat(croppedCG.width)
        let inkH = CGFloat(croppedCG.height)
        let geomSidePx = sqrt(inkW * inkH)
        let areaScale = targetOpticalAreaSidePt / max(1, geomSidePx)
        let maxAllowedSpanPt: CGFloat = 20.2
        let capScale = maxAllowedSpanPt / max(inkW, inkH)
        let fitScale = min(areaScale, capScale)

        let destW = inkW * fitScale
        let destH = inkH * fitScale
        let destRect = CGRect(
            x: (canvasPt - destW) * 0.5,
            y: (canvasPt - destH) * 0.5,
            width: destW,
            height: destH
        )

        let outFormat = UIGraphicsImageRendererFormat()
        outFormat.scale = 3.0
        outFormat.opaque = false

        let croppedUI = UIImage(cgImage: croppedCG, scale: 3.0, orientation: .up)
        let normalized = UIGraphicsImageRenderer(
            size: CGSize(width: canvasPt, height: canvasPt),
            format: outFormat
        ).image { _ in
            croppedUI.draw(in: destRect)
        }

        return normalized.withRenderingMode(.alwaysTemplate)
    }
    #endif
}
