#if os(macOS)
import AppKit
import Observation
import SwiftUI

// MARK: - Window Activation & Close-to-Resident Background Helper

@MainActor
enum MacWindowActivationHelper {
    private static var openMainWorkspaceClosure: (() -> Void)?
    private static weak var hookedWorkspaceWindow: NSWindow?
    private static var closeButtonHandler: MacWindowCloseInterceptTarget?

    static func registerOpenMainWorkspace(_ action: @escaping () -> Void) {
        openMainWorkspaceClosure = action
    }

    static func primaryWorkspaceWindow() -> NSWindow? {
        let aboutWin = MacAboutWindowController.shared.windowRef
        return NSApplication.shared.windows.first { window in
            window !== aboutWin
                && window.canBecomeMain
                && !window.isSheet
                && window.sheetParent == nil
                && !window.className.contains("StatusBar")
                && !window.className.contains("NSPopover")
                && !window.className.contains("NSMenu")
        }
    }

    static var isMainWorkspaceVisible: Bool {
        guard let window = primaryWorkspaceWindow() else { return false }
        return window.isVisible && !window.isMiniaturized
    }

    static func bringMainWorkspaceToFront() {
        if NSApplication.shared.activationPolicy() != .regular {
            NSApplication.shared.setActivationPolicy(.regular)
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let window = primaryWorkspaceWindow() {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWorkspaceClosure?()
        }
    }

    static func hideMainWorkspaceToBackground(store: AppStore) {
        if !store.preferences.showMenuBarExtra {
            store.preferences.showMenuBarExtra = true
            store.savePersistedState()
        }
        MacStatusBarResidentController.shared.syncNow()
        if let window = primaryWorkspaceWindow() {
            window.orderOut(nil)
        }
    }

    static func configureMainWorkspaceWindowCloseToResident(store: AppStore) {
        DispatchQueue.main.async {
            guard let window = primaryWorkspaceWindow() else { return }
            window.tabbingMode = .disallowed
            guard hookedWorkspaceWindow !== window else { return }
            hookedWorkspaceWindow = window

            if let closeBtn = window.standardWindowButton(.closeButton) {
                let handler = MacWindowCloseInterceptTarget { [weak window] in
                    guard let window else { return }
                    if window.attachedSheet != nil {
                        window.performClose(nil)
                        return
                    }
                    if !store.hasAcceptedFirstLaunchDisclaimer {
                        NSApplication.shared.terminate(nil)
                        return
                    }
                    hideMainWorkspaceToBackground(store: store)
                }
                closeButtonHandler = handler
                closeBtn.target = handler
                closeBtn.action = #selector(MacWindowCloseInterceptTarget.handleCloseClick(_:))
            }
        }
    }
}

@MainActor
private final class MacWindowCloseInterceptTarget: NSObject {
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    @objc func handleCloseClick(_ sender: Any?) {
        onClose()
    }
}

// MARK: - Dedicated Apple Liquid Glass "关于 SuperRay" Window

@MainActor
final class MacAboutWindowController: NSObject {
    static let shared = MacAboutWindowController()

    private var window: NSWindow?
    var windowRef: NSWindow? { window }

    func show(store: AppStore) {
        if let existing = window {
            let root = MacAboutSuperRayView(onClose: { [weak existing] in
                existing?.orderOut(nil)
            })
            .environment(store)
            .environment(\.locale, store.preferences.language.resolvedLocale)
            .preferredColorScheme(store.preferences.appearanceMode.preferredColorScheme)
            existing.contentView = NSHostingView(rootView: root)
            existing.title = tr("关于 SuperRay")
            NSApplication.shared.activate(ignoringOtherApps: true)
            existing.center()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 475),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.tabbingMode = .disallowed
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.title = tr("关于 SuperRay")

        let root = MacAboutSuperRayView(onClose: { [weak win] in
            win?.orderOut(nil)
        })
        .environment(store)
        .environment(\.locale, store.preferences.language.resolvedLocale)
        .preferredColorScheme(store.preferences.appearanceMode.preferredColorScheme)

        win.contentView = NSHostingView(rootView: root)
        win.center()
        self.window = win

        NSApplication.shared.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }
}

private struct MacAboutSuperRayView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)

            // Official Brand Squircle App Icon + Vector Wordmark
            VStack(spacing: 12) {
                Image(store.preferences.selectedIcon.previewAssetName(for: colorScheme))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 78, height: 78)
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 12, x: 0, y: 5)

                SuperRayWordmarkView(status: .disconnected, height: 24)

                HStack(spacing: 8) {
                    Text("v\(SuperRayConstants.appVersion)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))

                    Button {
                        onClose()
                        MacWindowActivationHelper.bringMainWorkspaceToFront()
                        Task { await store.checkAppVersionUpdate(userInitiated: true) }
                    } label: {
                        Text(tr("检查更新"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onClose()
                        MacWindowActivationHelper.bringMainWorkspaceToFront()
                        store.showingOpenSourceComponentsSheet = true
                    } label: {
                        Text(tr("开源说明"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Official Info Table
            VStack(spacing: 0) {
                aboutInfoRow(label: tr("官方网站"), value: "https://superray.net", urlString: "https://superray.net")
                SurfaceDivider(leadingInset: 0)
                aboutInfoRow(label: tr("技术提供方"), value: "Dcom Group Limited", urlString: nil)
                SurfaceDivider(leadingInset: 0)
                aboutInfoRow(label: tr("用户反馈邮箱"), value: "service@superray.net", urlString: "mailto:service@superray.net")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
            )

            // Service Positioning & Privacy Statement
            Text(tr("本软件仅提供网络连接与协议分流管理能力，不提供任何节点、线路或数据中转服务。连接所需的服务器与传输过程均由您自行配置或向第三方获取，相关网络行为由您自行负责。软件一次性付费买断后均在本地运行，不收集、不存储，也绝不买卖或交易任何用户数据。"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .lineSpacing(2.5)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )

            Text("© Dcom Group Limited. All rights reserved.")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 6)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .frame(width: 440, height: 475)
        .background(AppTheme.canvasBackground(for: colorScheme))
    }

    private func aboutInfoRow(label: String, value: String, urlString: String?) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            Spacer()
            if let urlString, let url = URL(string: urlString) {
                Link(destination: url) {
                    HStack(spacing: 4) {
                        Text(value)
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                }
            } else {
                Text(value)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
            }
        }
        .padding(.vertical, 8.5)
    }
}

// MARK: - Top-Left Authoritative System Menu Bar (KVO-Guarded Against SwiftUI Default Menu Overwrites)

@MainActor
final class MacMainMenuController: NSObject, NSMenuDelegate {
    static let shared = MacMainMenuController()

    private weak var store: AppStore?
    private var customMainMenu: NSMenu?
    private var appSubmenu: NSMenu?
    private var connectionSubmenu: NSMenu?
    private var nodesSubmenu: NSMenu?
    private var routingSubmenu: NSMenu?
    private var keyEventMonitor: Any?
    private var mainMenuKVO: NSKeyValueObservation?
    private var isApplyingCustomMenu = false

    func configure(store: AppStore) {
        let alreadyConfigured = (self.store === store && customMainMenu != nil)
        self.store = store
        if !alreadyConfigured {
            rebuildTopLevelMenuBar()
        } else {
            enforceCustomMainMenuIfNeeded()
        }
        installStandardTextShortcutBridgeIfNeeded()
        installMainMenuKVOGuardIfNeeded()
    }

    func rebuildTopLevelMenuBar() {
        let rootMenu = NSMenu(title: "SuperRayMainMenu")
        rootMenu.autoenablesItems = false

        // 1. SuperRay Application Menu (Leftmost bold application menu)
        let appItem = NSMenuItem(title: "SuperRay", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "SuperRay")
        appMenu.delegate = self
        appMenu.autoenablesItems = false
        appItem.submenu = appMenu
        rootMenu.addItem(appItem)
        self.appSubmenu = appMenu

        // 2. 连接 (Connection Lifecycle: Start / Pause / Resume / Stop / Takeover Mode)
        let connTitle = tr("连接")
        let connItem = NSMenuItem(title: connTitle, action: nil, keyEquivalent: "")
        let connMenu = NSMenu(title: connTitle)
        connMenu.delegate = self
        connMenu.autoenablesItems = false
        connItem.submenu = connMenu
        rootMenu.addItem(connItem)
        self.connectionSubmenu = connMenu

        // 3. 节点 (Node Management: Add / Import / Switch / Edit / Share / Traffic Plan / Speed Test)
        let nodesTitle = tr("节点")
        let nodesItem = NSMenuItem(title: nodesTitle, action: nil, keyEquivalent: "")
        let nodesMenu = NSMenu(title: nodesTitle)
        nodesMenu.delegate = self
        nodesMenu.autoenablesItems = false
        nodesItem.submenu = nodesMenu
        rootMenu.addItem(nodesItem)
        self.nodesSubmenu = nodesMenu

        // 4. 分流 (Routing Modes, Region Selection & Engineering Toolbox)
        let routingTitle = tr("分流")
        let routingItem = NSMenuItem(title: routingTitle, action: nil, keyEquivalent: "")
        let routingMenu = NSMenu(title: routingTitle)
        routingMenu.delegate = self
        routingMenu.autoenablesItems = false
        routingItem.submenu = routingMenu
        rootMenu.addItem(routingItem)
        self.routingSubmenu = routingMenu

        populateAppMenu(appMenu)
        populateConnectionMenu(connMenu)
        populateNodesMenu(nodesMenu)
        populateRoutingMenu(routingMenu)

        self.customMainMenu = rootMenu
        applyAuthoritativeMainMenu(rootMenu)
    }

    private func applyAuthoritativeMainMenu(_ menu: NSMenu) {
        guard !isApplyingCustomMenu else { return }
        isApplyingCustomMenu = true
        defer { isApplyingCustomMenu = false }

        NSApplication.shared.windowsMenu = nil
        NSApplication.shared.helpMenu = nil
        NSApplication.shared.servicesMenu = nil
        if NSApplication.shared.mainMenu !== menu {
            NSApplication.shared.mainMenu = menu
        }
    }

    func enforceCustomMainMenuIfNeeded() {
        guard let customMainMenu else { return }
        if NSApplication.shared.mainMenu !== customMainMenu {
            applyAuthoritativeMainMenu(customMainMenu)
        }
        if customMainMenu.items.count >= 4 {
            customMainMenu.items[0].title = "SuperRay"
            customMainMenu.items[0].submenu?.title = "SuperRay"
            customMainMenu.items[1].title = tr("连接")
            customMainMenu.items[1].submenu?.title = tr("连接")
            customMainMenu.items[2].title = tr("节点")
            customMainMenu.items[2].submenu?.title = tr("节点")
            customMainMenu.items[3].title = tr("分流")
            customMainMenu.items[3].submenu?.title = tr("分流")
        }
    }

    private func installMainMenuKVOGuardIfNeeded() {
        guard mainMenuKVO == nil else { return }
        // Immediately intercept any attempt by SwiftUI's internal AppMenus pass to restore File/Edit/View/Window/Help
        mainMenuKVO = NSApplication.shared.observe(\.mainMenu, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isApplyingCustomMenu, let target = self.customMainMenu else { return }
                if NSApplication.shared.mainMenu !== target {
                    self.applyAuthoritativeMainMenu(target)
                }
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === appSubmenu {
            populateAppMenu(menu)
        } else if menu === connectionSubmenu {
            populateConnectionMenu(menu)
        } else if menu === nodesSubmenu {
            populateNodesMenu(menu)
        } else if menu === routingSubmenu {
            populateRoutingMenu(menu)
        }
    }

    // MARK: - Dynamic Menu Item Builders

    private func makeItem(
        title: String,
        action: Selector?,
        target: AnyObject? = nil,
        key: String = "",
        modifiers: NSEvent.ModifierFlags = [.command],
        enabled: Bool = true,
        checked: Bool = false,
        representedObject: Any? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty {
            item.keyEquivalentModifierMask = modifiers
        }
        item.target = target ?? self
        item.isEnabled = enabled
        item.state = checked ? .on : .off
        item.representedObject = representedObject
        return item
    }

    private func populateAppMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let accepted = store?.hasAcceptedFirstLaunchDisclaimer ?? false

        menu.addItem(makeItem(title: tr("关于 SuperRay"), action: #selector(handleShowAbout)))
        menu.addItem(makeItem(title: tr("检查版本更新…"), action: #selector(handleCheckForUpdates), enabled: accepted))
        menu.addItem(makeItem(title: tr("App Store 正版授权…"), action: #selector(handleShowLicenseGate), enabled: accepted))
        menu.addItem(.separator())
        menu.addItem(makeItem(title: tr("设置…"), action: #selector(handleOpenSettings), key: ",", enabled: accepted))
        menu.addItem(makeItem(title: tr("流量统计与套餐设置…"), action: #selector(handleOpenTrafficPlans), enabled: accepted))
        menu.addItem(makeItem(title: tr("更新 GeoIP 路由数据库…"), action: #selector(handleOpenGeodataUpdater), enabled: accepted))
        menu.addItem(.separator())

        if accepted && MacWindowActivationHelper.isMainWorkspaceVisible {
            menu.addItem(makeItem(
                title: tr("收起窗口至后台常驻"),
                action: #selector(handleCloseWindowToBackground),
                key: "w"
            ))
        } else {
            menu.addItem(makeItem(
                title: tr("打开 SuperRay 主窗口"),
                action: #selector(handleShowMainWindow),
                key: "0"
            ))
        }

        menu.addItem(makeItem(
            title: tr("隐藏 SuperRay"),
            action: #selector(NSApplication.hide(_:)),
            target: NSApplication.shared,
            key: "h"
        ))
        menu.addItem(makeItem(
            title: tr("隐藏其他"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            target: NSApplication.shared,
            key: "h",
            modifiers: [.command, .option]
        ))
        menu.addItem(makeItem(
            title: tr("全部显示"),
            action: #selector(NSApplication.unhideAllApplications(_:)),
            target: NSApplication.shared
        ))
        menu.addItem(.separator())
        menu.addItem(makeItem(title: tr("退出 SuperRay"), action: #selector(handleQuitApp), key: "q"))
    }

    private func populateConnectionMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let store else { return }
        guard store.hasAcceptedFirstLaunchDisclaimer else {
            menu.addItem(makeItem(title: tr("首次使用前请先确认服务须知"), action: nil, enabled: false))
            menu.addItem(makeItem(title: tr("打开主窗口阅读并确认…"), action: #selector(handleShowMainWindow)))
            return
        }

        let status = store.connectionStatus
        let isConnected = status == .connected
        let isBusy = status == .connecting || status == .disconnecting
        let isPaused = store.isConnectionPaused && status == .disconnected

        let statusDesc: String = {
            if isConnected {
                let dl = TrafficFormatter.formatSpeed(store.telemetry.downlinkRateBytesPerSec)
                let ul = TrafficFormatter.formatSpeed(store.telemetry.uplinkRateBytesPerSec)
                return "\(tr("当前状态"))：\(tr("已连接"))  (↓ \(dl)  ↑ \(ul))"
            } else if isPaused {
                return "\(tr("当前状态"))：\(tr("已暂停"))"
            } else {
                return "\(tr("当前状态"))：\(status.localizedTitle)"
            }
        }()
        menu.addItem(makeItem(title: statusDesc, action: nil, enabled: false))

        let trafficSnap = store.activeTrafficSnapshotForCurrentSelection()
        let trafficSummary = trafficSnap.isUnlimited
            ? "\(trafficSnap.title)：\(TrafficFormatter.formatBytes(trafficSnap.usedBytes))（\(tr("无限流量"))）"
            : "\(trafficSnap.title)：\(TrafficFormatter.formatBytes(trafficSnap.usedBytes)) / \(TrafficFormatter.formatBytes(trafficSnap.limitBytes))"
        menu.addItem(makeItem(title: trafficSummary, action: #selector(handleOpenTrafficPlans)))

        menu.addItem(.separator())

        let primaryTitle: String = {
            if isConnected || status == .connecting {
                return tr("关闭连接")
            } else if isPaused {
                return tr("恢复连接")
            } else {
                return tr("启动连接")
            }
        }()
        menu.addItem(makeItem(
            title: primaryTitle,
            action: #selector(handleToggleConnection),
            key: "k",
            enabled: (!isBusy || status == .connecting) && (!store.nodes.isEmpty || isConnected)
        ))

        if isConnected {
            menu.addItem(makeItem(
                title: tr("暂停连接"),
                action: #selector(handlePauseOrResumeConnection),
                key: "p",
                modifiers: [.command, .shift]
            ))
            menu.addItem(makeItem(
                title: tr("重新连接"),
                action: #selector(handleReconnect),
                key: "k",
                modifiers: [.command, .shift]
            ))
        } else if isPaused {
            menu.addItem(makeItem(
                title: tr("取消暂停并保持关闭"),
                action: #selector(handleClearPauseState)
            ))
        } else {
            menu.addItem(makeItem(
                title: tr("暂停连接"),
                action: #selector(handlePauseOrResumeConnection),
                key: "p",
                modifiers: [.command, .shift],
                enabled: false
            ))
        }

        menu.addItem(.separator())

        let preset = store.activeMacTakeoverPreset
        menu.addItem(makeItem(
            title: tr("虚拟网卡模式 (utun)"),
            action: #selector(handleSelectUtunMode),
            checked: preset == .kernelUtun
        ))
        menu.addItem(makeItem(
            title: tr("系统全局代理模式"),
            action: #selector(handleSelectSystemProxyMode),
            checked: preset == .systemGlobalProxy
        ))
        menu.addItem(makeItem(
            title: tr("仅本地端口模式"),
            action: #selector(handleSelectLocalPortMode),
            checked: preset == .localPortsOnly
        ))

        menu.addItem(.separator())
        menu.addItem(makeItem(
            title: tr("复制终端代理命令"),
            action: #selector(handleCopyTerminalCommand),
            key: "c",
            modifiers: [.command, .shift]
        ))
    }

    private func populateNodesMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let store else { return }
        guard store.hasAcceptedFirstLaunchDisclaimer else {
            menu.addItem(makeItem(title: tr("首次使用前请先确认服务须知"), action: nil, enabled: false))
            menu.addItem(makeItem(title: tr("打开主窗口阅读并确认…"), action: #selector(handleShowMainWindow)))
            return
        }

        menu.addItem(makeItem(
            title: tr("手动新增节点…"),
            action: #selector(handleCreateManualNode),
            key: "n"
        ))
        menu.addItem(makeItem(
            title: tr("创建负载均衡节点…"),
            action: #selector(handleCreateLoadBalancer),
            key: "n",
            modifiers: [.command, .shift]
        ))
        menu.addItem(makeItem(
            title: tr("添加订阅链接…"),
            action: #selector(handleCreateSubscription),
            key: "n",
            modifiers: [.command, .option]
        ))
        menu.addItem(makeItem(
            title: tr("从剪贴板导入节点或订阅"),
            action: #selector(handleImportClipboard),
            key: "v",
            modifiers: [.command, .shift]
        ))
        menu.addItem(makeItem(
            title: tr("扫描屏幕二维码导入"),
            action: #selector(handleScanScreenQR),
            key: "s",
            modifiers: [.command, .shift]
        ))

        menu.addItem(.separator())

        let selected = store.selectedNode
        let editTitle = selected.map { "\(tr("编辑当前节点"))（\($0.name)）…" } ?? tr("编辑当前节点…")
        menu.addItem(makeItem(
            title: editTitle,
            action: #selector(handleEditSelectedNode),
            key: "e",
            enabled: selected != nil
        ))
        menu.addItem(makeItem(
            title: tr("分享与显示二维码…"),
            action: #selector(handleShareSelectedNode),
            enabled: selected != nil
        ))
        menu.addItem(makeItem(
            title: tr("配置当前节点流量套餐…"),
            action: #selector(handleConfigureSelectedNodeTrafficPlan),
            enabled: selected != nil
        ))
        menu.addItem(makeItem(
            title: tr("删除当前节点…"),
            action: #selector(handleDeleteSelectedNode),
            enabled: selected != nil
        ))

        menu.addItem(.separator())

        menu.addItem(makeItem(
            title: tr("测速当前节点"),
            action: #selector(handlePingSelectedNode),
            key: "t",
            enabled: selected != nil && !store.isPinging
        ))
        menu.addItem(makeItem(
            title: tr("批量测速全部节点"),
            action: #selector(handlePingAllNodes),
            key: "r",
            enabled: !store.nodes.isEmpty && !store.isPinging
        ))
        if !store.subscriptions.isEmpty {
            menu.addItem(makeItem(
                title: tr("同步全部订阅"),
                action: #selector(handleRefreshAllSubscriptions),
                key: "r",
                modifiers: [.command, .shift],
                enabled: store.refreshingSubscriptionIDs.isEmpty
            ))
        }

        menu.addItem(.separator())

        let candidates = Array(store.sortedNodes().prefix(25))
        if candidates.isEmpty {
            menu.addItem(makeItem(title: tr("暂未导入服务器节点"), action: nil, enabled: false))
        } else {
            menu.addItem(makeItem(title: tr("快速切换节点"), action: nil, enabled: false))
            for node in candidates {
                let isCurrent = store.selectedNode?.id == node.id
                let proto = node.kind == .loadBalancer ? tr("负载均衡") : node.protocolName.uppercased()
                let latencySuffix = node.latencyMs.map { " · \($0) ms" } ?? ""
                let usedBytes = store.recordedCycleBytes(for: node.id)
                let usedSuffix = usedBytes > 0 ? " · \(TrafficFormatter.formatBytes(usedBytes))" : ""
                let rowTitle = "\(node.name)  [\(proto)\(latencySuffix)\(usedSuffix)]"
                menu.addItem(makeItem(
                    title: rowTitle,
                    action: #selector(handleSelectNodeFromMenu(_:)),
                    checked: isCurrent,
                    representedObject: node.id
                ))
            }
            if store.nodes.count > 25 {
                menu.addItem(makeItem(
                    title: tr("打开节点页查看全部…"),
                    action: #selector(handleOpenServersTab)
                ))
            }
        }
    }

    private func populateRoutingMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let store else { return }
        guard store.hasAcceptedFirstLaunchDisclaimer else {
            menu.addItem(makeItem(title: tr("首次使用前请先确认服务须知"), action: nil, enabled: false))
            menu.addItem(makeItem(title: tr("打开主窗口阅读并确认…"), action: #selector(handleShowMainWindow)))
            return
        }

        let modes = RoutingMode.allCases
        for (idx, mode) in modes.enumerated() {
            let shortcutKey = "\(idx + 1)"
            menu.addItem(makeItem(
                title: mode.title,
                action: #selector(handleSelectRoutingMode(_:)),
                key: shortcutKey,
                modifiers: [.command, .control],
                checked: store.routing.mode == mode,
                representedObject: mode.rawValue
            ))
        }

        menu.addItem(.separator())

        let regionSummary = GeoIPRegionCatalog.formatSummary(for: store.routing.normalizedRegions, maxNames: 2)
        menu.addItem(makeItem(
            title: "\(tr("选择分流国家与地区"))（\(regionSummary)）…",
            action: #selector(handlePickRoutingRegions)
        ))
        let perApp = store.routing.macPerAppVPN
        let perAppMenuTitle = perApp.isEffectivelyActive
            ? "\(tr("指定应用全局 VPN"))（\(trFormat("已启用 %d 个", perApp.activeApps.count))）…"
            : tr("指定应用全局 VPN…")
        menu.addItem(makeItem(
            title: perAppMenuTitle,
            action: #selector(handleOpenRoutingTab),
            checked: perApp.isEffectivelyActive
        ))
        menu.addItem(makeItem(
            title: store.tunnel.automation.isEnabled
                ? "\(tr("智能网络场景自动连接"))（\(store.tunnel.automation.strategy.localizedShortTitle)）…"
                : tr("智能网络场景自动连接…"),
            action: #selector(handleOpenNetworkAutomation)
        ))
        menu.addItem(makeItem(
            title: tr("打开分流详细配置"),
            action: #selector(handleOpenRoutingTab)
        ))

        menu.addItem(.separator())

        menu.addItem(makeItem(
            title: tr("局域网设备互通"),
            action: #selector(handleToggleBypassLAN),
            checked: store.routing.bypassLAN
        ))
        menu.addItem(makeItem(
            title: tr("广告与追踪拦截"),
            action: #selector(handleToggleBlockAds),
            checked: store.routing.blockAds
        ))
        menu.addItem(makeItem(
            title: tr("开启局域网代理共享"),
            action: #selector(handleToggleLanShare),
            checked: store.routing.enableLanShare
        ))

        menu.addItem(.separator())

        menu.addItem(makeItem(
            title: tr("网络工程工具箱"),
            action: #selector(handleOpenToolbox),
            key: "4"
        ))
    }

    // MARK: - Menu Actions

    @objc private func handleShowAbout() {
        guard let store else { return }
        MacAboutWindowController.shared.show(store: store)
    }

    @objc private func handleCheckForUpdates() {
        guard let store else { return }
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        Task { await store.checkAppVersionUpdate(userInitiated: true) }
    }

    @objc private func handleShowLicenseGate() {
        guard let store else { return }
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        store.showingLicenseGateSheet = true
    }

    @objc private func handleShowMainWindow() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
    }

    @objc private func handleOpenToolbox() {
        store?.triggerMacNavigate(to: .toolbox)
    }

    @objc private func handleOpenSettings() {
        store?.triggerMacNavigate(to: .settings)
    }

    @objc private func handleOpenTrafficPlans() {
        store?.triggerMacManageTrafficPlans(preselectedNodeID: nil)
    }

    @objc private func handleOpenGeodataUpdater() {
        store?.triggerMacOpenGeodataUpdater()
    }

    @objc private func handleOpenServersTab() {
        store?.triggerMacNavigate(to: .servers)
    }

    @objc private func handleOpenRoutingTab() {
        store?.triggerMacNavigate(to: .routing)
    }

    @objc private func handleOpenNetworkAutomation() {
        store?.triggerMacOpenNetworkAutomation()
    }

    @objc private func handleCloseWindowToBackground() {
        guard let store else { return }
        MacWindowActivationHelper.hideMainWorkspaceToBackground(store: store)
    }

    @objc private func handleQuitApp() {
        guard let store else {
            NSApplication.shared.terminate(nil)
            return
        }
        Task {
            await store.prepareForTermination()
            NSApplication.shared.terminate(nil)
        }
    }

    @objc private func handleToggleConnection() {
        guard let store else { return }
        Task { await store.toggleConnection() }
    }

    @objc private func handlePauseOrResumeConnection() {
        guard let store else { return }
        Task {
            if store.connectionStatus == .connected || store.connectionStatus == .connecting {
                await store.pauseConnection()
            } else if store.isConnectionPaused {
                await store.resumePausedConnection()
            }
        }
    }

    @objc private func handleClearPauseState() {
        store?.isConnectionPaused = false
    }

    @objc private func handleReconnect() {
        guard let store else { return }
        Task { await store.reconnectActiveSession() }
    }

    @objc private func handleSelectUtunMode() {
        store?.setMacTakeoverPreset(.kernelUtun)
    }

    @objc private func handleSelectSystemProxyMode() {
        store?.setMacTakeoverPreset(.systemGlobalProxy)
    }

    @objc private func handleSelectLocalPortMode() {
        store?.setMacTakeoverPreset(.localPortsOnly)
    }

    @objc private func handleCopyTerminalCommand() {
        store?.copyMacTerminalProxyCommand()
    }

    @objc private func handleCreateManualNode() {
        store?.triggerMacCreateManualNode()
    }

    @objc private func handleCreateLoadBalancer() {
        store?.triggerMacCreateLoadBalancer()
    }

    @objc private func handleCreateSubscription() {
        store?.triggerMacCreateSubscription()
    }

    @objc private func handleImportClipboard() {
        guard let store else { return }
        Task { await store.importFromClipboard() }
    }

    @objc private func handleScanScreenQR() {
        guard let store else { return }
        Task { await store.triggerMacScanScreenQRCode() }
    }

    @objc private func handleEditSelectedNode() {
        store?.triggerMacEditSelectedNode()
    }

    @objc private func handleShareSelectedNode() {
        store?.triggerMacShareSelectedNode()
    }

    @objc private func handleConfigureSelectedNodeTrafficPlan() {
        store?.triggerMacManageTrafficPlans(preselectedNodeID: store?.selectedNode?.id)
    }

    @objc private func handleDeleteSelectedNode() {
        store?.triggerMacDeleteSelectedNodePrompt()
    }

    @objc private func handlePingSelectedNode() {
        store?.pingSelectedNode()
    }

    @objc private func handlePingAllNodes() {
        guard let store else { return }
        store.pingNodes(store.nodes)
    }

    @objc private func handleRefreshAllSubscriptions() {
        guard let store else { return }
        Task { await store.refreshAllSubscriptions() }
    }

    @objc private func handleSelectNodeFromMenu(_ sender: NSMenuItem) {
        guard let store,
              let id = sender.representedObject as? UUID,
              let node = store.nodes.first(where: { $0.id == id }) else { return }
        Task { await store.selectNode(node) }
    }

    @objc private func handleSelectRoutingMode(_ sender: NSMenuItem) {
        guard let store,
              let raw = sender.representedObject as? String,
              let mode = RoutingMode(rawValue: raw) else { return }
        store.setRoutingModeQuickly(mode)
    }

    @objc private func handlePickRoutingRegions() {
        store?.triggerMacPickRoutingRegions()
    }

    @objc private func handleToggleBypassLAN() {
        guard let store else { return }
        store.routing.bypassLAN.toggle()
        store.savePersistedState()
        if store.connectionStatus == .connected {
            Task { await store.reapplyRoutingChanges() }
        }
    }

    @objc private func handleToggleBlockAds() {
        guard let store else { return }
        store.routing.blockAds.toggle()
        store.savePersistedState()
        if store.connectionStatus == .connected {
            Task { await store.reapplyRoutingChanges() }
        }
    }

    @objc private func handleToggleLanShare() {
        guard let store else { return }
        store.routing.enableLanShare.toggle()
        store.savePersistedState()
        if store.connectionStatus == .connected {
            Task { await store.reapplyRoutingChanges() }
        }
    }

    // MARK: - Text Field ⌘C / ⌘V / ⌘X / ⌘A / ⌘Z Responder Bridge (Without Bloated Edit Menu)

    private func installStandardTextShortcutBridgeIfNeeded() {
        guard keyEventMonitor == nil else { return }
        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags == [.command] || flags == [.command, .shift] else {
                return event
            }
            guard let responder = NSApplication.shared.keyWindow?.firstResponder,
                  responder is NSText || responder is NSTextView else {
                return event
            }
            guard let key = event.charactersIgnoringModifiers?.lowercased() else {
                return event
            }

            if flags == [.command] {
                switch key {
                case "c":
                    if NSApplication.shared.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil) { return nil }
                case "v":
                    if NSApplication.shared.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) { return nil }
                case "x":
                    if NSApplication.shared.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil) { return nil }
                case "a":
                    if NSApplication.shared.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) { return nil }
                case "z":
                    if NSApplication.shared.sendAction(Selector(("undo:")), to: nil, from: nil) { return nil }
                default:
                    break
                }
            } else if flags == [.command, .shift], key == "z" {
                if NSApplication.shared.sendAction(Selector(("redo:")), to: nil, from: nil) { return nil }
            }
            return event
        }
    }
}

// MARK: - Top-Right Always-Resident Status Bar Controller & Refined Liquid Glass Dashboard Popover

@MainActor
final class MacStatusBarResidentController: NSObject, NSPopoverDelegate {
    static let shared = MacStatusBarResidentController()

    private weak var store: AppStore?
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var isObservingStore = false
    private var lastRenderedVisualKey: String = ""

    func configure(store: AppStore) {
        self.store = store
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        ensureStatusItemMounted()
        syncNow()
        startReactiveStoreObservationIfNeeded()
    }

    private func ensureStatusItemMounted() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "com.superray.app.residentStatusItem"
        if let button = item.button {
            button.target = self
            button.action = #selector(handleStatusBarButtonClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
            button.toolTip = "SuperRay"
        }
        self.statusItem = item
    }

    func syncNow() {
        guard let store else { return }
        ensureStatusItemMounted()
        guard let statusItem, let button = statusItem.button else { return }

        let shouldBeVisible = store.preferences.showMenuBarExtra
        if statusItem.isVisible != shouldBeVisible {
            statusItem.isVisible = shouldBeVisible
        }
        guard shouldBeVisible else { return }

        let status = store.connectionStatus
        let isPaused = store.isConnectionPaused && status == .disconnected
        let downlink = store.telemetry.downlinkRateBytesPerSec
        let uplink = store.telemetry.uplinkRateBytesPerSec
        let showLiveSpeed = status == .connected
            && store.preferences.macPro.menuBarShowLiveSpeed
            && (downlink >= 1024 || uplink >= 1024)

        let speedLabel: String = {
            guard showLiveSpeed else { return "" }
            if downlink >= uplink {
                return " ↓ \(TrafficFormatter.formatSpeed(downlink))"
            } else {
                return " ↑ \(TrafficFormatter.formatSpeed(uplink))"
            }
        }()
        let visualKey = "\(status.rawValue)-\(isPaused)-\(speedLabel)"
        guard visualKey != lastRenderedVisualKey else { return }
        lastRenderedVisualKey = visualKey

        button.image = Self.makeBrandStatusBarIcon(status: status, isPaused: isPaused)
        if showLiveSpeed {
            button.attributedTitle = NSAttributedString(
                string: speedLabel,
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                    .baselineOffset: -0.5,
                ]
            )
        } else {
            button.title = ""
        }
    }

    private func startReactiveStoreObservationIfNeeded() {
        guard !isObservingStore else { return }
        isObservingStore = true
        observeNextChange()
    }

    private func observeNextChange() {
        guard let store else {
            isObservingStore = false
            return
        }
        withObservationTracking {
            let visible = store.preferences.showMenuBarExtra
            let status = store.connectionStatus
            let paused = store.isConnectionPaused
            let showSpeed = store.preferences.macPro.menuBarShowLiveSpeed
            let lang = store.preferences.language
            _ = (visible, status, paused, showSpeed, lang)
            if visible && status == .connected && showSpeed {
                _ = store.telemetry.downlinkRateBytesPerSec
                _ = store.telemetry.uplinkRateBytesPerSec
            }
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.syncNow()
                MacMainMenuController.shared.enforceCustomMainMenuIfNeeded()
                self.observeNextChange()
            }
        }
    }

    @objc private func handleStatusBarButtonClick(_ sender: NSStatusBarButton) {
        let event = NSApplication.shared.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) == true)

        if isRightClick {
            closePopover()
            presentQuickRightClickMenu(from: sender)
        } else {
            togglePopover()
        }
    }

    func showPopoverFromStatusBar() {
        syncNow()
        guard let button = statusItem?.button else { return }
        if !popover.isShown {
            openPopover(relativeTo: button)
        }
    }

    func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            closePopover()
        } else {
            openPopover(relativeTo: button)
        }
    }

    private func openPopover(relativeTo button: NSStatusBarButton) {
        guard let store else { return }
        let rootView = MacResidentControlPopoverView(onDismissPopover: { [weak self] in
            self?.closePopover()
        })
        .environment(store)
        .environment(\.locale, store.preferences.language.resolvedLocale)
        .preferredColorScheme(store.preferences.appearanceMode.preferredColorScheme)

        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }

    private func presentQuickRightClickMenu(from button: NSStatusBarButton) {
        guard let store else { return }
        let menu = NSMenu(title: "SuperRay Quick Menu")
        menu.autoenablesItems = false

        let isConnected = store.connectionStatus == .connected
        let isPaused = store.isConnectionPaused && store.connectionStatus == .disconnected

        let snap = store.activeTrafficSnapshotForCurrentSelection()
        let snapText = snap.isUnlimited
            ? "\(snap.title)：\(TrafficFormatter.formatBytes(snap.usedBytes)) · \(tr("无限"))"
            : "\(snap.title)：\(TrafficFormatter.formatBytes(snap.usedBytes)) / \(TrafficFormatter.formatBytes(snap.limitBytes))"
        let trafficItem = NSMenuItem(title: snapText, action: #selector(quickOpenTrafficSettings), keyEquivalent: "")
        trafficItem.target = self
        menu.addItem(trafficItem)

        menu.addItem(.separator())

        let toggleTitle = isConnected ? tr("关闭连接") : (isPaused ? tr("恢复连接") : tr("启动连接"))
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(quickToggleConnection), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        if isConnected {
            let pauseItem = NSMenuItem(title: tr("暂停连接"), action: #selector(quickPauseConnection), keyEquivalent: "")
            pauseItem.target = self
            menu.addItem(pauseItem)
        }

        menu.addItem(.separator())

        for mode in RoutingMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(quickSelectRoutingMode(_:)), keyEquivalent: "")
            item.target = self
            item.state = store.routing.mode == mode ? .on : .off
            item.representedObject = mode.rawValue
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let showItem = NSMenuItem(title: tr("打开主界面"), action: #selector(quickOpenMainWindow), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        let aboutItem = NSMenuItem(title: tr("关于 SuperRay"), action: #selector(quickShowAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(title: tr("退出 SuperRay"), action: #selector(quickQuitApp), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func quickOpenTrafficSettings() {
        store?.triggerMacManageTrafficPlans(preselectedNodeID: nil)
    }

    @objc private func quickToggleConnection() {
        guard let store else { return }
        Task { await store.toggleConnection() }
    }

    @objc private func quickPauseConnection() {
        guard let store else { return }
        Task { await store.pauseConnection() }
    }

    @objc private func quickSelectRoutingMode(_ sender: NSMenuItem) {
        guard let store,
              let raw = sender.representedObject as? String,
              let mode = RoutingMode(rawValue: raw) else { return }
        store.setRoutingModeQuickly(mode)
    }

    @objc private func quickOpenMainWindow() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
    }

    @objc private func quickShowAbout() {
        guard let store else { return }
        MacAboutWindowController.shared.show(store: store)
    }

    @objc private func quickQuitApp() {
        guard let store else {
            NSApplication.shared.terminate(nil)
            return
        }
        Task {
            await store.prepareForTermination()
            NSApplication.shared.terminate(nil)
        }
    }

    // MARK: - Crisp Vector Brand Status Bar Emblem Renderer

    private static func makeBrandStatusBarIcon(status: SuperRayConnectionStatus, isPaused: Bool) -> NSImage {
        let canvasSize = NSSize(width: 21, height: 18)
        let isTemplate = (status == .disconnected && !isPaused)

        let img = NSImage(size: canvasSize, flipped: true) { _ in
            let emblemRect = CGRect(x: 1.5, y: 2.2, width: 16.5, height: 12.8)
            let swiftPath = SuperRayMarkShape().path(in: emblemRect)
            let cgPath = swiftPath.cgPath

            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            ctx.addPath(cgPath)

            if isTemplate {
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.fillPath()
            } else {
                let brandColor: NSColor = {
                    switch status {
                    case .connected:
                        return NSColor(srgbRed: 0.04, green: 0.48, blue: 0.98, alpha: 1.0)
                    case .connecting, .disconnecting:
                        return NSColor(srgbRed: 0.25, green: 0.62, blue: 1.0, alpha: 0.88)
                    case .failed:
                        return NSColor.systemRed
                    case .disconnected:
                        return NSColor.systemOrange
                    }
                }()
                ctx.setFillColor(brandColor.cgColor)
                ctx.fillPath()

                let dotColor: NSColor = {
                    if isPaused { return .systemOrange }
                    switch status {
                    case .connected: return NSColor(srgbRed: 0.16, green: 0.83, blue: 0.50, alpha: 1.0)
                    case .connecting, .disconnecting: return .systemYellow
                    case .failed: return .systemRed
                    case .disconnected: return .systemOrange
                    }
                }()
                let dotRect = CGRect(x: 14.2, y: 11.2, width: 5.4, height: 5.4)
                ctx.setBlendMode(.clear)
                ctx.fillEllipse(in: dotRect.insetBy(dx: -1.1, dy: -1.1))
                ctx.setBlendMode(.normal)
                ctx.setFillColor(dotColor.cgColor)
                ctx.fillEllipse(in: dotRect)
            }

            ctx.restoreGState()
            return true
        }
        img.isTemplate = isTemplate
        return img
    }
}

// MARK: - Refined Apple Control Center Liquid Glass Resident Dashboard Popover

struct MacResidentControlPopoverView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    var onDismissPopover: () -> Void

    private var status: SuperRayConnectionStatus { store.connectionStatus }
    private var isConnected: Bool { status == .connected }
    private var isBusy: Bool { status == .connecting || status == .disconnecting }
    private var isPaused: Bool { store.isConnectionPaused && status == .disconnected }

    var body: some View {
        Group {
            if !store.hasAcceptedFirstLaunchDisclaimer {
                VStack(spacing: 14) {
                    SuperRayWordmarkView(status: .disconnected, height: 22)
                        .padding(.top, 4)

                    Text(tr("首次使用前请先在主窗口阅读并确认服务说明与使用须知。"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2.5)

                    HStack(spacing: 10) {
                        Button {
                            NSApplication.shared.terminate(nil)
                        } label: {
                            Text(tr("退出"))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            onDismissPopover()
                            MacWindowActivationHelper.bringMainWorkspaceToFront()
                        } label: {
                            Text(tr("打开主窗口确认"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
                .frame(width: 332)
            } else {
                VStack(spacing: 10) {
                    topBrandAndQuickBar
                    masterConnectionHeroCard
                    liveSpeedAndMonthlyTrafficCard
                    routingAndTakeoverControlCard
                    nodesQuickSwitchCard
                    bottomUtilityFooter
                }
                .padding(14)
                .frame(width: 386)
            }
        }
        .background {
            ZStack {
                if colorScheme == .dark {
                    Color(red: 0.068, green: 0.074, blue: 0.096).opacity(0.95)
                } else {
                    Color(red: 0.962, green: 0.968, blue: 0.984).opacity(0.97)
                }
                RadialGradient(
                    colors: [
                        (isConnected ? SuperRayBrandPalette.themeBlueLight : Color.secondary)
                            .opacity(colorScheme == .dark ? 0.16 : 0.08),
                        Color.clear,
                    ],
                    center: .topLeading,
                    startRadius: 8,
                    endRadius: 280
                )
            }
        }
    }

    // MARK: - 1. Top Brand Header & Circular Utility Buttons

    private var topBrandAndQuickBar: some View {
        HStack(spacing: 8) {
            SuperRayWordmarkView(status: status, height: 18.5)

            HStack(spacing: 5) {
                Circle()
                    .fill(isPaused ? Color.orange : AppTheme.statusColor(for: status))
                    .frame(width: 6.5, height: 6.5)

                Text(isPaused ? tr("已暂停") : status.localizedTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)

                if isConnected, let start = store.connectedAt {
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(start, style: .timer)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(
                Capsule(style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                    }
            )

            Spacer(minLength: 4)

            headerCircleButton(icon: "chart.pie.fill", help: tr("流量统计与套餐计费")) {
                onDismissPopover()
                store.triggerMacManageTrafficPlans(preselectedNodeID: nil)
            }

            headerCircleButton(icon: "macwindow", help: tr("打开主界面")) {
                onDismissPopover()
                MacWindowActivationHelper.bringMainWorkspaceToFront()
            }

            headerCircleButton(icon: "gearshape", help: tr("偏好设置")) {
                onDismissPopover()
                store.triggerMacNavigate(to: .settings)
            }
        }
    }

    private func headerCircleButton(icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.78))
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            Circle()
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                        }
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - 2. Master Connection Action & Exit IP Card

    private var masterConnectionHeroCard: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                Button {
                    Task { await store.toggleConnection() }
                } label: {
                    HStack(spacing: 7) {
                        if isBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(
                                systemName: isConnected
                                    ? "stop.fill"
                                    : (isPaused ? "play.fill" : "bolt.horizontal.fill")
                            )
                            .font(.system(size: 12.5, weight: .bold))
                        }

                        Text(
                            isConnected
                                ? tr("关闭连接")
                                : (isBusy ? status.localizedTitle : (isPaused ? tr("恢复连接") : tr("启动连接")))
                        )
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: isConnected
                                        ? [SuperRayBrandPalette.failureCrimson, SuperRayBrandPalette.failureCrimson.opacity(0.86)]
                                        : [SuperRayBrandPalette.themeBlueLight, SuperRayBrandPalette.themeBlueLight.opacity(0.86)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .shadow(
                                color: (isConnected ? SuperRayBrandPalette.failureCrimson : SuperRayBrandPalette.themeBlueLight).opacity(0.24),
                                radius: 6,
                                x: 0,
                                y: 2
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(status == .disconnecting || (store.nodes.isEmpty && !isConnected))

                if isConnected {
                    Button {
                        Task { await store.pauseConnection() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(tr("暂停"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(innerGlassButtonBackground(radius: 11))
                    }
                    .buttonStyle(.plain)
                    .help(tr("暂停代理连接"))

                    Button {
                        Task { await store.reconnectActiveSession() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 36, height: 36)
                            .background(innerGlassButtonBackground(radius: 11))
                    }
                    .buttonStyle(.plain)
                    .help(tr("重新连接"))
                } else if isPaused {
                    Button {
                        store.isConnectionPaused = false
                    } label: {
                        Text(tr("重置"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(innerGlassButtonBackground(radius: 11))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let ipInfo = isConnected ? (store.connectedExitIP ?? store.detectedPublicIP) : store.detectedPublicIP {
                HStack(spacing: 7) {
                    RegionFlagBadge(code: ipInfo.countryCode, width: 18, height: 12, cornerRadius: 2.5)
                    Text("\(isConnected && store.connectedExitIP != nil ? tr("出口 IP") : tr("本机 IP")) · \(GeoIPRegionCatalog.displayName(for: ipInfo.countryCode))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        PlatformClipboard.setString(ipInfo.ip)
                        store.showBanner(trFormat("已复制出口 IP：%@", ipInfo.ip), tone: .success)
                    } label: {
                        HStack(spacing: 4) {
                            Text(ipInfo.ip)
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 9.5))
                        }
                        .foregroundStyle(.primary.opacity(0.84))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(11)
        .background(glassCardBackground)
    }

    // MARK: - 3. Real-Time Upload/Download Speeds + Monthly/Cycle Traffic Quota Dashboard Card

    private var liveSpeedAndMonthlyTrafficCard: some View {
        let trafficSnap = store.activeTrafficSnapshotForCurrentSelection()
        let dlSpeed = isConnected ? store.telemetry.downlinkRateBytesPerSec : 0
        let ulSpeed = isConnected ? store.telemetry.uplinkRateBytesPerSec : 0
        let sessionDown = isConnected ? store.telemetry.downlinkBytes : 0
        let sessionUp = isConnected ? store.telemetry.uplinkBytes : 0

        return VStack(spacing: 10) {
            // Dual Real-Time Speed Tiles (Download & Upload)
            HStack(spacing: 8) {
                liveSpeedTile(
                    label: tr("实时下载"),
                    icon: "arrow.down.circle.fill",
                    accent: SuperRayBrandPalette.themeBlueLight,
                    rateText: TrafficFormatter.formatSpeed(dlSpeed),
                    sessionSubtitle: "\(tr("本次")) \(TrafficFormatter.formatBytes(sessionDown))"
                )

                liveSpeedTile(
                    label: tr("实时上传"),
                    icon: "arrow.up.circle.fill",
                    accent: Color.teal,
                    rateText: TrafficFormatter.formatSpeed(ulSpeed),
                    sessionSubtitle: "\(tr("本次")) \(TrafficFormatter.formatBytes(sessionUp))"
                )
            }

            SurfaceDivider(leadingInset: 0)

            // Clickable Monthly / Cycle Used Traffic & Quota Progress Section
            Button {
                onDismissPopover()
                store.triggerMacManageTrafficPlans(preselectedNodeID: nil)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    TrafficPlanProgressTile(snapshot: trafficSnap, compact: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tr("点击配置无限/有限流量套餐、多节点合算池与结算周期"))
        }
        .padding(11)
        .background(glassCardBackground)
    }

    private func liveSpeedTile(
        label: String,
        icon: String,
        accent: Color,
        rateText: String,
        sessionSubtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            Text(rateText)
                .font(.system(size: 15.5, weight: .bold, design: .monospaced))
                .foregroundStyle(isConnected ? Color.primary : Color.secondary.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(sessionSubtitle)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.tertiary)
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

    // MARK: - 4. Cohesive Routing Mode Grid + Takeover Mode Switcher

    private var routingAndTakeoverControlCard: some View {
        let activeTakeover = store.activeMacTakeoverPreset

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("分流与接管模式"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if store.routing.mode == .smart {
                    Button {
                        onDismissPopover()
                        store.triggerMacPickRoutingRegions()
                    } label: {
                        HStack(spacing: 4) {
                            let regions = store.routing.normalizedRegions
                            if regions.isEmpty {
                                Text(tr("选择国家/地区"))
                                    .font(.system(size: 11, weight: .medium))
                            } else {
                                ForEach(Array(regions.prefix(3)), id: \.self) { code in
                                    RegionFlagBadge(code: code, width: 15, height: 10, cornerRadius: 2)
                                }
                                Text(GeoIPRegionCatalog.formatSummary(for: regions, maxNames: 1))
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                            }
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .buttonStyle(.plain)
                }
            }

            let columns = [
                GridItem(.flexible(), spacing: 6),
                GridItem(.flexible(), spacing: 6),
            ]
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(RoutingMode.allCases) { mode in
                    let selected = store.routing.mode == mode
                    Button {
                        store.setRoutingModeQuickly(mode)
                    } label: {
                        HStack(spacing: 6.5) {
                            Image(systemName: mode.symbolName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(selected ? SuperRayBrandPalette.themeBlueLight : .secondary)
                                .frame(width: 15)

                            Text(mode.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(selected ? .primary : .secondary)
                                .lineLimit(1)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9.5)
                        .frame(height: 31)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    selected
                                        ? SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.22 : 0.13)
                                        : AppTheme.subtleFill(for: colorScheme)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(
                                            selected
                                                ? SuperRayBrandPalette.themeBlueLight.opacity(0.42)
                                                : Color.clear,
                                            lineWidth: 0.75
                                        )
                                }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 3) {
                takeoverSegment(title: tr("虚拟网卡"), icon: "shield.lefthalf.filled", selected: activeTakeover == .kernelUtun) {
                    store.setMacTakeoverPreset(.kernelUtun)
                }
                takeoverSegment(title: tr("系统代理"), icon: "network", selected: activeTakeover == .systemGlobalProxy) {
                    store.setMacTakeoverPreset(.systemGlobalProxy)
                }
                takeoverSegment(title: tr("仅本地端口"), icon: "terminal", selected: activeTakeover == .localPortsOnly) {
                    store.setMacTakeoverPreset(.localPortsOnly)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            )

            Button {
                onDismissPopover()
                store.triggerMacOpenNetworkAutomation()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.router")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(store.tunnel.automation.isEnabled ? SuperRayBrandPalette.themeBlueLight : .secondary)

                    Text(tr("智能网络场景自动连接"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(
                        store.tunnel.automation.isEnabled
                            ? (store.isInDirectStandbyMode ? tr("常驻直连待命") : store.tunnel.automation.strategy.localizedShortTitle)
                            : tr("配置")
                    )
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(store.tunnel.automation.isEnabled ? SuperRayBrandPalette.themeBlueLight : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(11)
        .background(glassCardBackground)
    }

    private func takeoverSegment(title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5.5)
            .background {
                if selected {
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

    // MARK: - 5. Quick Server Switcher & Node Management Card

    private var nodesQuickSwitchCard: some View {
        let sorted = store.sortedNodes()

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Text("\(tr("节点")) (\(sorted.count))")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                miniActionChip(icon: "plus", title: tr("新增")) {
                    onDismissPopover()
                    store.triggerMacCreateManualNode()
                }

                if store.selectedNode != nil {
                    miniActionChip(icon: "slider.horizontal.3", title: tr("编辑")) {
                        onDismissPopover()
                        store.triggerMacEditSelectedNode()
                    }
                }

                miniActionChip(icon: "doc.on.clipboard", title: tr("导入")) {
                    Task { await store.importFromClipboard() }
                }

                miniActionChip(
                    icon: "bolt.badge.clock",
                    title: store.isPinging ? tr("测速中") : tr("测速")
                ) {
                    if store.isPinging {
                        store.cancelPing()
                    } else {
                        store.pingNodes(sorted)
                    }
                }
            }

            if sorted.isEmpty {
                Button {
                    onDismissPopover()
                    store.triggerMacCreateManualNode()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        Text(tr("点击新增或从剪贴板导入首个节点"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 8)
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 3.5) {
                        ForEach(sorted) { node in
                            let selected = store.selectedNode?.id == node.id
                            let pinging = store.pingingNodeIDs.contains(node.id)
                            let nodeUsed = store.recordedCycleBytes(for: node.id)

                            Button {
                                Task { await store.selectNode(node) }
                            } label: {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(selected ? SuperRayBrandPalette.themeBlueLight : Color.secondary.opacity(0.24))
                                        .frame(width: 6.5, height: 6.5)

                                    Text(node.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    if nodeUsed > 0 {
                                        Text(TrafficFormatter.formatBytes(nodeUsed))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }

                                    Text(node.kind == .loadBalancer ? "LB" : node.protocolName.uppercased())
                                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))

                                    if pinging {
                                        ProgressView()
                                            .controlSize(.mini)
                                            .frame(width: 34)
                                    } else if let ms = node.latencyMs {
                                        Text("\(ms) ms")
                                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                                            .foregroundStyle(ms < 150 ? Color.green : (ms < 350 ? Color.orange : Color.red))
                                    }
                                }
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 6)
                                .background {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(
                                            selected
                                                ? SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.20 : 0.11)
                                                : Color.clear
                                        )
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(minHeight: 96, maxHeight: 148)
            }
        }
        .padding(11)
        .background(glassCardBackground)
    }

    private func miniActionChip(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(.primary.opacity(0.84))
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 6. Bottom Utility Footer

    private var bottomUtilityFooter: some View {
        HStack(spacing: 8) {
            Button {
                store.copyMacTerminalProxyCommand()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "terminal")
                        .font(.system(size: 10.5))
                    Text(tr("终端代理"))
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Text("·")
                .foregroundStyle(.tertiary)

            Button {
                onDismissPopover()
                MacAboutWindowController.shared.show(store: store)
            } label: {
                Text(tr("关于"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            if MacWindowActivationHelper.isMainWorkspaceVisible {
                Button {
                    onDismissPopover()
                    MacWindowActivationHelper.hideMainWorkspaceToBackground(store: store)
                } label: {
                    Text(tr("收起主窗口"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    onDismissPopover()
                    MacWindowActivationHelper.bringMainWorkspaceToFront()
                } label: {
                    Text(tr("显示主窗口"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                }
                .buttonStyle(.plain)
            }

            Text("·")
                .foregroundStyle(.tertiary)

            Button {
                onDismissPopover()
                Task {
                    await store.prepareForTermination()
                    NSApplication.shared.terminate(nil)
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "power")
                        .font(.system(size: 10, weight: .semibold))
                    Text(tr("退出"))
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(SuperRayBrandPalette.failureCrimson)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }

    private var glassCardBackground: some View {
        RoundedRectangle(cornerRadius: 13.5, style: .continuous)
            .fill(AppTheme.elevatedCardFill(for: colorScheme))
            .overlay {
                RoundedRectangle(cornerRadius: 13.5, style: .continuous)
                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
            }
    }

    private func innerGlassButtonBackground(radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(AppTheme.subtleFill(for: colorScheme))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
            }
    }
}
#endif
