import Foundation
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@Observable
@MainActor
public final class AppStore {
    public static let shared = AppStore()

    public static func registerShortcutIntentBridge() {
        SuperRayIntentExecutionBridge.shared.backgroundExecutor = { cmd in
            await AppStore.shared.executeShortcutCommandSilently(cmd)
        }
        SuperRayIntentExecutionBridge.shared.foregroundIssuePresenter = { issue in
            AppStore.shared.presentShortcutIssueInForeground(issue)
        }
    }

    // MARK: - Persisted Domain State
    public var nodes: [ServerNode] = []
    public var subscriptions: [SubscriptionSource] = []
    public var selectedNodeID: UUID?
    public var routing: RoutingSettings = RoutingSettings()
    public var tunnel: SuperRayTunnelOptions = SuperRayTunnelOptions()
    public var preferences: AppPreferences = AppPreferences()
    public var sortOrder: NodeSortOrder = .manual
    public var icloudSync: ICloudSyncConfiguration = ICloudSyncConfiguration()
    public var trafficMetering: TrafficMeteringConfiguration = TrafficMeteringConfiguration()
    public var deletedSyncTombstones: [String: Date] = [:]

    // MARK: - Live Runtime State
    public var connectionStatus: SuperRayConnectionStatus = .disconnected
    public var connectionFailureSequence: Int = 0
    public var connectedAt: Date?
    public var activeServerSnapshotName: String?
    public var activeRuntimeJSON: String = ""
    public var activeSimulatorSocksPort: Int?
    public var activeLocalHttpPort: Int?
    public var activeMetricsPort: Int?
    public var appliedRoutingSnapshot: RoutingSettings?
    public var appliedTunnelWorkMode: TunnelWorkMode?
    public var telemetry: TrafficTelemetry = TrafficTelemetry()
    public var throughputHistory: [ThroughputSample] = (0..<60).map { _ in ThroughputSample() }
    public var peakDownlinkRateBps: Int64 = 0
    public var peakUplinkRateBps: Int64 = 0

    public var xrayCoreVersion: String = "…"
    public var installedGeodata: InstalledGeodataRecord?
    public var geoipCategoryCount: Int?
    public var geositeCategoryCount: Int?

    public var isPinging: Bool = false
    public var pingingNodeIDs: Set<UUID> = []
    public var refreshingSubscriptionIDs: Set<UUID> = []
    public var detectedPublicIP: DetectedPublicIPInfo?
    public var isDetectingPublicIP: Bool = false
    public var connectedExitIP: DetectedPublicIPInfo?
    public var isDetectingExitIP: Bool = false
    public var isSyncingICloud: Bool = false
    public var activeSessionUsedKernelUtun: Bool = false
    public var isConnectionPaused: Bool = false
    public var currentPhysicalNetwork: PhysicalNetworkObservation = PhysicalNetworkObservation()
    public var isInDirectStandbyMode: Bool = false
    public var activeSceneRuleSummary: String? = nil
    private static let firstLaunchDisclaimerKey = "superray.firstLaunchToolDisclaimerAccepted.v2"
    private var pendingDeferredIncomingURL: URL? = nil

    public let licenseManager = AppStoreLicenseManager()
    public var hasAcceptedFirstLaunchDisclaimer: Bool = false
    public var showingToolDisclaimerModal: Bool = false
    public var systemLocaleRevision: Int = 0
    private var localeDidChangeObserver: NSObjectProtocol? = nil
    public var showingLicenseGateSheet: Bool = false
    public var activeShortcutIssue: SuperRayShortcutConnectionIssue? = nil
    public var activeConnectionDiagnosis: ConnectionFaultReport? = nil
    public var utunPermissionSnapshot: UtunPermissionSnapshot = UtunPermissionSnapshot()
    public var bannerMessage: BannerNotice?

    #if os(macOS)
    public enum MacRequestedTab: String, Equatable {
        case connect
        case servers
        case routing
        case toolbox
        case settings
    }

    public enum MacModalAction: Identifiable, Equatable {
        case createManualNode
        case createLoadBalancer
        case createSubscription
        case editNode(ServerNode)
        case shareNode(ServerNode)
        case pickRoutingRegions
        case manageNetworkAutomation
        case manageTrafficPlans(preselectedNodeID: UUID?)
        case updateGeodata

        public var id: String {
            switch self {
            case .createManualNode: return "createManualNode"
            case .createLoadBalancer: return "createLoadBalancer"
            case .createSubscription: return "createSubscription"
            case .editNode(let n): return "editNode-\(n.id.uuidString)"
            case .shareNode(let n): return "shareNode-\(n.id.uuidString)"
            case .pickRoutingRegions: return "pickRoutingRegions"
            case .manageNetworkAutomation: return "manageNetworkAutomation"
            case .manageTrafficPlans(let nid): return "manageTrafficPlans-\(nid?.uuidString ?? "all")"
            case .updateGeodata: return "updateGeodata"
            }
        }
    }

    public var pendingMacTabRequest: MacRequestedTab? = nil
    public var pendingMacModalAction: MacModalAction? = nil
    public var confirmDeleteSelectedNodeOnMac: Bool = false
    #else
    public enum IOSModalAction: Identifiable, Equatable {
        case createManualNode
        case createLoadBalancer
        case editNode(ServerNode)
        case qrScanner
        case manageTrafficPlans

        public var id: String {
            switch self {
            case .createManualNode: return "createManualNode"
            case .createLoadBalancer: return "createLoadBalancer"
            case .editNode(let n): return "editNode-\(n.id.uuidString)"
            case .qrScanner: return "qrScanner"
            case .manageTrafficPlans: return "manageTrafficPlans"
            }
        }
    }

    public var pendingIOSModalAction: IOSModalAction? = nil
    public var pendingIOSTabName: String? = nil
    #endif
    public var pendingAppUpdateRelease: AppVersionReleaseInfo? = nil
    public var latestDetectedAppRelease: AppVersionReleaseInfo? = nil
    public var isCheckingAppUpdate: Bool = false
    public var showingOpenSourceComponentsSheet: Bool = false
    private var pausedSessionNodeID: UUID? = nil
    private var activeAccountingNodeID: UUID? = nil
    private var activeAccountingBalancerMemberIDs: [UUID] = []
    private var prevAccountedSessionUplink: Int64 = 0
    private var prevAccountedSessionDownlink: Int64 = 0
    private var prevAccountedBalancerMemberBytes: [String: Int64] = [:]
    private var trafficPersistTickCounter: Int = 0

    public struct BannerNotice: Identifiable, Equatable {
        public enum Tone {
            case info
            case success
            case error
        }
        public let id = UUID()
        public let title: String
        public let tone: Tone
    }

    private let vpnController = VPNController()
    private let physicalNetworkObserver = PhysicalNetworkObserver()
    private var hasStartedNetworkObserver: Bool = false
    private var manualStopSuppressedAutomation: Bool = false
    private var isApplyingAutomatedSceneTransition: Bool = false
    private var activeAutomatedRuntimeKey: String? = nil
    private var pingTask: Task<Void, Never>?
    private var subscriptionAutoTimerTask: Task<Void, Never>?
    private var exitIPProbeTask: Task<Void, Never>?
    private var icloudDebouncePushTask: Task<Void, Never>?
    private var suppressICloudAutoPush: Bool = false
    private var widgetSyncCounter = 0
    #if os(macOS)
    private var appliedMacDockOverrideOption: SuperRayGlassIconOption? = nil
    #endif

    public var selectedNode: ServerNode? {
        if let id = selectedNodeID, let found = nodes.first(where: { $0.id == id }) {
            return found
        }
        return nodes.first
    }

    public var effectiveXrayVersionDisplay: String {
        xrayCoreVersion
    }

    /// Direct single-outbound nodes eligible for inclusion inside a Load Balancer (never nested balancers).
    public var directOutboundNodes: [ServerNode] {
        nodes.filter { $0.canJoinLoadBalancer }
    }

    public var isSimulatorEnvironment: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    public var isMacNativePlatform: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    public var usesInProcessProxyRuntime: Bool {
        isMacNativePlatform || isSimulatorEnvironment
    }

    public var activeLocalSocksPort: Int? {
        activeSimulatorSocksPort
    }

    public var runningOnMacIdiom: Bool {
        #if os(macOS)
        return true
        #else
        return ProcessInfo.processInfo.isiOSAppOnMac
        #endif
    }

    public init() {
        let acceptedDisclaimer = UserDefaults.standard.bool(forKey: Self.firstLaunchDisclaimerKey)
            || (UserDefaults(suiteName: SuperRayConstants.appGroupID)?.bool(forKey: Self.firstLaunchDisclaimerKey) ?? false)
        self.hasAcceptedFirstLaunchDisclaimer = acceptedDisclaimer
        loadPersistedState()
        AppLanguageCenter.shared.setLanguage(preferences.language)
        localeDidChangeObserver = NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                AppLanguageCenter.shared.setLanguage(self.preferences.language)
                self.systemLocaleRevision &+= 1
                self.publishWidgetState()
                #if os(macOS)
                MacMainMenuController.shared.rebuildTopLevelMenuBar()
                #endif
            }
        }
        bindVPNController()
        licenseManager.onAuthorizationRevoked = { [weak self] reason in
            guard let self else { return }
            Task { @MainActor in
                #if os(macOS)
                MacPacketCaptureProxyService.shared.stop(restoreNormalProxy: false)
                #endif
                if self.connectionStatus == .connected || self.connectionStatus == .connecting {
                    await self.disconnect()
                }
                if self.hasAcceptedFirstLaunchDisclaimer {
                    self.showingLicenseGateSheet = true
                    self.showBanner(reason, tone: .error)
                }
            }
        }
        SuperRayIntentExecutionBridge.shared.backgroundExecutor = { [weak self] cmd in
            guard let self else { return .completedSilently }
            return await self.executeShortcutCommandSilently(cmd)
        }
        SuperRayIntentExecutionBridge.shared.foregroundIssuePresenter = { [weak self] issue in
            self?.presentShortcutIssueInForeground(issue)
        }
        Task {
            await verifyAppStoreLicenseOnLaunch()
            await bootstrapEnvironment()
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await checkAppVersionUpdate(userInitiated: false)
        }
    }

    public func confirmFirstLaunchDisclaimer() {
        HapticsManager.playLightTap()
        hasAcceptedFirstLaunchDisclaimer = true
        showingToolDisclaimerModal = false
        UserDefaults.standard.set(true, forKey: Self.firstLaunchDisclaimerKey)
        UserDefaults(suiteName: SuperRayConstants.appGroupID)?.set(true, forKey: Self.firstLaunchDisclaimerKey)
        if !licenseManager.state.isAuthorizedToUseCore && licenseManager.state != .checking {
            showingLicenseGateSheet = true
        }
        if let deferredURL = pendingDeferredIncomingURL {
            pendingDeferredIncomingURL = nil
            Task { await handleIncomingURL(deferredURL) }
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await checkAppVersionUpdate(userInitiated: false)
        }
    }

    // MARK: - SuperRay Version Update Check & User Reminder Preferences

    public func checkAppVersionUpdate(userInitiated: Bool) async {
        if !userInitiated {
            guard hasAcceptedFirstLaunchDisclaimer else { return }
            guard !preferences.neverRemindAppUpdates else { return }
            let nowTs = Date().timeIntervalSince1970
            if preferences.lastAppUpdateCheckTimestamp > 0,
               (nowTs - preferences.lastAppUpdateCheckTimestamp) < AppVersionUpdateService.autoCheckIntervalSeconds {
                return
            }
        }

        guard !isCheckingAppUpdate else { return }
        isCheckingAppUpdate = true
        defer { isCheckingAppUpdate = false }

        let outcome = await AppVersionUpdateService.checkLatestVersion()
        preferences.lastAppUpdateCheckTimestamp = Date().timeIntervalSince1970
        savePersistedState()

        switch outcome {
        case let .updateAvailable(release):
            latestDetectedAppRelease = release
            if userInitiated {
                pendingAppUpdateRelease = release
            } else if !preferences.neverRemindAppUpdates
                && preferences.skippedAppVersion != release.version {
                pendingAppUpdateRelease = release
            }

        case .upToDate:
            latestDetectedAppRelease = nil
            if userInitiated {
                showBanner(trFormat("当前已是最新版本（SuperRay v%@）", SuperRayConstants.appVersion), tone: .success)
            }

        case .unreachable:
            if userInitiated {
                showBanner(trFormat("暂未检测到新版本（当前版本 v%@）", SuperRayConstants.appVersion), tone: .info)
            }
        }
    }

    public func skipAppVersionUpdate(_ version: String) {
        preferences.skippedAppVersion = version
        savePersistedState()
        showBanner(trFormat("已跳过 v%@ 更新提示", version), tone: .info)
    }

    public func disableAutomaticAppUpdatePrompts() {
        preferences.neverRemindAppUpdates = true
        savePersistedState()
        showBanner(tr("已关闭新版本自动提醒，您可在设置中随时手动检查"), tone: .info)
    }

    public func reenableAutomaticAppUpdatePrompts() {
        preferences.neverRemindAppUpdates = false
        preferences.skippedAppVersion = ""
        savePersistedState()
        showBanner(tr("已开启新版本自动提醒"), tone: .success)
    }

    // MARK: - Third-Party Routing Rule-Sets & Quick Links

    public func upsertExternalRoutingRuleSet(_ ruleSet: ExternalRoutingRuleSet, announceBanner: Bool = true) {
        if let existingIdx = routing.externalRuleSets.firstIndex(where: {
            $0.id == ruleSet.id
                || ($0.sourceURL != nil && !$0.sourceURL!.isEmpty && $0.sourceURL == ruleSet.sourceURL)
        }) {
            var updated = ruleSet
            updated.id = routing.externalRuleSets[existingIdx].id
            routing.externalRuleSets[existingIdx] = updated
        } else {
            routing.externalRuleSets.insert(ruleSet, at: 0)
        }
        savePersistedState()
        if announceBanner {
            showBanner(
                trFormat("已导入分流规则集「%@」（共 %d 条规则）", ruleSet.name, ruleSet.totalRuleCount),
                tone: .success
            )
        }
    }

    @discardableResult
    public func importThirdPartyRoutingInput(
        _ rawInput: String,
        preferredName: String = "",
        defaultAction: RouteAction = .proxy,
        actionPolicy: ExternalRuleActionPolicy = .followRuleOrDefault
    ) async -> Bool {
        do {
            let parsed = try await ThirdPartyRoutingImportService.importFromInput(
                rawInput,
                preferredName: preferredName,
                defaultAction: defaultAction,
                actionPolicy: actionPolicy
            )
            upsertExternalRoutingRuleSet(parsed, announceBanner: true)
            return true
        } catch {
            showBanner(error.localizedDescription, tone: .error)
            return false
        }
    }

    public func openEditorForNodeID(_ nodeID: UUID) {
        guard let target = nodes.first(where: { $0.id == nodeID }) else { return }
        Task { @MainActor in
            guard await authorizeSensitiveAction(reason: tr("请验证身份以查看或编辑受保护的节点密钥配置")) else { return }
            #if os(macOS)
            MacWindowActivationHelper.bringMainWorkspaceToFront()
            pendingMacTabRequest = .servers
            pendingMacModalAction = .editNode(target)
            #else
            pendingIOSModalAction = .editNode(target)
            #endif
        }
    }

    private func verifyAppStoreLicenseOnLaunch() async {
        let authorized = await licenseManager.verifyLocalAppTransaction(interactiveRefresh: false)
        if !authorized {
            if connectionStatus == .connected || connectionStatus == .connecting {
                await disconnect()
            }
            if hasAcceptedFirstLaunchDisclaimer {
                showingLicenseGateSheet = true
            }
        }
    }

    @discardableResult
    public func refreshAppStorePurchaseReceipt() async -> Bool {
        let ok = await licenseManager.verifyLocalAppTransaction(interactiveRefresh: true)
        if ok && licenseManager.state.isVerifiedAppStoreReceipt {
            showBanner(tr("App Store 正版购买凭证核验通过，已解锁全部功能"), tone: .success)
        } else if let err = licenseManager.lastVerificationErrorText, !err.isEmpty {
            showBanner(err, tone: .error)
        }
        return ok
    }

    public func setDeveloperSimulateUnlicensed(_ enabled: Bool) {
        licenseManager.simulateUnlicensedInDevMode = enabled
        if enabled {
            Task {
                if connectionStatus == .connected || connectionStatus == .connecting {
                    await disconnect()
                }
                showingLicenseGateSheet = true
            }
        }
    }

    public func setLanguage(_ language: AppLanguage) {
        guard preferences.language != language else { return }
        AppLanguageCenter.shared.setLanguage(language)
        preferences.language = language
        savePersistedState()
        publishWidgetState()
        showBanner(trFormat("已切换界面语言为 %@", language.nativeDisplayName), tone: .success)
    }

    // MARK: - Environment Bootstrap

    private func bindVPNController() {
        vpnController.onStatusChange = { [weak self] status, connectedDate, disconnectErr in
            guard let self else { return }
            if let disconnectErr, !disconnectErr.isEmpty, status == .disconnected {
                self.connectionStatus = .failed
                self.connectionFailureSequence &+= 1
                self.connectedAt = nil
                self.activeServerSnapshotName = nil
                self.activeSimulatorSocksPort = nil
                self.activeLocalHttpPort = nil
                self.activeSessionUsedKernelUtun = false
                self.appliedRoutingSnapshot = nil
                self.appliedTunnelWorkMode = nil
                self.connectedExitIP = nil
                self.isDetectingExitIP = false
                self.exitIPProbeTask?.cancel()
                #if os(macOS)
                MacSystemProxyManager.clearSystemProxy()
                #endif
                self.flushActiveSessionTrafficAccounting()
                self.telemetry = TrafficTelemetry()
                if let failedNode = self.selectedNode {
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        let report = await ConnectionFaultDiagnoserService.diagnoseNodeFailure(
                            node: failedNode,
                            allNodes: self.nodes,
                            isLocalNetworkOffline: self.currentPhysicalNetwork.interfaceKind == .offline,
                            rawErrorText: disconnectErr,
                            runtimeErrorLog: self.readRuntimeLog(errorLog: true)
                        )
                        self.applyNodePingOutcome(nodeID: failedNode.id, delayMs: nil, error: report.shortBadge)
                        self.showBanner(report.title, tone: .error)
                        self.activeConnectionDiagnosis = report
                    }
                } else {
                    self.showBanner("\(tr("连接异常"))：\(disconnectErr)", tone: .error)
                }
                self.publishWidgetState()
                return
            }

            let wasConnected = self.connectionStatus == .connected
            self.connectionStatus = status
            self.connectedAt = connectedDate
            if status == .disconnected {
                self.activeServerSnapshotName = nil
                self.activeSimulatorSocksPort = nil
                self.activeLocalHttpPort = nil
                self.activeSessionUsedKernelUtun = false
                self.isInDirectStandbyMode = false
                self.activeSceneRuleSummary = nil
                self.activeAutomatedRuntimeKey = nil
                self.appliedRoutingSnapshot = nil
                self.appliedTunnelWorkMode = nil
                self.connectedExitIP = nil
                self.isDetectingExitIP = false
                self.exitIPProbeTask?.cancel()
                #if os(macOS)
                MacSystemProxyManager.clearSystemProxy()
                #endif
                self.flushActiveSessionTrafficAccounting()
                self.telemetry = TrafficTelemetry()
                self.peakDownlinkRateBps = 0
                self.peakUplinkRateBps = 0
                self.throughputHistory = (0..<60).map { _ in ThroughputSample() }
            } else if status == .connected && !wasConnected {
                self.scheduleConnectedExitIPProbe()
            }
            self.publishWidgetState()
        }

        vpnController.onTelemetryUpdate = { [weak self] metrics in
            guard let self else { return }
            self.telemetry = metrics
            self.recordIncrementalTrafficUsage(from: metrics)
            if metrics.downlinkRateBytesPerSec > self.peakDownlinkRateBps {
                self.peakDownlinkRateBps = metrics.downlinkRateBytesPerSec
            }
            if metrics.uplinkRateBytesPerSec > self.peakUplinkRateBps {
                self.peakUplinkRateBps = metrics.uplinkRateBytesPerSec
            }
            var nextHistory = self.throughputHistory
            nextHistory.append(
                ThroughputSample(
                    downlinkBps: metrics.downlinkRateBytesPerSec,
                    uplinkBps: metrics.uplinkRateBytesPerSec,
                    proxyDownlinkBps: metrics.proxyDownlinkRateBps,
                    directDownlinkBps: metrics.directDownlinkRateBps
                )
            )
            if nextHistory.count > 60 {
                nextHistory.removeFirst(nextHistory.count - 60)
            }
            self.throughputHistory = nextHistory

            self.widgetSyncCounter += 1
            if self.widgetSyncCounter % 5 == 0 {
                self.publishWidgetState(reloadWidgets: self.widgetSyncCounter % 30 == 0, forceLiveActivity: false)
            }
        }

        NotificationCenter.default.addObserver(
            forName: SuperRayWidgetBridge.intentCommandNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.processPendingIntentAndQuickActions()
            }
        }

        NotificationCenter.default.addObserver(
            forName: SuperRayWidgetBridge.shortcutIssueNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.consumePendingShortcutIssueIfNeeded()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name("com.superray.app.intentToggleVPN"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                _ = SuperRayWidgetBridge.consumePendingToggleRequest()
                await self.toggleConnection()
            }
        }

        #if os(iOS)
        NotificationCenter.default.addObserver(
            forName: SuperRayQuickActionCenter.didEnqueueNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.processPendingIntentAndQuickActions()
            }
        }
        #endif

        if EncryptedICloudSyncService.hasProvisionedICloudEntitlement() {
            NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    if self.icloudSync.isEnabled {
                        await self.syncWithICloudNow(announceResult: false)
                    }
                }
            }
        }
    }

    public func bootstrapEnvironment() async {
        let datURL = await Task.detached(priority: .utility) {
            GeodataSyncService.ensureBundledGeodataSynced()
        }.value
        // Always purge any legacy user-downloaded external core binary so 100% of runs use verified built-in multi-kernels
        try? XrayCoreUpdateService.rollbackToBundledCore()
        installedGeodata = GeodataUpdateService.loadInstalledRecord()
        xrayCoreVersion = await LibXrayBridge.xrayVersion()
        let datPath = datURL.path(percentEncoded: false)
        async let ipCount = LibXrayBridge.countGeoData(name: "geoip", geoType: "ip", datDir: datPath)
        async let siteCount = LibXrayBridge.countGeoData(name: "geosite", geoType: "domain", datDir: datPath)
        geoipCategoryCount = await ipCount
        geositeCategoryCount = await siteCount

        await vpnController.refreshExistingProfile()
        utunPermissionSnapshot = await MacUtunExtensionManager.inspectPermissionSnapshot(expectedTunIPv4: tunnel.tunIPv4)
        #if os(macOS)
        let currentlyConnected = connectionStatus == .connected
        MacSystemProxyManager.healOrphanedProxyOnStartupIfNeeded(isCoreCurrentlyRunning: currentlyConnected)
        #endif
        if let savedSnapshot = StartTunnelSnapshot.loadFromSharedContainer(),
           activeRuntimeJSON.isEmpty {
            activeRuntimeJSON = savedSnapshot.xrayConfigJson
        }
        publishWidgetState(reloadWidgets: false)
        startPhysicalNetworkAutomationMonitorIfNeeded()
        await refreshPhysicalNetworkNow(triggerAutomation: connectionStatus == .connected || tunnel.automation.isEnabled)
        consumePendingShortcutIssueIfNeeded()
        await processPendingIntentAndQuickActions()
        if connectionStatus == .disconnected {
            await refreshDetectedPublicIP()
        } else if connectionStatus == .connected {
            scheduleConnectedExitIPProbe()
        }
        startSubscriptionAutoRefreshLoop()
        await refreshDueSubscriptionsIfNeeded()
        if icloudSync.isEnabled {
            await syncWithICloudNow(announceResult: false)
        }
    }

    public func handleAppDidBecomeActive() async {
        await licenseManager.silentReverifyOnForegroundIfNeeded()
        consumePendingShortcutIssueIfNeeded()
        await processPendingIntentAndQuickActions()
        utunPermissionSnapshot = await MacUtunExtensionManager.inspectPermissionSnapshot(expectedTunIPv4: tunnel.tunIPv4)
        await refreshPhysicalNetworkNow(triggerAutomation: false)
        await syncActiveTunnelSceneStatusIfNeeded()
        await refreshDueSubscriptionsIfNeeded()
        if icloudSync.isEnabled {
            await syncWithICloudNow(announceResult: false)
        }
        if connectionStatus == .connected && connectedExitIP == nil {
            scheduleConnectedExitIPProbe()
        }
    }

    public func authorizeSensitiveAction(
        reason: String,
        bypassGraceWindow: Bool = false
    ) async -> Bool {
        guard preferences.biometricProtectSecrets else { return true }
        let ok = await BiometricPrivacyService.shared.authenticate(
            reason: reason,
            bypassGraceWindow: bypassGraceWindow
        )
        if !ok {
            showBanner(tr("未通过身份验证，已取消查看或导出受保护配置"), tone: .info)
        }
        return ok
    }

    private func processPendingIntentAndQuickActions() async {
        if let cmd = SuperRayWidgetBridge.consumePendingIntentCommand() {
            let outcome = await executeShortcutCommandSilently(cmd)
            if case let .requiresForegroundAttention(issue) = outcome {
                presentShortcutIssueInForeground(issue)
            }
        }

        #if os(iOS)
        if let quick = SuperRayQuickActionCenter.shared.consumePendingAction() {
            switch quick {
            case .toggleConnection:
                await toggleConnection()
            case .speedTest:
                pingSelectedNodeQuick()
            case .scanQR:
                pendingIOSModalAction = .qrScanner
            case .importClipboard:
                await importFromClipboard()
            }
        }
        #endif
    }

    // MARK: - Background Control Center / System Shortcut Silent Execution & Failure Escalation

    public func consumePendingShortcutIssueIfNeeded() {
        if let pending = SuperRayWidgetBridge.consumePendingShortcutIssue() {
            presentShortcutIssueInForeground(pending)
        }
    }

    public func presentShortcutIssueInForeground(_ issue: SuperRayShortcutConnectionIssue) {
        _ = SuperRayWidgetBridge.consumePendingShortcutIssue()
        #if os(macOS)
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        #endif
        if issue.kind == .licenseRequired {
            showingLicenseGateSheet = true
        } else {
            activeShortcutIssue = issue
        }
    }

    public func executeShortcutCommandSilently(
        _ cmd: SuperRayQueuedIntentCommand
    ) async -> SuperRayShortcutExecutionOutcome {
        switch cmd.action {
        case .disconnect:
            if connectionStatus != .disconnected {
                await disconnect()
            } else {
                publishWidgetState()
            }
            return .completedSilently

        case .pause:
            if connectionStatus == .connected || connectionStatus == .connecting {
                await pauseConnection()
            } else {
                publishWidgetState()
            }
            return .completedSilently

        case .setRoutingMode:
            if let arg = cmd.argument, let mode = RoutingMode(rawValue: arg) {
                setRoutingModeQuickly(mode)
            }
            return .completedSilently

        case .toggle:
            if connectionStatus == .connected || connectionStatus == .connecting {
                await disconnect()
                return .completedSilently
            }
            return await executeSilentShortcutConnect()

        case .connect:
            if connectionStatus == .connected {
                publishWidgetState()
                return .completedSilently
            }
            return await executeSilentShortcutConnect()
        }
    }

    private func executeSilentShortcutConnect() async -> SuperRayShortcutExecutionOutcome {
        guard hasAcceptedFirstLaunchDisclaimer else {
            connectionStatus = .disconnected
            publishWidgetState()
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .tunnelStartFailed,
                    title: tr("请先完成首次使用确认"),
                    message: tr("首次使用 SuperRay 请先阅读并确认客户端工具声明。")
                )
            )
        }

        // 1. Verify App Store License
        let isAuthorized = await licenseManager.ensureAuthorizedForConnection()
        guard isAuthorized else {
            connectionStatus = .disconnected
            publishWidgetState()
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .licenseRequired,
                    title: tr("需要激活正版购买授权"),
                    message: tr("尚未检测到有效的 App Store 购买授权，已为您打开 SuperRay，请先验证或完成正版购买。")
                )
            )
        }

        GeodataSyncService.ensureBundledGeodataSynced()

        // 2. Verify a valid configured / default node exists
        guard !nodes.isEmpty else {
            connectionStatus = .disconnected
            publishWidgetState()
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .noNodeConfigured,
                    title: tr("尚未设置代理节点"),
                    message: tr("当前还没有配置或选择任何服务器节点，快捷开关无法直接建立连接。请先导入订阅、扫描二维码或手动创建节点。")
                )
            )
        }

        var automatedDecision: ResolvedNetworkSceneDecision?
        var resolvedTarget: ServerNode?

        if isConnectionPaused,
           let pausedID = pausedSessionNodeID,
           let pausedNode = nodes.first(where: { $0.id == pausedID }) {
            resolvedTarget = pausedNode
        } else if tunnel.automation.isEnabled {
            let obs = await PhysicalNetworkObserver.inspectCurrentNow()
            currentPhysicalNetwork = obs
            let decision = SmartNetworkSceneEvaluator.evaluate(observation: obs, config: tunnel.automation)
            switch decision.target {
            case .directBypass:
                if tunnel.automation.strategy == .alwaysOnSmartKeeper {
                    manualStopSuppressedAutomation = false
                    isConnectionPaused = false
                    pausedSessionNodeID = nil
                    await startDirectStandbySession(ruleLabel: decision.matchedRuleLabel)
                    return .completedSilently
                }
            case let .specificNode(specificID):
                if let sceneNode = nodes.first(where: { $0.id == specificID }) {
                    resolvedTarget = sceneNode
                    automatedDecision = decision
                }
            case .defaultNode:
                automatedDecision = decision
            case .keepCurrent:
                break
            }
        }

        if resolvedTarget == nil {
            resolvedTarget = selectedNode
        }

        guard let targetNode = resolvedTarget else {
            connectionStatus = .disconnected
            publishWidgetState()
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .noNodeConfigured,
                    title: tr("未选择默认节点"),
                    message: tr("当前尚未选中有效的默认节点，请先在节点列表中选择一个节点后再使用快捷开关。")
                )
            )
        }

        if selectedNodeID == nil {
            selectedNodeID = targetNode.id
            savePersistedState()
        }

        // 3. Pre-flight Node Reachability Verification so unreachable/dead nodes escalate immediately to foreground UI
        connectionStatus = .connecting
        activeServerSnapshotName = targetNode.name
        publishWidgetState()

        let reachability = await verifyNodeReachabilityForShortcut(targetNode)
        guard reachability.isReachable else {
            connectionStatus = .failed
            connectionFailureSequence &+= 1
            activeServerSnapshotName = nil
            publishWidgetState()
            let report = await ConnectionFaultDiagnoserService.diagnoseNodeFailure(
                node: targetNode,
                allNodes: nodes,
                isLocalNetworkOffline: currentPhysicalNetwork.interfaceKind == .offline,
                rawErrorText: reachability.failureReason
            )
            applyNodePingOutcome(nodeID: targetNode.id, delayMs: nil, error: report.shortBadge)
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .nodeUnreachable,
                    title: report.title,
                    message: report.detailMessage,
                    failedNodeID: targetNode.id,
                    failedNodeName: targetNode.name,
                    technicalDetail: report.shortBadge
                )
            )
        }

        // 4. Start Tunnel Silently in Background
        manualStopSuppressedAutomation = false
        isConnectionPaused = false
        pausedSessionNodeID = nil
        isInDirectStandbyMode = false

        if let automatedDecision {
            activeSceneRuleSummary = automatedDecision.matchedRuleLabel
            activeAutomatedRuntimeKey = automatedDecision.target.runtimeKey ?? "default-node"
        } else if !tunnel.automation.isEnabled {
            activeSceneRuleSummary = nil
            activeAutomatedRuntimeKey = nil
        }

        do {
            beginSessionTrafficAccounting(for: targetNode)
            activeServerSnapshotName = targetNode.name
            connectedExitIP = nil

            let started = try await vpnController.startTunnel(
                node: targetNode,
                defaultCatalogNode: selectedNode ?? targetNode,
                allNodes: nodes,
                routing: routing,
                tunnel: tunnel,
                preferences: preferences
            )
            activeRuntimeJSON = started.xrayJSON
            activeSessionUsedKernelUtun = started.usedKernelUtun
            let exposeLocalPorts = !started.usedKernelUtun && (usesInProcessProxyRuntime || tunnel.workMode == .systemProxy)
            activeSimulatorSocksPort = exposeLocalPorts ? started.socksPort : nil
            activeLocalHttpPort = exposeLocalPorts ? started.httpProxyPort : nil
            activeMetricsPort = started.metricsPort
            appliedRoutingSnapshot = routing
            appliedTunnelWorkMode = tunnel.workMode
            #if os(macOS)
            if started.usedKernelUtun {
                MacSystemProxyManager.clearSystemProxy()
            } else if preferences.macConfigureSystemProxy || routing.macPerAppVPN.isEffectivelyActive {
                MacSystemProxyManager.applySystemProxy(
                    socksPort: started.socksPort,
                    httpPort: started.httpProxyPort,
                    customBypassDomains: preferences.macPro.parsedSystemProxyBypassDomains
                )
            } else {
                MacSystemProxyManager.clearSystemProxy()
            }
            #endif

            // When booting System NetworkExtension (`utun`), wait briefly to confirm `PacketTunnelProvider` reached `.connected`
            if started.usedKernelUtun {
                for _ in 0..<22 {
                    if connectionStatus == .connected || connectionStatus == .failed {
                        break
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                if connectionStatus == .failed {
                    publishWidgetState()
                    return .requiresForegroundAttention(
                        SuperRayShortcutConnectionIssue(
                            kind: .tunnelStartFailed,
                            title: tr("隧道启动未成功"),
                            message: trFormat("节点「%@」在启动系统隧道时中断，请在应用内重试连接或检查 VPN 描述文件权限。", targetNode.name),
                            failedNodeID: targetNode.id,
                            failedNodeName: targetNode.name
                        )
                    )
                }
            }

            scheduleConnectedExitIPProbe()
            publishWidgetState()
            return .completedSilently
        } catch let SuperRayVPNClientError.l2tpProfileDispatchedToSystem(fileName) {
            connectionStatus = .disconnected
            publishWidgetState()
            showBanner(
                trFormat("已唤起系统 L2TP 描述文件安装器（%@），请在系统设置中完成启用", fileName),
                tone: .info
            )
            return .completedSilently
        } catch {
            connectionStatus = .failed
            connectionFailureSequence &+= 1
            activeServerSnapshotName = nil
            connectedExitIP = nil
            #if os(macOS)
            MacSystemProxyManager.clearSystemProxy()
            #endif
            publishWidgetState()
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .tunnelStartFailed,
                    title: tr("快捷开启连接未成功"),
                    message: trFormat("无法在后台直接启动节点「%@」（%@），请在应用内确认系统 VPN 权限或检查节点配置。", targetNode.name, error.localizedDescription),
                    failedNodeID: targetNode.id,
                    failedNodeName: targetNode.name,
                    technicalDetail: error.localizedDescription
                )
            )
        }
    }

    private func verifyNodeReachabilityForShortcut(
        _ node: ServerNode
    ) async -> (isReachable: Bool, failureReason: String?) {
        let configuredURL = preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryURL = configuredURL.isEmpty ? LatencyProbeService.defaultGoogleURLTestAddress : configuredURL

        switch node.kind {
        case .outbound:
            switch node.engineKind {
            case .extraCore:
                guard let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: node.jsonText) else {
                    return (false, tr("节点配置格式无效"))
                }
                if preferences.pingProbeMode == .tcpPingOnly {
                    let tcp = await LatencyProbeService.measureTCPOrDirectPing(
                        host: spec.server,
                        port: spec.port,
                        timeoutSeconds: 3
                    )
                    applyNodePingOutcome(nodeID: node.id, delayMs: tcp.delayMs, error: tcp.error)
                    return (tcp.delayMs != nil, tcp.error)
                }
                let res = await SuperExtraCoreBridge.pingSpec(spec, testURL: primaryURL, timeoutSeconds: 4)
                if let ms = res.delayMs, ms > 0 {
                    applyNodePingOutcome(nodeID: node.id, delayMs: ms, error: nil)
                    return (true, nil)
                }
                let fb = await SuperExtraCoreBridge.pingSpec(spec, testURL: LatencyProbeService.cloudflare204Address, timeoutSeconds: 3)
                applyNodePingOutcome(nodeID: node.id, delayMs: fb.delayMs, error: fb.error)
                return (fb.delayMs != nil, fb.error)

            case .torOnion:
                if let torSpec = MultiEngineEnvelopeParser.decodeTor(from: node.jsonText),
                   let frontID = torSpec.frontProxyNodeID,
                   let frontNode = nodes.first(where: { $0.id == frontID && $0.id != node.id }) {
                    return await verifyNodeReachabilityForShortcut(frontNode)
                }
                return (true, nil)

            case .openVPN, .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
                let probePort = node.port > 0 ? node.port : (node.engineKind == .openVPN ? 1194 : 500)
                let udpRes = await LatencyProbeService.measureEnterpriseOrUDPProbe(
                    host: node.address,
                    port: probePort,
                    engineKind: node.engineKind,
                    transportProtocol: node.transport,
                    timeoutSeconds: 3
                )
                applyNodePingOutcome(nodeID: node.id, delayMs: udpRes.delayMs, error: udpRes.error)
                return (udpRes.delayMs != nil, udpRes.error)

            case .xray:
                break
            }

            if preferences.pingProbeMode == .tcpPingOnly {
                let isPureUDP = ["HYSTERIA2", "HY2", "WIREGUARD", "MASQUE"].contains(node.protocolName.uppercased())
                let probeRes = isPureUDP
                    ? await LatencyProbeService.measureEnterpriseOrUDPProbe(
                        host: node.address,
                        port: node.port,
                        engineKind: .xray,
                        transportProtocol: "UDP",
                        timeoutSeconds: 3
                    )
                    : await LatencyProbeService.measureTCPOrDirectPing(
                        host: node.address,
                        port: node.port,
                        timeoutSeconds: 3
                    )
                applyNodePingOutcome(nodeID: node.id, delayMs: probeRes.delayMs, error: probeRes.error)
                return (probeRes.delayMs != nil, probeRes.error)
            }

            guard let pingCfg = LibXrayBridge.makeOfficialPingConfigJSON(
                from: node.jsonText,
                isFullConfig: false,
                supplementalOutbounds: resolveChainHelperOutbounds(for: node.jsonText)
            ) else {
                return (false, tr("节点配置格式无效"))
            }

            if let first = try? await LibXrayBridge.pingOutbounds([pingCfg], url: primaryURL, timeoutSeconds: 4).first,
               let ms = first.delayMs, ms > 0 {
                applyNodePingOutcome(nodeID: node.id, delayMs: ms, error: nil)
                return (true, nil)
            }

            // Second-chance fallback against Cloudflare 204 to avoid single-endpoint false alarms
            if primaryURL != LatencyProbeService.cloudflare204Address,
               let fallback = try? await LibXrayBridge.pingOutbounds(
                   [pingCfg],
                   url: LatencyProbeService.cloudflare204Address,
                   timeoutSeconds: 3
               ).first,
               let ms = fallback.delayMs, ms > 0 {
                applyNodePingOutcome(nodeID: node.id, delayMs: ms, error: nil)
                return (true, nil)
            }

            applyNodePingOutcome(nodeID: node.id, delayMs: nil, error: tr("连接超时"))
            return (false, tr("代理握手或网络响应超时"))

        case .loadBalancer:
            guard let lb = node.balancerConfig else {
                return (false, tr("负载均衡组缺少成员节点"))
            }
            let members = lb.memberNodeIDs.compactMap { id in
                nodes.first(where: { $0.id == id && $0.canJoinLoadBalancer })
            }
            guard !members.isEmpty else {
                return (false, tr("负载均衡组内没有可用单节点"))
            }

            var bestMs: Int?
            let xrayPairs: [(UUID, String)] = members.filter { $0.engineKind == .xray }.compactMap { item in
                guard let cfg = LibXrayBridge.makeOfficialPingConfigJSON(
                    from: item.jsonText,
                    isFullConfig: false,
                    supplementalOutbounds: resolveChainHelperOutbounds(for: item.jsonText)
                ) else {
                    return nil
                }
                return (item.id, cfg)
            }
            if !xrayPairs.isEmpty,
               let outcomes = try? await LibXrayBridge.pingOutbounds(
                   xrayPairs.map(\.1),
                   url: primaryURL,
                   timeoutSeconds: 4
               ) {
                for (idx, pair) in xrayPairs.enumerated() where idx < outcomes.count {
                    let ms = outcomes[idx].delayMs
                    applyNodePingOutcome(nodeID: pair.0, delayMs: ms, error: outcomes[idx].error)
                    if let ms, ms > 0 {
                        bestMs = min(bestMs ?? ms, ms)
                    }
                }
            }

            for extraMember in members where extraMember.engineKind == .extraCore {
                if let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: extraMember.jsonText) {
                    let res = await SuperExtraCoreBridge.pingSpec(spec, testURL: primaryURL, timeoutSeconds: 4)
                    applyNodePingOutcome(nodeID: extraMember.id, delayMs: res.delayMs, error: res.error)
                    if let ms = res.delayMs, ms > 0 {
                        bestMs = min(bestMs ?? ms, ms)
                    }
                }
            }

            if let bestMs {
                applyNodePingOutcome(nodeID: node.id, delayMs: bestMs, error: nil)
                return (true, nil)
            }

            return (false, tr("负载均衡组内所有成员节点均不可达"))

        case .rawFullConfig:
            do {
                try await LibXrayBridge.testXrayConfig(node.jsonText)
            } catch {
                return (false, error.localizedDescription)
            }
            if let pingCfg = LibXrayBridge.makeOfficialPingConfigJSON(from: node.jsonText, isFullConfig: true),
               let first = try? await LibXrayBridge.pingOutbounds([pingCfg], url: primaryURL, timeoutSeconds: 4).first {
                if let ms = first.delayMs, ms > 0 {
                    applyNodePingOutcome(nodeID: node.id, delayMs: ms, error: nil)
                    return (true, nil)
                }
                return (false, first.error ?? tr("连接超时"))
            }
            return (true, nil)
        }
    }

    public func refreshUtunPermissionStatus() async {
        utunPermissionSnapshot = await MacUtunExtensionManager.inspectPermissionSnapshot(expectedTunIPv4: tunnel.tunIPv4)
    }

    public func syncOnDemandRulesToSystemVPN() async {
        await applyUpdatedNetworkAutomation(evaluateImmediately: true)
    }

    // MARK: - Smart Network Scene Automation & Always-On Smart Keeper Coordinator

    public var currentPhysicalNetworkDisplayTitle: String {
        switch currentPhysicalNetwork.interfaceKind {
        case .wiFi:
            if let ssid = currentPhysicalNetwork.wifiSSID {
                return "Wi-Fi · \(ssid)"
            }
            return tr("Wi-Fi 无线网络")
        case .wiredEthernet:
            if let bsd = currentPhysicalNetwork.interfaceBSDName {
                return "\(tr("有线以太网")) (\(bsd))"
            }
            return tr("有线以太网")
        case .cellular:
            return tr("蜂窝移动网络")
        case .offline:
            return tr("未连接网络")
        case .other:
            return tr("当前系统网络")
        }
    }

    public var currentSceneDecisionPreview: ResolvedNetworkSceneDecision {
        SmartNetworkSceneEvaluator.evaluate(
            observation: currentPhysicalNetwork,
            config: tunnel.automation
        )
    }

    public func policyTargetSummary(for policy: NetworkScenePolicy) -> String {
        switch policy.action {
        case .keepCurrent:
            return tr("保持当前状态")
        case .directBypass:
            return tunnel.automation.strategy == .alwaysOnSmartKeeper
                ? tr("纯直连待命（不走代理）")
                : tr("不连接代理（自动断开）")
        case .connectDefaultNode:
            if let def = selectedNode {
                return "\(tr("默认节点")) · \(def.name)"
            }
            return tr("连接默认已选节点")
        case .connectSpecificNode:
            if let id = policy.specificNodeID,
               let target = nodes.first(where: { $0.id == id }) {
                let prefix = target.kind == .loadBalancer ? "[\(tr("负载均衡"))] " : ""
                return "\(prefix)\(target.name)"
            }
            return tr("连接默认已选节点")
        }
    }

    private func startPhysicalNetworkAutomationMonitorIfNeeded() {
        guard !hasStartedNetworkObserver else { return }
        hasStartedNetworkObserver = true
        physicalNetworkObserver.start { [weak self] observation in
            Task { @MainActor [weak self] in
                await self?.handlePhysicalNetworkChanged(observation)
            }
        }
    }

    public func refreshPhysicalNetworkNow(triggerAutomation: Bool = false) async {
        let obs = await PhysicalNetworkObserver.inspectCurrentNow()
        currentPhysicalNetwork = obs
        if triggerAutomation {
            await evaluateAndApplyNetworkAutomationIfNeeded(for: obs, userTriggered: false)
        }
    }

    public func readAndAuthorizeCurrentWiFiSSID() async -> String? {
        let ssid = await WiFiSSIDLocationBridge.shared.readCurrentSSIDRequestingPermissionIfNeeded()
        let obs = await PhysicalNetworkObserver.inspectCurrentNow()
        currentPhysicalNetwork = obs
        return ssid ?? obs.wifiSSID
    }

    private func handlePhysicalNetworkChanged(_ observation: PhysicalNetworkObservation) async {
        let changed = currentPhysicalNetwork != observation
        currentPhysicalNetwork = observation
        guard changed else { return }
        await evaluateAndApplyNetworkAutomationIfNeeded(for: observation, userTriggered: false)
    }

    public func applyUpdatedNetworkAutomation(evaluateImmediately: Bool = true) async {
        tunnel.onDemandEnabled = tunnel.automation.isEnabled
        if tunnel.automation.isEnabled {
            manualStopSuppressedAutomation = false
        }
        savePersistedState()

        if let defNode = selectedNode {
            let useProxyOnly = usesInProcessProxyRuntime || tunnel.workMode == .systemProxy
            vpnController.buildAndSaveSceneAutomationCatalog(
                defaultNode: defNode,
                allNodes: nodes,
                routing: routing,
                tunnel: tunnel,
                preferences: preferences,
                useProxyInboundsOnly: useProxyOnly,
                socksPort: activeLocalSocksPort ?? 10809,
                httpProxyPort: activeLocalHttpPort ?? 10810,
                metricsPort: activeMetricsPort ?? 18587
            )
        }

        await vpnController.syncOnDemandRulesIfInstalled(
            tunnel: tunnel,
            allowEnableOnDemand: tunnel.automation.isEnabled && !manualStopSuppressedAutomation
        )

        if !tunnel.automation.isEnabled {
            activeSceneRuleSummary = nil
            if isInDirectStandbyMode && connectionStatus == .connected {
                // Exit direct standby back to user's selected proxy node cleanly
                isInDirectStandbyMode = false
                activeAutomatedRuntimeKey = nil
                await reconnectActiveSession()
            } else {
                publishWidgetState()
            }
            return
        }

        if evaluateImmediately {
            let obs = await PhysicalNetworkObserver.inspectCurrentNow()
            currentPhysicalNetwork = obs
            await evaluateAndApplyNetworkAutomationIfNeeded(for: obs, userTriggered: true)
        }
    }

    private func syncActiveTunnelSceneStatusIfNeeded() async {
        guard connectionStatus == .connected,
              let reply = await vpnController.sendSceneAutomationCommandToTunnel("queryActiveScene") else {
            return
        }
        applyTunnelSceneReply(reply)
    }

    private func applyTunnelSceneReply(_ reply: [String: Any]) {
        if let key = reply["activeRuntimeKey"] as? String {
            activeAutomatedRuntimeKey = key
        }
        if let standby = reply["isDirectStandby"] as? Bool {
            isInDirectStandbyMode = standby
        }
        if let sName = reply["serverName"] as? String, !sName.isEmpty {
            activeServerSnapshotName = sName
        }
        if let rLabel = reply["matchedRuleLabel"] as? String, !rLabel.isEmpty {
            activeSceneRuleSummary = rLabel
        }
        publishWidgetState(reloadWidgets: true)
    }

    private func evaluateAndApplyNetworkAutomationIfNeeded(
        for observation: PhysicalNetworkObservation,
        userTriggered: Bool
    ) async {
        guard tunnel.automation.isEnabled else { return }
        guard !isConnectionPaused else { return }
        if manualStopSuppressedAutomation && !userTriggered {
            return
        }
        guard !isApplyingAutomatedSceneTransition else { return }

        // If a kernel NetworkExtension `utun` session is currently active, let `PacketTunnelProvider` hot-swap in-place!
        if connectionStatus == .connected && activeSessionUsedKernelUtun {
            if let reply = await vpnController.sendSceneAutomationCommandToTunnel("reloadSceneAutomation") {
                applyTunnelSceneReply(reply)
                return
            }
        }

        // On real iOS / iPadOS when disconnected and not user-triggered, `nesessionmanager` handles background wakeup;
        // when foregrounded or on macOS / Simulator in-process runtime, execute the scene rule directly:
        let decision = SmartNetworkSceneEvaluator.evaluate(
            observation: observation,
            config: tunnel.automation
        )
        activeSceneRuleSummary = decision.matchedRuleLabel

        switch decision.target {
        case .keepCurrent:
            publishWidgetState(reloadWidgets: false)
            return

        case .directBypass:
            if tunnel.automation.strategy == .alwaysOnSmartKeeper {
                // If already connected (or user armed Smart Keeper), run in 0-overhead Pure Direct Standby!
                guard connectionStatus == .connected || userTriggered else { return }
                guard !isInDirectStandbyMode || activeAutomatedRuntimeKey != "direct-standby" else { return }
                guard selectedNode != nil else { return }
                isApplyingAutomatedSceneTransition = true
                defer { isApplyingAutomatedSceneTransition = false }
                await startDirectStandbySession(ruleLabel: decision.matchedRuleLabel)
            } else {
                // System On-Demand strategy: disconnect completely on direct networks
                if connectionStatus == .connected || connectionStatus == .connecting {
                    isApplyingAutomatedSceneTransition = true
                    defer { isApplyingAutomatedSceneTransition = false }
                    await disconnect(preservePausedState: false, isAutomatedDisconnect: true)
                    activeSceneRuleSummary = decision.matchedRuleLabel
                    showBanner(trFormat("已命中「%@」，自动断开代理恢复直连", decision.matchedRuleLabel), tone: .info)
                }
            }

        case .defaultNode, .specificNode:
            let resolvedNode: ServerNode? = {
                if case let .specificNode(id) = decision.target,
                   let found = nodes.first(where: { $0.id == id }) {
                    return found
                }
                return selectedNode
            }()
            guard let targetNode = resolvedNode else { return }
            let desiredKey = decision.target.runtimeKey ?? "default-node"

            if connectionStatus == .connected
                && !isInDirectStandbyMode
                && (activeAutomatedRuntimeKey == desiredKey || activeServerSnapshotName == targetNode.name) {
                activeAutomatedRuntimeKey = desiredKey
                publishWidgetState(reloadWidgets: false)
                return
            }

            isApplyingAutomatedSceneTransition = true
            defer { isApplyingAutomatedSceneTransition = false }

            if connectionStatus == .connected || connectionStatus == .connecting {
                await vpnController.stopTunnel(manualUserStop: false)
                try? await Task.sleep(nanoseconds: 220_000_000)
            }
            await connect(
                explicitNode: targetNode,
                automatedSceneDecision: decision
            )
        }
    }

    private func startDirectStandbySession(ruleLabel: String) async {
        let isAuthorized = await licenseManager.ensureAuthorizedForConnection()
        guard isAuthorized, let defNode = selectedNode else { return }

        if connectionStatus == .connected || connectionStatus == .connecting {
            await vpnController.stopTunnel(manualUserStop: false)
            try? await Task.sleep(nanoseconds: 200_000_000)
        }

        var directRouting = routing
        directRouting.mode = .directAll
        let directNode = VPNController.makeSyntheticDirectStandbyNode()

        do {
            flushActiveSessionTrafficAccounting()
            isInDirectStandbyMode = true
            activeAutomatedRuntimeKey = "direct-standby"
            activeSceneRuleSummary = ruleLabel
            activeServerSnapshotName = tr("常驻直连待命")
            connectedExitIP = nil

            let started = try await vpnController.startTunnel(
                node: directNode,
                defaultCatalogNode: defNode,
                allNodes: nodes,
                routing: directRouting,
                tunnel: tunnel,
                preferences: preferences,
                overrideRoutingTitle: tr("纯直连待命")
            )
            activeRuntimeJSON = started.xrayJSON
            activeSessionUsedKernelUtun = started.usedKernelUtun
            let exposeLocalPorts = !started.usedKernelUtun && (usesInProcessProxyRuntime || tunnel.workMode == .systemProxy)
            activeSimulatorSocksPort = exposeLocalPorts ? started.socksPort : nil
            activeLocalHttpPort = exposeLocalPorts ? started.httpProxyPort : nil
            activeMetricsPort = started.metricsPort
            appliedRoutingSnapshot = routing
            appliedTunnelWorkMode = tunnel.workMode
            #if os(macOS)
            // In Direct Standby on macOS, clear global system proxy so 100% of apps use native direct sockets with zero hop!
            MacSystemProxyManager.clearSystemProxy()
            #endif
            publishWidgetState()
            showBanner(trFormat("常驻智能守护 · 已命中「%@」切入纯直连待命", ruleLabel), tone: .info)
        } catch {
            isInDirectStandbyMode = false
            activeAutomatedRuntimeKey = nil
        }
    }

    public func installAndAuthorizeUtunPermission() async {
        do {
            let snap = try await MacUtunExtensionManager.requestAndInstallUtunPermission(tunnelOptions: tunnel)
            utunPermissionSnapshot = snap
            tunnel.workMode = .vpnTUN
            savePersistedState()
            showBanner(tr("已成功安装并授权系统 utun 虚拟网卡描述文件"), tone: .success)
        } catch {
            utunPermissionSnapshot = await MacUtunExtensionManager.inspectPermissionSnapshot(expectedTunIPv4: tunnel.tunIPv4)
            showBanner(error.localizedDescription, tone: .error)
        }
    }

    #if os(macOS)
    public func setMacSystemProxyEnabled(_ enabled: Bool) {
        if enabled && connectionStatus == .connected && activeSessionUsedKernelUtun {
            showBanner(tr("当前已处于虚拟网卡全局接管模式，无需额外开启系统代理端口"), tone: .info)
            return
        }
        guard preferences.macConfigureSystemProxy != enabled else { return }
        preferences.macConfigureSystemProxy = enabled
        savePersistedState()
        if connectionStatus == .connected && !activeSessionUsedKernelUtun {
            if enabled {
                guard let socks = activeLocalSocksPort, let http = activeLocalHttpPort else { return }
                let applied = MacSystemProxyManager.applySystemProxy(
                    socksPort: socks,
                    httpPort: http,
                    customBypassDomains: preferences.macPro.parsedSystemProxyBypassDomains
                )
                if applied {
                    showBanner(tr("已启用 macOS 系统全局代理"), tone: .success)
                } else {
                    showBanner(tr("系统代理修改未生效，请检查系统网络权限或使用本地监听端口"), tone: .error)
                }
            } else {
                MacSystemProxyManager.clearSystemProxy()
                showBanner(tr("已关闭系统全局代理（仅保留本地端口）"), tone: .info)
            }
        }
    }

    public func prepareForTermination() async {
        physicalNetworkObserver.cancel()
        subscriptionAutoTimerTask?.cancel()
        exitIPProbeTask?.cancel()
        MacSystemProxyManager.clearSystemProxy()
        if connectionStatus == .connected || connectionStatus == .connecting {
            await disconnect()
        }
    }

    public func applyMacProHotReload() async {
        savePersistedState()
        guard connectionStatus == .connected else {
            showBanner(tr("Mac 专业内核参数已保存，将在下次开启连接时生效"), tone: .success)
            return
        }
        await disconnect()
        try? await Task.sleep(nanoseconds: 250_000_000)
        await connect()
        if connectionStatus == .connected {
            showBanner(tr("已实时应用最新高级网络参数"), tone: .success)
        }
    }
    #endif

    /// Collects any referenced `chain-hop-<UUID>` outbounds (including `.rawFullConfig` Xray hops and ephemeral loopback bridges for `.extraCore` hops)
    /// so isolated Xray ping/validation configs resolve `dialerProxy` end-to-end.
    private func resolveChainHelperOutbounds(
        for rawJSON: String,
        ephemeralSidecarsOut: inout [Int32]
    ) -> [[String: Any]] {
        var helpers: [[String: Any]] = []
        var visited = Set<UUID>()

        func extractDialerProxy(from jsonStr: String) -> String? {
            guard let data = jsonStr.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return nil
            }
            let primary: [String: Any]
            if let outs = obj["outbounds"] as? [[String: Any]] {
                guard let firstProxy = outs.first(where: {
                    let p = (($0["protocol"] as? String) ?? "").lowercased()
                    return !p.isEmpty && p != "freedom" && p != "blackhole" && p != "dns"
                }) else { return nil }
                primary = firstProxy
            } else {
                primary = obj
            }
            let norm = LibXrayBridge.normalizeOutboundForXray26(primary)
            guard let stream = norm["streamSettings"] as? [String: Any],
                  let sockopt = stream["sockopt"] as? [String: Any],
                  let dp = sockopt["dialerProxy"] as? String else {
                return nil
            }
            return dp
        }

        var currentJSON = rawJSON
        for _ in 0..<4 {
            guard let dp = extractDialerProxy(from: currentJSON),
                  dp.hasPrefix("chain-hop-"),
                  let hopUUID = UUID(uuidString: String(dp.dropFirst("chain-hop-".count))),
                  visited.insert(hopUUID).inserted,
                  let hopNode = nodes.first(where: { $0.id == hopUUID }) else {
                break
            }

            if hopNode.engineKind == .xray,
               let rawHopObj = hopNode.extractedPrimaryOutboundDictionary() {
                var hopObj = LibXrayBridge.normalizeOutboundForXray26(rawHopObj)
                hopObj["tag"] = dp
                hopObj.removeValue(forKey: "name")
                helpers.append(hopObj)
                currentJSON = hopNode.jsonText
            } else if hopNode.engineKind == .extraCore,
                      let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: hopNode.jsonText),
                      let ephPort = SuperExtraCoreBridge.allocateEphemeralLoopbackPort(),
                      let sidecarJSON = try? spec.buildBridgeConfigJSON(listenPort: ephPort),
                      let handle = SuperExtraCoreBridge.startEphemeralInstance(listenPort: ephPort, configJSON: sidecarJSON) {
                ephemeralSidecarsOut.append(handle)
                helpers.append([
                    "tag": dp,
                    "protocol": "socks",
                    "settings": [
                        "address": SuperRayConstants.proxyHost,
                        "port": ephPort,
                    ],
                ])
                break
            } else {
                break
            }
        }
        return helpers
    }

    private func resolveChainHelperOutbounds(for rawJSON: String) -> [[String: Any]] {
        var unused: [Int32] = []
        return resolveChainHelperOutbounds(for: rawJSON, ephemeralSidecarsOut: &unused)
    }

    private func scheduleConnectedExitIPProbe() {
        exitIPProbeTask?.cancel()
        exitIPProbeTask = Task { @MainActor [weak self] in
            let isTorSession = self?.selectedNode?.engineKind == .torOnion
            if isTorSession {
                // Allow Tor 3-hop onion circuit bootstrap up to ~15s before probing exit IP
                for _ in 0..<15 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard let self, !Task.isCancelled, self.connectionStatus == .connected else { return }
                    if let prog = TorOnionRuntimeController.shared.queryBootstrapProgress(), prog.percent >= 100 {
                        break
                    }
                }
            } else {
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
            guard let self, !Task.isCancelled, self.connectionStatus == .connected else { return }
            await self.refreshConnectedExitIP(force: true)

            // Post-connect real traffic verification: if exit IP failed to resolve while connected in proxy mode,
            // verify actual proxy reachability and pinpoint the exact fault (port closed / wrong UUID / TLS mismatch)
            guard !Task.isCancelled,
                  self.connectionStatus == .connected,
                  self.connectedExitIP == nil,
                  !self.isInDirectStandbyMode,
                  self.routing.mode != .directAll,
                  let current = self.selectedNode else {
                return
            }

            let probeURL = self.preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? LatencyProbeService.defaultGoogleURLTestAddress
                : self.preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let liveCheck = await LatencyProbeService.probeViaActiveTunnel(
                testURLString: probeURL,
                localSocksProxyPort: self.activeLocalSocksPort,
                localHttpProxyPort: self.activeLocalHttpPort,
                timeoutSeconds: 4
            )
            guard !Task.isCancelled,
                  self.connectionStatus == .connected,
                  liveCheck.delayMs == nil else {
                return
            }

            let report = await ConnectionFaultDiagnoserService.diagnoseNodeFailure(
                node: current,
                allNodes: self.nodes,
                isLocalNetworkOffline: self.currentPhysicalNetwork.interfaceKind == .offline,
                rawErrorText: liveCheck.error,
                runtimeErrorLog: self.readRuntimeLog(errorLog: true)
            )
            self.applyNodePingOutcome(nodeID: current.id, delayMs: nil, error: report.shortBadge)
            self.savePersistedState()
            self.showBanner(report.title, tone: .error)
            self.activeConnectionDiagnosis = report
        }
    }

    public func refreshConnectedExitIP(force: Bool = false) async {
        guard connectionStatus == .connected else {
            connectedExitIP = nil
            isDetectingExitIP = false
            return
        }
        if isDetectingExitIP { return }
        if !force, let existing = connectedExitIP,
           Date().timeIntervalSince(existing.detectedAt) < 90 {
            return
        }
        isDetectingExitIP = true
        let proxyPort = (!activeSessionUsedKernelUtun && (usesInProcessProxyRuntime || (appliedTunnelWorkMode ?? tunnel.workMode) == .systemProxy))
            ? (activeLocalHttpPort ?? 10810)
            : nil
        let result = await PublicIPDetectorService.detectProxyExitRegion(localHttpProxyPort: proxyPort)
        if connectionStatus == .connected, let result {
            connectedExitIP = result
        }
        isDetectingExitIP = false
    }

    public func refreshDetectedPublicIP(force: Bool = false) async {
        if isDetectingPublicIP { return }
        if !force, let existing = detectedPublicIP,
           Date().timeIntervalSince(existing.detectedAt) < 120 {
            return
        }
        isDetectingPublicIP = true
        let vpnActive = connectionStatus == .connected || connectionStatus == .connecting
        if let info = await PublicIPDetectorService.detectCurrentRegion(isVPNActive: vpnActive) {
            detectedPublicIP = info
        }
        isDetectingPublicIP = false
    }

    // MARK: - Connection Lifecycle

    public func toggleConnection() async {
        switch connectionStatus {
        case .connected, .connecting:
            await disconnect()
        case .disconnected, .failed:
            if isConnectionPaused {
                await resumePausedConnection()
            } else {
                await connect()
            }
        case .disconnecting:
            break
        }
    }

    public func pauseConnection() async {
        guard connectionStatus == .connected || connectionStatus == .connecting else { return }
        pausedSessionNodeID = selectedNode?.id
        isConnectionPaused = true
        await disconnect(preservePausedState: true)
        publishWidgetState()
        showBanner(tr("已暂停代理连接，可随时一键恢复"), tone: .info)
    }

    public func resumePausedConnection() async {
        let resumeTarget = pausedSessionNodeID.flatMap { id in nodes.first(where: { $0.id == id }) } ?? selectedNode
        isConnectionPaused = false
        pausedSessionNodeID = nil
        await connect(explicitNode: resumeTarget)
    }

    public func reconnectActiveSession() async {
        guard connectionStatus == .connected else {
            await toggleConnection()
            return
        }
        let target = selectedNode
        await disconnect()
        try? await Task.sleep(nanoseconds: 280_000_000)
        await connect(explicitNode: target)
    }

    public func connect(
        explicitNode: ServerNode? = nil,
        automatedSceneDecision: ResolvedNetworkSceneDecision? = nil
    ) async {
        guard hasAcceptedFirstLaunchDisclaimer else {
            connectionStatus = .disconnected
            showingToolDisclaimerModal = true
            return
        }

        let isAuthorized = await licenseManager.ensureAuthorizedForConnection()
        guard isAuthorized else {
            connectionStatus = .disconnected
            #if os(macOS)
            MacWindowActivationHelper.bringMainWorkspaceToFront()
            #endif
            showingLicenseGateSheet = true
            showBanner(tr("尚未检测到 App Store 正版购买凭证，请先验证或购买授权"), tone: .error)
            return
        }

        manualStopSuppressedAutomation = false
        isConnectionPaused = false
        pausedSessionNodeID = nil

        // If user clicked main Connect while Smart Network Scene Automation is enabled, respect the active network rule!
        if explicitNode == nil && automatedSceneDecision == nil && tunnel.automation.isEnabled {
            let obs = await PhysicalNetworkObserver.inspectCurrentNow()
            currentPhysicalNetwork = obs
            let decision = SmartNetworkSceneEvaluator.evaluate(observation: obs, config: tunnel.automation)
            switch decision.target {
            case .directBypass:
                if tunnel.automation.strategy == .alwaysOnSmartKeeper {
                    await startDirectStandbySession(ruleLabel: decision.matchedRuleLabel)
                    return
                }
            case let .specificNode(specificID):
                if let sceneNode = nodes.first(where: { $0.id == specificID }) {
                    await connect(explicitNode: sceneNode, automatedSceneDecision: decision)
                    return
                }
            case .defaultNode:
                activeSceneRuleSummary = decision.matchedRuleLabel
                activeAutomatedRuntimeKey = "default-node"
            case .keepCurrent:
                break
            }
        }

        var targetNode = explicitNode ?? selectedNode

        // Only auto-pick fastest single outbound when the user clicked general Connect
        // (never override an explicitly clicked node, a Load Balancer, or a Raw Full Config!)
        if explicitNode == nil,
           preferences.autoSelectFastest,
           targetNode?.kind != .loadBalancer,
           targetNode?.kind != .rawFullConfig {
            let candidates = nodes.filter { $0.kind == .outbound }
            if !candidates.isEmpty && !candidates.contains(where: { $0.latencyMs != nil }) {
                // No node has been speed-tested yet — run a fast pre-flight probe on up to 8 candidates
                let quickSlice = Array(candidates.prefix(8))
                let url = preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? LatencyProbeService.defaultGoogleURLTestAddress
                    : preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines)
                var quickEphemeralSidecars: [Int32] = []
                defer {
                    if !quickEphemeralSidecars.isEmpty {
                        SuperExtraCoreBridge.stopInstances(quickEphemeralSidecars)
                    }
                }
                let configs: [(UUID, String)] = quickSlice.filter { $0.engineKind == .xray }.compactMap { item in
                    guard let cfg = LibXrayBridge.makeOfficialPingConfigJSON(
                        from: item.jsonText,
                        isFullConfig: false,
                        supplementalOutbounds: resolveChainHelperOutbounds(
                            for: item.jsonText,
                            ephemeralSidecarsOut: &quickEphemeralSidecars
                        )
                    ) else {
                        return nil
                    }
                    return (item.id, cfg)
                }
                if !configs.isEmpty,
                   let outcomes = try? await LibXrayBridge.pingOutbounds(
                       configs.map(\.1),
                       url: url,
                       timeoutSeconds: min(4, max(2, preferences.pingTimeoutSeconds))
                   ) {
                    for (idx, pair) in configs.enumerated() where idx < outcomes.count {
                        applyNodePingOutcome(nodeID: pair.0, delayMs: outcomes[idx].delayMs, error: outcomes[idx].error)
                    }
                }
                for extraItem in quickSlice where extraItem.engineKind == .extraCore {
                    if let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: extraItem.jsonText) {
                        let res = await SuperExtraCoreBridge.pingSpec(
                            spec,
                            testURL: url,
                            timeoutSeconds: min(4, max(2, preferences.pingTimeoutSeconds))
                        )
                        applyNodePingOutcome(nodeID: extraItem.id, delayMs: res.delayMs, error: res.error)
                    }
                }
            }
            if let fastest = nodes
                .filter({ $0.kind == .outbound && $0.latencyMs != nil })
                .min(by: { ($0.latencyMs ?? Int.max) < ($1.latencyMs ?? Int.max) }) {
                targetNode = fastest
                selectedNodeID = fastest.id
                savePersistedState()
            }
        }

        guard let node = targetNode else {
            connectionStatus = .failed
            connectionFailureSequence &+= 1
            showBanner(tr("请先导入或选择一个服务器节点"), tone: .error)
            return
        }

        if selectedNodeID == nil {
            selectedNodeID = node.id
            savePersistedState()
        }

        do {
            isInDirectStandbyMode = false
            if let automatedSceneDecision {
                activeSceneRuleSummary = automatedSceneDecision.matchedRuleLabel
                activeAutomatedRuntimeKey = automatedSceneDecision.target.runtimeKey ?? "default-node"
            } else if !tunnel.automation.isEnabled {
                activeSceneRuleSummary = nil
                activeAutomatedRuntimeKey = nil
            }
            beginSessionTrafficAccounting(for: node)
            activeServerSnapshotName = node.name
            connectedExitIP = nil
            let started = try await vpnController.startTunnel(
                node: node,
                defaultCatalogNode: selectedNode ?? node,
                allNodes: nodes,
                routing: routing,
                tunnel: tunnel,
                preferences: preferences
            )
            activeRuntimeJSON = started.xrayJSON
            activeSessionUsedKernelUtun = started.usedKernelUtun
            let exposeLocalPorts = !started.usedKernelUtun && (usesInProcessProxyRuntime || tunnel.workMode == .systemProxy)
            activeSimulatorSocksPort = exposeLocalPorts ? started.socksPort : nil
            activeLocalHttpPort = exposeLocalPorts ? started.httpProxyPort : nil
            activeMetricsPort = started.metricsPort
            appliedRoutingSnapshot = routing
            appliedTunnelWorkMode = tunnel.workMode
            #if os(macOS)
            if started.usedKernelUtun {
                MacSystemProxyManager.clearSystemProxy()
            } else if preferences.macConfigureSystemProxy || routing.macPerAppVPN.isEffectivelyActive {
                MacSystemProxyManager.applySystemProxy(
                    socksPort: started.socksPort,
                    httpPort: started.httpProxyPort,
                    customBypassDomains: preferences.macPro.parsedSystemProxyBypassDomains
                )
            } else {
                MacSystemProxyManager.clearSystemProxy()
            }
            #endif
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 700_000_000)
                await self?.refreshUtunPermissionStatus()
            }
            scheduleConnectedExitIPProbe()
            publishWidgetState()
            if let automatedSceneDecision {
                showBanner(
                    trFormat("已命中「%@」，自动连接「%@」", automatedSceneDecision.matchedRuleLabel, node.name),
                    tone: .success
                )
            }
        } catch let vpnErr as SuperRayVPNClientError {
            switch vpnErr {
            case .l2tpProfileDispatchedToSystem:
                flushActiveSessionTrafficAccounting()
                connectionStatus = .disconnected
                activeServerSnapshotName = nil
                connectedExitIP = nil
                showBanner(vpnErr.localizedDescription, tone: .info)
                publishWidgetState()
            default:
                connectionStatus = .failed
                connectionFailureSequence &+= 1
                activeServerSnapshotName = nil
                connectedExitIP = nil
                #if os(macOS)
                MacSystemProxyManager.clearSystemProxy()
                #endif
                showBanner(vpnErr.localizedDescription, tone: .error)
                publishWidgetState()
            }
        } catch {
            connectionStatus = .failed
            connectionFailureSequence &+= 1
            activeServerSnapshotName = nil
            connectedExitIP = nil
            #if os(macOS)
            MacSystemProxyManager.clearSystemProxy()
            #endif
            let report = await ConnectionFaultDiagnoserService.diagnoseNodeFailure(
                node: node,
                allNodes: nodes,
                isLocalNetworkOffline: currentPhysicalNetwork.interfaceKind == .offline,
                rawErrorText: error.localizedDescription,
                runtimeErrorLog: readRuntimeLog(errorLog: true)
            )
            applyNodePingOutcome(nodeID: node.id, delayMs: nil, error: report.shortBadge)
            showBanner(report.title, tone: .error)
            activeConnectionDiagnosis = report
            publishWidgetState()
        }
    }

    public func rotateTorOnionCircuit() async {
        guard connectionStatus == .connected else { return }
        let ok = await vpnController.rotateActiveTorCircuit()
        if ok {
            HapticsManager.playLightTap()
            connectedExitIP = nil
            showBanner(tr("已签发全新 Tor 三跳洋葱身份链路 (NEWNYM)"), tone: .success)
            scheduleConnectedExitIPProbe()
        } else {
            showBanner(tr("Tor 控制端口尚未完成引导，请稍候再试"), tone: .info)
        }
    }

    public func disconnect(
        preservePausedState: Bool = false,
        isAutomatedDisconnect: Bool = false
    ) async {
        if !isAutomatedDisconnect {
            manualStopSuppressedAutomation = true
        }
        if !preservePausedState {
            isConnectionPaused = false
            pausedSessionNodeID = nil
        }
        isInDirectStandbyMode = false
        if !isAutomatedDisconnect {
            activeSceneRuleSummary = nil
        }
        activeAutomatedRuntimeKey = nil
        exitIPProbeTask?.cancel()
        connectedExitIP = nil
        isDetectingExitIP = false
        activeSessionUsedKernelUtun = false
        #if os(macOS)
        MacSystemProxyManager.clearSystemProxy()
        #endif
        await vpnController.stopTunnel(manualUserStop: !isAutomatedDisconnect)
        await refreshUtunPermissionStatus()
    }

    public func setRoutingModeQuickly(_ mode: RoutingMode) {
        guard routing.mode != mode else { return }
        routing.mode = mode
        savePersistedState()
        publishWidgetState()
        if connectionStatus == .connected {
            Task { await reapplyRoutingChanges() }
        } else {
            showBanner("\(tr("已切换分流模式"))：\(mode.title)", tone: .info)
        }
    }

    public func pingSelectedNode() {
        guard let node = selectedNode, !isPinging else { return }
        pingNodes([node])
    }

    #if os(macOS)
    public enum MacTakeoverQuickPreset: Equatable {
        case kernelUtun
        case systemGlobalProxy
        case localPortsOnly
    }

    public var activeMacTakeoverPreset: MacTakeoverQuickPreset {
        if tunnel.workMode == .vpnTUN {
            return .kernelUtun
        }
        return preferences.macConfigureSystemProxy ? .systemGlobalProxy : .localPortsOnly
    }

    public func setMacTakeoverPreset(_ preset: MacTakeoverQuickPreset) {
        let oldWorkMode = tunnel.workMode
        switch preset {
        case .kernelUtun:
            tunnel.workMode = .vpnTUN
            savePersistedState()
            if connectionStatus == .connected && oldWorkMode != .vpnTUN {
                Task { await reapplyRoutingChanges() }
            }
        case .systemGlobalProxy:
            tunnel.workMode = .systemProxy
            setMacSystemProxyEnabled(true)
            savePersistedState()
            if connectionStatus == .connected && oldWorkMode != .systemProxy {
                Task { await reapplyRoutingChanges() }
            }
        case .localPortsOnly:
            tunnel.workMode = .systemProxy
            setMacSystemProxyEnabled(false)
            savePersistedState()
            if connectionStatus == .connected && oldWorkMode != .systemProxy {
                Task { await reapplyRoutingChanges() }
            }
        }
    }

    public func triggerMacNavigate(to tab: MacRequestedTab) {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = tab
    }

    public func triggerMacCreateManualNode() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = .servers
        pendingMacModalAction = .createManualNode
    }

    public func triggerMacCreateLoadBalancer() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = .servers
        pendingMacModalAction = .createLoadBalancer
    }

    public func triggerMacEditSelectedNode() {
        guard let node = selectedNode else {
            triggerMacCreateManualNode()
            return
        }
        Task { @MainActor in
            guard await authorizeSensitiveAction(reason: tr("请验证身份以查看或编辑受保护的节点密钥配置")) else { return }
            MacWindowActivationHelper.bringMainWorkspaceToFront()
            pendingMacTabRequest = .servers
            pendingMacModalAction = .editNode(node)
        }
    }

    public func triggerMacDeleteSelectedNodePrompt() {
        guard selectedNode != nil else { return }
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = .servers
        confirmDeleteSelectedNodeOnMac = true
    }

    public func triggerMacPickRoutingRegions() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = .routing
        pendingMacModalAction = .pickRoutingRegions
    }

    public func triggerMacOpenNetworkAutomation() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacModalAction = .manageNetworkAutomation
    }

    public func triggerMacCreateSubscription() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = .servers
        pendingMacModalAction = .createSubscription
    }

    public func triggerMacShareSelectedNode() {
        guard let node = selectedNode else { return }
        Task { @MainActor in
            guard await authorizeSensitiveAction(reason: tr("请验证身份以展示节点分享二维码或导出配置")) else { return }
            MacWindowActivationHelper.bringMainWorkspaceToFront()
            pendingMacTabRequest = .servers
            pendingMacModalAction = .shareNode(node)
        }
    }

    public func triggerMacManageTrafficPlans(preselectedNodeID: UUID? = nil) {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacModalAction = .manageTrafficPlans(preselectedNodeID: preselectedNodeID)
    }

    public func triggerMacOpenGeodataUpdater() {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        pendingMacTabRequest = .settings
        pendingMacModalAction = .updateGeodata
    }

    public func triggerMacScanScreenQRCode() async {
        let outcome = await MacScreenQRScanner.scanAllScreens()
        switch outcome {
        case let .found(payloads):
            HapticsManager.playLightTap()
            await importScannedQRText(payloads.joined(separator: "\n"))
        case .permissionRequired:
            MacWindowActivationHelper.bringMainWorkspaceToFront()
            showBanner(tr("请在系统设置「录屏与系统录音」中允许 SuperRay 以识别屏幕二维码"), tone: .info)
            MacScreenQRScanner.openSystemScreenCaptureSettings()
        case .noQRCodeOnScreen:
            MacWindowActivationHelper.bringMainWorkspaceToFront()
            showBanner(tr("未在当前屏幕上发现二维码，请将二维码显示在屏幕画面中再试"), tone: .info)
        }
    }

    public func copyMacTerminalProxyCommand() {
        let socks = activeLocalSocksPort ?? preferences.macPro.preferredSocksPort
        let http = activeLocalHttpPort ?? preferences.macPro.preferredHttpPort
        let cmd = "export https_proxy=http://127.0.0.1:\(http) http_proxy=http://127.0.0.1:\(http) all_proxy=socks5://127.0.0.1:\(socks)"
        PlatformClipboard.setString(cmd)
        showBanner(tr("已复制终端代理环境变量命令"), tone: .success)
    }
    #endif

    public var hasPendingRoutingChanges: Bool {
        guard connectionStatus == .connected, let applied = appliedRoutingSnapshot else {
            return false
        }
        return applied != routing || (appliedTunnelWorkMode != nil && appliedTunnelWorkMode != tunnel.workMode)
    }

    public func reapplyRoutingChanges() async {
        savePersistedState()
        guard connectionStatus == .connected else { return }
        await disconnect()
        try? await Task.sleep(nanoseconds: 320_000_000)
        await connect()
        if connectionStatus == .connected || connectionStatus == .connecting {
            showBanner(tr("已应用最新 IP 分流规则"), tone: .success)
        }
    }

    public func selectNode(_ node: ServerNode, reconnectIfConnected: Bool = true) async {
        let changed = selectedNodeID != node.id
        selectedNodeID = node.id
        savePersistedState()
        publishWidgetState()
        if changed && reconnectIfConnected && connectionStatus == .connected {
            await disconnect()
            try? await Task.sleep(nanoseconds: 350_000_000)
            await connect(explicitNode: node)
        }
    }

    // MARK: - Import & Node Management

    public func importFromClipboard() async {
        guard let text = PlatformClipboard.getString()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            showBanner(tr("剪贴板为空，请先复制节点链接、订阅地址或 Xray JSON"), tone: .error)
            return
        }

        if (text.lowercased().hasPrefix("superray://")) && !text.contains("\n"),
           let url = URL(string: text) {
            await handleIncomingURL(url)
            return
        }

        if SubscriptionService.isLikelyRemoteSubscriptionURL(text) {
            let host = URL(string: text)?.host ?? tr("订阅源")
            let source = SubscriptionSource(name: host, url: text)
            await addOrUpdateSubscription(source, refreshNow: true)
            return
        }

        await importShareText(text)
    }

    @discardableResult
    public func importShareText(_ text: String, groupName: String = "默认分组") async -> Bool {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let trimmedInput = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if SubscriptionService.isLikelyRemoteSubscriptionURL(trimmedInput) {
            let preferredTitle = (groupName == "默认分组" || groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                ? (URL(string: trimmedInput)?.host ?? tr("订阅源"))
                : groupName.trimmingCharacters(in: .whitespacesAndNewlines)
            await addOrUpdateSubscription(
                SubscriptionSource(name: preferredTitle, url: trimmedInput),
                refreshNow: true
            )
            return true
        }

        // Handle routing quick links (`superray://routing?...`, `xray://routing?...`) directly
        if ThirdPartyRoutingImportService.isRoutingQuickLink(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return await importThirdPartyRoutingInput(text)
        }

        // Handle one or multiple exclusive `superray://` share links mixed in text or clipboard
        let superRayLines = lines.filter {
            let low = $0.lowercased()
            return low.hasPrefix("superray://") && !ThirdPartyRoutingImportService.isRoutingQuickLink(low)
        }
        let otherLines = lines.filter { !$0.lowercased().hasPrefix("superray://") }
        if !superRayLines.isEmpty {
            var importedAny = false
            for srLine in superRayLines {
                if let url = URL(string: srLine), await importSuperRayShareURL(url, silentBanner: superRayLines.count > 1) {
                    importedAny = true
                }
            }
            if otherLines.isEmpty {
                if importedAny && superRayLines.count > 1 {
                    showBanner(trFormat("成功导入 %d 条 SuperRay 专属分享配置", superRayLines.count), tone: .success)
                }
                return importedAny
            }
        }

        let remainingText = otherLines.isEmpty ? text : otherLines.joined(separator: "\n")

        // Also check if `remainingText` is a `.superray` package JSON pasted directly
        if let rawData = remainingText.data(using: .utf8),
           let pkg = SuperRayShareCodec.decodePackageData(rawData) {
            await applyImportedSharePackage(pkg)
            return true
        }

        // Check if `remainingText` is a standalone third-party routing config (Xray routing JSON / Clash payload / .list)
        if ThirdPartyRoutingImportService.looksLikeStandaloneRoutingDocument(remainingText) {
            return await importThirdPartyRoutingInput(
                remainingText,
                preferredName: groupName == "默认分组" ? "" : groupName
            )
        }

        do {
            let imported = try await SubscriptionService.parseImportContent(
                remainingText,
                groupName: groupName
            )
            nodes.insert(contentsOf: imported, at: 0)
            if selectedNodeID == nil {
                selectedNodeID = nodes.first?.id
            }
            savePersistedState()
            showBanner(trFormat("成功导入 %d 个节点配置", imported.count), tone: .success)
            publishWidgetState()
            return true
        } catch {
            showBanner(error.localizedDescription, tone: .error)
            return false
        }
    }

    public func importScannedQRText(_ scannedText: String) async {
        let lines = scannedText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }

        if lines.count == 1, let single = lines.first {
            let lower = single.lowercased()
            if lower.hasPrefix("superray://"), let url = URL(string: single) {
                await handleIncomingURL(url)
                return
            }
            if SubscriptionService.isLikelyRemoteSubscriptionURL(single) {
                let host = URL(string: single)?.host ?? tr("订阅源")
                await addOrUpdateSubscription(
                    SubscriptionSource(name: host, url: single),
                    refreshNow: true
                )
                return
            }
        }
        _ = await importShareText(lines.joined(separator: "\n"))
    }

    public func addOrUpdateMultiEngineNode(
        existingID: UUID? = nil,
        name: String,
        jsonText: String,
        groupName: String = "默认分组"
    ) throws {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var built = try SubscriptionService.buildNodeFromMultiEngineJSON(
            jsonText,
            groupName: groupName,
            fallbackName: trimmedName
        ) else {
            throw XrayCompilerError.invalidNodeJSON(tr("节点配置格式不受支持"))
        }
        if !trimmedName.isEmpty {
            built.name = trimmedName
        }

        let targetID = existingID ?? built.id
        if let existingID, let idx = nodes.firstIndex(where: { $0.id == existingID }) {
            built.id = existingID
            built.isFavorite = nodes[idx].isFavorite
            built.subscriptionID = nodes[idx].subscriptionID
            nodes[idx] = built
        } else {
            nodes.insert(built, at: 0)
            if selectedNodeID == nil {
                selectedNodeID = built.id
            }
        }
        savePersistedState()
        publishWidgetState()
        showBanner(tr("节点配置已校验并保存"), tone: .success)
        if connectionStatus == .connected, existingID != nil, selectedNodeID == targetID {
            Task { await reconnectActiveSession() }
        }
    }

    public func addOrUpdateManualNode(
        existingID: UUID? = nil,
        name: String,
        kind: NodeConfigKind,
        jsonText: String,
        groupName: String = "默认分组"
    ) async throws {
        if kind == .outbound && MultiEngineEnvelopeParser.detectEngine(from: jsonText) != .xray {
            try addOrUpdateMultiEngineNode(
                existingID: existingID,
                name: name,
                jsonText: jsonText,
                groupName: groupName
            )
            return
        }

        guard let data = jsonText.data(using: .utf8),
              let rawDict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw XrayCompilerError.invalidNodeJSON(tr("请输入合法的 JSON 对象"))
        }

        // Validate against LibXray (safe even while connected via isolated worker / out-of-process tunnel)
        if kind == .rawFullConfig {
            let dict = LibXrayBridge.normalizeFullConfigForXray26(rawDict)
            let prettyData = try JSONSerialization.data(
                withJSONObject: dict,
                options: [.prettyPrinted, .withoutEscapingSlashes]
            )
            let pretty = String(data: prettyData, encoding: .utf8) ?? jsonText
            try await LibXrayBridge.testXrayConfig(pretty)
            if let existingID, let idx = nodes.firstIndex(where: { $0.id == existingID }) {
                nodes[idx].name = name
                nodes[idx].kind = .rawFullConfig
                nodes[idx].protocolName = "RAW JSON"
                nodes[idx].jsonText = pretty
                nodes[idx].groupName = groupName
            } else {
                let created = ServerNode(
                    name: name.isEmpty ? tr("自定义 Raw 配置") : name,
                    kind: .rawFullConfig,
                    protocolName: "RAW JSON",
                    address: tr("完整 JSON 配置"),
                    port: 0,
                    transport: "TUN",
                    security: "CUSTOM",
                    jsonText: pretty,
                    groupName: groupName
                )
                nodes.insert(created, at: 0)
                if selectedNodeID == nil { selectedNodeID = created.id }
            }
        } else {
            let dict = LibXrayBridge.normalizeOutboundForXray26(rawDict)
            var sanitizedOutbound = dict
            if var stream = sanitizedOutbound["streamSettings"] as? [String: Any],
               var sockopt = stream["sockopt"] as? [String: Any],
               let dp = sockopt["dialerProxy"] as? String,
               dp.hasPrefix("chain-hop-") {
                if let hopID = UUID(uuidString: String(dp.dropFirst("chain-hop-".count))),
                   hopID == existingID || !nodes.contains(where: { $0.id == hopID }) {
                    throw XrayCompilerError.invalidNodeJSON(tr("所选前置链式代理节点不存在或不能指向自身"))
                }
                sockopt.removeValue(forKey: "dialerProxy")
                if sockopt.isEmpty {
                    stream.removeValue(forKey: "sockopt")
                } else {
                    stream["sockopt"] = sockopt
                }
                sanitizedOutbound["streamSettings"] = stream
            }
            let testWrapper: [String: Any] = [
                "inbounds": [
                    [
                        "tag": "socks-test",
                        "listen": "127.0.0.1",
                        "port": 10899,
                        "protocol": "socks",
                        "settings": ["auth": "noauth"],
                    ]
                ],
                "outbounds": [sanitizedOutbound],
            ]
            let testData = try JSONSerialization.data(withJSONObject: testWrapper)
            if let testString = String(data: testData, encoding: .utf8) {
                try await LibXrayBridge.testXrayConfig(testString)
            }
            var parsed = try ServerNode.fromOutboundDictionary(dict, groupName: groupName)
            if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parsed.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var shareDict = dict
            shareDict["tag"] = parsed.name
            if let share = try? await LibXrayBridge.convertOutboundsToShareLinks([shareDict]),
               !share.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parsed.shareLink = share.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let fallbackLink = SubscriptionService.makeFallbackXrayShareLink(forOutbound: shareDict, name: parsed.name) {
                parsed.shareLink = fallbackLink
            }
            if let existingID, let idx = nodes.firstIndex(where: { $0.id == existingID }) {
                parsed.id = existingID
                parsed.isFavorite = nodes[idx].isFavorite
                parsed.subscriptionID = nodes[idx].subscriptionID
                nodes[idx] = parsed
            } else {
                nodes.insert(parsed, at: 0)
                if selectedNodeID == nil { selectedNodeID = parsed.id }
            }
        }

        savePersistedState()
        showBanner(tr("节点配置已校验并保存"), tone: .success)
        if connectionStatus == .connected, let existingID, selectedNodeID == existingID {
            await reconnectActiveSession()
        }
    }

    // MARK: - Load Balancer Node & Standalone Core Hot-Update

    public func addOrUpdateLoadBalancerNode(
        existingID: UUID? = nil,
        name: String,
        config: LoadBalancerConfig
    ) throws {
        // Strictly reject nested balancers
        let validMemberIDs = config.memberNodeIDs.filter { id in
            nodes.contains { $0.id == id && $0.canJoinLoadBalancer }
        }
        guard validMemberIDs.count >= 2 else {
            throw XrayCompilerError.insufficientBalancerMembers
        }

        var sanitizedConfig = config
        sanitizedConfig.memberNodeIDs = validMemberIDs

        let metaObject: [String: Any] = [
            "type": "loadBalancer",
            "strategy": sanitizedConfig.strategy.rawValue,
            "memberCount": validMemberIDs.count,
            "probeURL": sanitizedConfig.probeURL,
            "probeIntervalSeconds": sanitizedConfig.probeIntervalSeconds,
            "concurrentFanout": sanitizedConfig.concurrentFanout,
        ]
        let metaData = try JSONSerialization.data(
            withJSONObject: metaObject,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        let metaText = String(data: metaData, encoding: .utf8) ?? "{}"

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "\(tr("负载均衡")) · \(sanitizedConfig.strategy.shortTitle)"
            : name.trimmingCharacters(in: .whitespacesAndNewlines)

        let bestMemberLatency = nodes
            .filter { validMemberIDs.contains($0.id) }
            .compactMap(\.latencyMs)
            .min()

        if let existingID, let idx = nodes.firstIndex(where: { $0.id == existingID }) {
            nodes[idx].name = cleanName
            nodes[idx].kind = .loadBalancer
            nodes[idx].protocolName = sanitizedConfig.strategy.shortTitle
            nodes[idx].address = trFormat("%d 个直通节点", validMemberIDs.count)
            nodes[idx].port = 0
            nodes[idx].transport = "BALANCER"
            nodes[idx].security = sanitizedConfig.strategy.rawValue.uppercased()
            nodes[idx].jsonText = metaText
            nodes[idx].balancerConfig = sanitizedConfig
            nodes[idx].latencyMs = bestMemberLatency
        } else {
            let created = ServerNode(
                name: cleanName,
                kind: .loadBalancer,
                protocolName: sanitizedConfig.strategy.shortTitle,
                address: trFormat("%d 个直通节点", validMemberIDs.count),
                port: 0,
                transport: "BALANCER",
                security: sanitizedConfig.strategy.rawValue.uppercased(),
                jsonText: metaText,
                groupName: tr("负载均衡"),
                latencyMs: bestMemberLatency,
                balancerConfig: sanitizedConfig
            )
            nodes.insert(created, at: 0)
            if selectedNodeID == nil {
                selectedNodeID = created.id
            }
        }

        savePersistedState()
        publishWidgetState()
        showBanner(tr("负载均衡节点已保存"), tone: .success)
    }

    public func updateGeodataDatabases(
        source: GeodataUpstreamSource,
        customGeoIPURL: String = "",
        customGeoSiteURL: String = "",
        onStage: @escaping @MainActor (String) -> Void
    ) async throws {
        let record = try await GeodataUpdateService.updateDatabases(
            source: source,
            customGeoIPURL: customGeoIPURL,
            customGeoSiteURL: customGeoSiteURL,
            onStageChange: onStage
        )
        installedGeodata = record
        geoipCategoryCount = record.geoipCategories
        geositeCategoryCount = record.geositeCategories
        showBanner(trFormat("GeoIP 数据库已更新（共 %d 个国家/地区分类）", record.geoipCategories), tone: .success)
        if connectionStatus == .connected {
            await reapplyRoutingChanges()
        }
    }

    public func restoreBundledGeodataDatabases() async {
        GeodataUpdateService.restoreBundledDatabases()
        installedGeodata = nil
        let datPath = SuperRayConstants.geodataDirectoryURL().path(percentEncoded: false)
        async let ipCount = LibXrayBridge.countGeoData(name: "geoip", geoType: "ip", datDir: datPath)
        async let siteCount = LibXrayBridge.countGeoData(name: "geosite", geoType: "domain", datDir: datPath)
        geoipCategoryCount = await ipCount
        geositeCategoryCount = await siteCount
        showBanner(tr("已恢复软件内置 GeoIP 与 GeoSite 数据库"), tone: .success)
        if connectionStatus == .connected {
            await reapplyRoutingChanges()
        }
    }

    public func toggleFavorite(_ nodeID: UUID) {
        guard let idx = nodes.firstIndex(where: { $0.id == nodeID }) else { return }
        nodes[idx].isFavorite.toggle()
        savePersistedState()
    }

    public func duplicateNode(_ nodeID: UUID) {
        guard let idx = nodes.firstIndex(where: { $0.id == nodeID }) else { return }
        var cloned = nodes[idx]
        cloned.id = UUID()
        cloned.name = "\(nodes[idx].name) (\(tr("副本")))"
        cloned.subscriptionID = nil
        cloned.createdAt = Date()
        nodes.insert(cloned, at: min(nodes.count, idx + 1))
        savePersistedState()
        showBanner(tr("已克隆节点副本"), tone: .success)
    }

    @discardableResult
    public func removeUnreachableNodes() -> Int {
        let activeConnectedID = (connectionStatus == .connected || connectionStatus == .connecting) ? selectedNodeID : nil
        let removedIDs = Set(
            nodes.filter { node in
                node.kind != .loadBalancer
                    && node.id != activeConnectedID
                    && node.latencyMs == nil
                    && node.lastTestError != nil
            }.map(\.id)
        )
        guard !removedIDs.isEmpty else {
            showBanner(tr("当前没有已测速超时的不可达节点"), tone: .info)
            return 0
        }
        let now = Date()
        for rid in removedIDs {
            deletedSyncTombstones[rid.uuidString] = now
        }
        nodes.removeAll { removedIDs.contains($0.id) }
        reconcileLoadBalancersAndSelection()
        savePersistedState()
        publishWidgetState()
        showBanner(trFormat("已清理 %d 个不可达节点", removedIDs.count), tone: .success)
        return removedIDs.count
    }

    @discardableResult
    public func deduplicateNodes() -> Int {
        var seenKeyToKeptID: [String: UUID] = [:]
        var remapOldToKept: [UUID: UUID] = [:]

        // First pass: determine best representative for each (protocol, address, port) signature
        let outboundCandidates = nodes.filter { $0.kind == .outbound && !$0.address.isEmpty && $0.port > 0 }
        var grouped: [String: [ServerNode]] = [:]
        for node in outboundCandidates {
            let key: String
            if node.engineKind == .torOnion {
                key = "tor|\(node.jsonText.hashValue)"
            } else {
                key = "\(node.protocolName.lowercased())|\(node.address.lowercased())|\(node.port)"
            }
            grouped[key, default: []].append(node)
        }

        for (key, list) in grouped where list.count > 1 {
            let best = list.sorted { lhs, rhs in
                if (lhs.id == selectedNodeID) != (rhs.id == selectedNodeID) {
                    return lhs.id == selectedNodeID
                }
                if lhs.isFavorite != rhs.isFavorite {
                    return lhs.isFavorite
                }
                switch (lhs.latencyMs, rhs.latencyMs) {
                case let (l?, r?): return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return false
                }
            }.first!
            seenKeyToKeptID[key] = best.id
            for item in list where item.id != best.id {
                remapOldToKept[item.id] = best.id
            }
        }

        guard !remapOldToKept.isEmpty else {
            showBanner(tr("未发现重复的服务器节点"), tone: .info)
            return 0
        }

        let now = Date()
        for (oldID, _) in remapOldToKept {
            deletedSyncTombstones[oldID.uuidString] = now
        }
        nodes.removeAll { remapOldToKept[$0.id] != nil }

        // Remap Load Balancer member references cleanly to the surviving deduplicated node
        for idx in nodes.indices where nodes[idx].kind == .loadBalancer {
            if let members = nodes[idx].balancerConfig?.memberNodeIDs {
                var dedupedMembers: [UUID] = []
                for mid in members {
                    let target = remapOldToKept[mid] ?? mid
                    if !dedupedMembers.contains(target) && nodes.contains(where: { $0.id == target }) {
                        dedupedMembers.append(target)
                    }
                }
                nodes[idx].balancerConfig?.memberNodeIDs = dedupedMembers
                nodes[idx].address = "\(dedupedMembers.count) 个直通节点"
            }
        }
        if let sel = selectedNodeID, let mapped = remapOldToKept[sel] {
            selectedNodeID = mapped
        }
        reconcileLoadBalancersAndSelection()
        savePersistedState()
        publishWidgetState()
        showBanner(trFormat("已合并清理 %d 个重复节点", remapOldToKept.count), tone: .success)
        return remapOldToKept.count
    }

    public func exportShareLinks(for targetNodes: [ServerNode]) -> String {
        targetNodes
            .compactMap(\.shareLink)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    public func exportSuperRayExclusiveLinks(for targetNodes: [ServerNode]) -> String {
        targetNodes
            .compactMap { SuperRayShareCodec.makeExclusiveNodeURL(for: $0, allNodes: nodes)?.absoluteString }
            .joined(separator: "\n")
    }

    public func importFromLocalFileURL(_ fileURL: URL) async {
        let secured = fileURL.startAccessingSecurityScopedResource()
        defer {
            if secured { fileURL.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else {
            showBanner(tr("无法读取所选配置文件"), tone: .error)
            return
        }
        // 1. Check if it is an exclusive `.superray` node/share package
        if let pkg = SuperRayShareCodec.decodePackageData(data) {
            await applyImportedSharePackage(pkg)
            return
        }
        // 2. Check if it is a full SuperRay backup archive
        if let _ = try? JSONDecoder().decode(SuperRayBackupArchive.self, from: data) {
            do {
                try restoreBackup(from: data)
                return
            } catch {
                // Fall through to node/share-link parser
            }
        }
        // 3. Parse as share links / Base64 subscription / Xray Outbound or Raw JSON / Third-Party Routing File
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            showBanner(tr("文件编码格式不受支持，请选择 UTF-8 文本或配置文件"), tone: .error)
            return
        }
        let baseTitle = fileURL.deletingPathExtension().lastPathComponent
        if ThirdPartyRoutingImportService.looksLikeStandaloneRoutingDocument(text, fileExtension: fileURL.pathExtension) {
            _ = await importThirdPartyRoutingInput(text, preferredName: baseTitle)
            return
        }
        await importShareText(text, groupName: baseTitle)
    }

    private func reconcileLoadBalancersAndSelection() {
        let validDirectIDs = Set(nodes.filter { $0.canJoinLoadBalancer }.map(\.id))
        for idx in nodes.indices where nodes[idx].kind == .loadBalancer {
            nodes[idx].balancerConfig?.memberNodeIDs.removeAll { !validDirectIDs.contains($0) }
            let remaining = nodes[idx].balancerConfig?.memberNodeIDs.count ?? 0
            nodes[idx].address = "\(remaining) 个直通节点"
        }
        if selectedNodeID == nil || !nodes.contains(where: { $0.id == selectedNodeID }) {
            selectedNodeID = nodes.first?.id
        }
    }

    public func deleteNode(_ nodeID: UUID) {
        deletedSyncTombstones[nodeID.uuidString] = Date()
        nodes.removeAll { $0.id == nodeID }
        for idx in nodes.indices where nodes[idx].kind == .loadBalancer {
            nodes[idx].balancerConfig?.memberNodeIDs.removeAll { $0 == nodeID }
            let remaining = nodes[idx].balancerConfig?.memberNodeIDs.count ?? 0
            nodes[idx].address = "\(remaining) 个直通节点"
        }
        if selectedNodeID == nodeID {
            selectedNodeID = nodes.first?.id
        }
        savePersistedState()
        publishWidgetState()
    }

    public func sortedNodes(
        searchText: String = "",
        favoritesOnly: Bool = false,
        subscriptionFilter: UUID? = nil
    ) -> [ServerNode] {
        var filtered = nodes.filter { node in
            if favoritesOnly && !node.isFavorite { return false }
            if let subID = subscriptionFilter, node.subscriptionID != subID { return false }
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if query.isEmpty { return true }
            return node.name.lowercased().contains(query)
                || node.address.lowercased().contains(query)
                || node.protocolName.lowercased().contains(query)
                || node.groupName.lowercased().contains(query)
        }

        switch sortOrder {
        case .manual:
            break
        case .name:
            filtered.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .latency:
            filtered.sort { lhs, rhs in
                switch (lhs.latencyMs, rhs.latencyMs) {
                case let (l?, r?): return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return lhs.name < rhs.name
                }
            }
        }
        return filtered
    }

    // MARK: - Batch & Single-Node Latency Testing (Google 204 URL Test + TCP Ping Fallback)

    public func pingSelectedNodeQuick() {
        guard let current = selectedNode else {
            showBanner(tr("请先导入或选择一个服务器节点"), tone: .error)
            return
        }
        pingNodes([current], announceSingleResult: true)
    }

    public func pingNodes(_ targetNodes: [ServerNode], announceSingleResult: Bool = false) {
        var outboundIDSet = Set<UUID>()
        var testable: [ServerNode] = []

        for item in targetNodes {
            switch item.kind {
            case .outbound:
                if outboundIDSet.insert(item.id).inserted {
                    testable.append(item)
                }
            case .loadBalancer:
                if let memberIDs = item.balancerConfig?.memberNodeIDs {
                    for mid in memberIDs {
                        if let member = nodes.first(where: { $0.id == mid && $0.canJoinLoadBalancer }),
                           outboundIDSet.insert(member.id).inserted {
                            testable.append(member)
                        }
                    }
                }
            case .rawFullConfig:
                if outboundIDSet.insert(item.id).inserted {
                    testable.append(item)
                }
            }
        }

        guard !testable.isEmpty else {
            showBanner(tr("没有可测速的节点"), tone: .info)
            return
        }

        pingTask?.cancel()
        isPinging = true
        var activeSpinners = Set(testable.map(\.id))
        for item in targetNodes where item.kind == .loadBalancer {
            activeSpinners.insert(item.id)
        }
        pingingNodeIDs = activeSpinners

        let url = preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? LatencyProbeService.defaultGoogleURLTestAddress
            : preferences.pingURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let probeMode = preferences.pingProbeMode
        let timeout = preferences.pingTimeoutSeconds
        // On iOS/iPadOS PacketTunnel VPN mode (utun captures outgoing sockets), probe the currently active node
        // directly over the live tunnel to avoid double-tunneling; everywhere else (including macOS connected
        // or disconnected via isolated `--libxray-ping-worker`) run 100% official Xray-core `pingBatch`!
        let iosSystemUtunActive = !usesInProcessProxyRuntime
            && connectionStatus == .connected
            && (appliedTunnelWorkMode ?? tunnel.workMode) != .systemProxy
        let liveConnectedNodeID = (connectionStatus == .connected) ? selectedNode?.id : nil
        let activeSocksPort = activeLocalSocksPort
        let activeHttpPort = activeLocalHttpPort

        pingTask = Task { @MainActor in
            defer {
                self.isPinging = false
                self.pingingNodeIDs.removeAll()
            }

            var okCount = 0
            var singleDelayValue: Int?

            if probeMode == .tcpPingOnly {
                let nodesSnapshot = self.nodes
                let tcpResults = await withTaskGroup(of: (UUID, SingleProbeOutcome).self) { group in
                    for node in testable {
                        group.addTask {
                            let protoUpper = node.protocolName.uppercased()
                            if node.engineKind == .torOnion {
                                if let torSpec = MultiEngineEnvelopeParser.decodeTor(from: node.jsonText),
                                   let frontID = torSpec.frontProxyNodeID,
                                   let frontNode = nodesSnapshot.first(where: { $0.id == frontID && $0.id != node.id }) {
                                    let res = await LatencyProbeService.measureTCPOrDirectPing(
                                        host: frontNode.address,
                                        port: frontNode.port,
                                        timeoutSeconds: timeout
                                    )
                                    return (node.id, res)
                                }
                                let res = await LatencyProbeService.measureTCPOrDirectPing(
                                    host: "128.31.0.39",
                                    port: 9101,
                                    timeoutSeconds: min(4, timeout)
                                )
                                return (node.id, res)
                            }
                            if node.kind == .rawFullConfig {
                                if let primary = node.extractedPrimaryOutboundDictionary(),
                                   let parsed = try? ServerNode.fromOutboundDictionary(LibXrayBridge.normalizeOutboundForXray26(primary)),
                                   !parsed.address.isEmpty,
                                   parsed.port > 0 {
                                    let res = await LatencyProbeService.measureTCPOrDirectPing(host: parsed.address, port: parsed.port, timeoutSeconds: timeout)
                                    return (node.id, res)
                                }
                            }
                            let isUDPProto = node.engineKind == .openVPN
                                || node.engineKind == .appleIKEv2
                                || node.engineKind == .appleCiscoIPSec
                                || node.engineKind == .systemL2TP
                                || ["TUIC V5", "TUIC", "HYSTERIA2", "HY2", "WIREGUARD", "MASQUE"].contains(protoUpper)
                            if isUDPProto {
                                let res = await LatencyProbeService.measureEnterpriseOrUDPProbe(
                                    host: node.address,
                                    port: node.port,
                                    engineKind: node.engineKind,
                                    transportProtocol: node.transport,
                                    timeoutSeconds: timeout
                                )
                                return (node.id, res)
                            }
                            let res = await LatencyProbeService.measureTCPOrDirectPing(
                                host: node.address,
                                port: node.port,
                                timeoutSeconds: timeout
                            )
                            return (node.id, res)
                        }
                    }
                    var collected: [(UUID, SingleProbeOutcome)] = []
                    for await pair in group {
                        collected.append(pair)
                    }
                    return collected
                }

                for (nodeID, res) in tcpResults {
                    self.applyNodePingOutcome(nodeID: nodeID, delayMs: res.delayMs, error: res.error)
                    self.pingingNodeIDs.remove(nodeID)
                    if let ms = res.delayMs {
                        okCount += 1
                        singleDelayValue = ms
                    }
                }
            } else {
                // Official Xray-core & Multi-Engine 1-RTT Real-Delay Measurement
                var officialBatchNodes: [(node: ServerNode, configJSON: String)] = []
                var extraCoreNodes: [(node: ServerNode, spec: ExtraCoreNodeSpec)] = []
                var tcpFallbackNodes: [(node: ServerNode, host: String, port: Int)] = []
                var ephemeralPingSidecars: [Int32] = []
                defer {
                    if !ephemeralPingSidecars.isEmpty {
                        SuperExtraCoreBridge.stopInstances(ephemeralPingSidecars)
                    }
                }

                for item in testable {
                    if item.id == liveConnectedNodeID && (iosSystemUtunActive || (activeHttpPort ?? 0) > 0) {
                        let liveRes = await LatencyProbeService.probeViaActiveTunnel(
                            testURLString: url,
                            localSocksProxyPort: activeSocksPort,
                            localHttpProxyPort: activeHttpPort,
                            timeoutSeconds: timeout
                        )
                        if let ms = liveRes.delayMs {
                            self.applyNodePingOutcome(nodeID: item.id, delayMs: ms, error: nil)
                            self.pingingNodeIDs.remove(item.id)
                            okCount += 1
                            singleDelayValue = ms
                            continue
                        }
                    }

                    switch item.engineKind {
                    case .extraCore:
                        if let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: item.jsonText) {
                            extraCoreNodes.append((node: item, spec: spec))
                        } else {
                            self.applyNodePingOutcome(nodeID: item.id, delayMs: nil, error: tr("节点配置无效"))
                            self.pingingNodeIDs.remove(item.id)
                        }

                    case .openVPN, .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
                        let fallbackPort = item.port > 0 ? item.port : (item.engineKind == .openVPN ? 1194 : 500)
                        tcpFallbackNodes.append((node: item, host: item.address, port: fallbackPort))

                    case .torOnion:
                        if let torSpec = MultiEngineEnvelopeParser.decodeTor(from: item.jsonText),
                           let frontID = torSpec.frontProxyNodeID,
                           let frontNode = self.nodes.first(where: { $0.id == frontID && $0.id != item.id }) {
                            if frontNode.engineKind == .extraCore,
                               let fSpec = MultiEngineEnvelopeParser.decodeExtraCore(from: frontNode.jsonText) {
                                let res = await SuperExtraCoreBridge.pingSpec(fSpec, testURL: url, timeoutSeconds: timeout)
                                self.applyNodePingOutcome(nodeID: item.id, delayMs: res.delayMs, error: res.error)
                                self.pingingNodeIDs.remove(item.id)
                                if let ms = res.delayMs {
                                    okCount += 1
                                    singleDelayValue = ms
                                }
                            } else if let fCfg = LibXrayBridge.makeOfficialPingConfigJSON(
                                from: frontNode.jsonText,
                                isFullConfig: frontNode.kind == .rawFullConfig,
                                supplementalOutbounds: self.resolveChainHelperOutbounds(
                                    for: frontNode.jsonText,
                                    ephemeralSidecarsOut: &ephemeralPingSidecars
                                )
                            ) {
                                officialBatchNodes.append((node: item, configJSON: fCfg))
                            } else {
                                self.pingingNodeIDs.remove(item.id)
                            }
                        } else {
                            // If custom bridges are configured, probe the first custom bridge endpoint instead of public directory authority!
                            var targetHost = "128.31.0.39"
                            var targetPort = 9101
                            if let torSpec = MultiEngineEnvelopeParser.decodeTor(from: item.jsonText),
                               let firstBridge = torSpec.customBridges.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                                let tokens = firstBridge.split(whereSeparator: \.isWhitespace).map(String.init)
                                for tok in tokens where tok.contains(":") && !tok.hasPrefix("cert=") {
                                    if let colon = tok.lastIndex(of: ":"),
                                       let bp = Int(tok[tok.index(after: colon)...]), bp > 0 {
                                        let bh = String(tok[..<colon]).trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                                        if !bh.isEmpty {
                                            targetHost = bh
                                            targetPort = bp
                                            break
                                        }
                                    }
                                }
                            }
                            let dirRes = await LatencyProbeService.measureTCPOrDirectPing(
                                host: targetHost,
                                port: targetPort,
                                timeoutSeconds: min(4, timeout)
                            )
                            self.applyNodePingOutcome(nodeID: item.id, delayMs: dirRes.delayMs, error: dirRes.error)
                            self.pingingNodeIDs.remove(item.id)
                            if let ms = dirRes.delayMs {
                                okCount += 1
                                singleDelayValue = ms
                            }
                        }

                    case .xray:
                        if let officialJSON = LibXrayBridge.makeOfficialPingConfigJSON(
                            from: item.jsonText,
                            isFullConfig: item.kind == .rawFullConfig,
                            supplementalOutbounds: self.resolveChainHelperOutbounds(
                                for: item.jsonText,
                                ephemeralSidecarsOut: &ephemeralPingSidecars
                            )
                        ) {
                            officialBatchNodes.append((node: item, configJSON: officialJSON))
                        } else {
                            self.applyNodePingOutcome(nodeID: item.id, delayMs: nil, error: tr("节点配置无效"))
                            self.pingingNodeIDs.remove(item.id)
                        }
                    }
                }

                // A. ExtraCore Real-Delay 204 Probes (`TUIC v5`, `AnyTLS`, `SSH`, `ShadowTLS v3`)
                if !extraCoreNodes.isEmpty && !Task.isCancelled {
                    let extraOutcomes = await withTaskGroup(of: (UUID, Int?, String?).self) { group in
                        for entry in extraCoreNodes {
                            group.addTask {
                                let res = await SuperExtraCoreBridge.pingSpec(
                                    entry.spec,
                                    testURL: url,
                                    timeoutSeconds: timeout
                                )
                                return (entry.node.id, res.delayMs, res.error)
                            }
                        }
                        var list: [(UUID, Int?, String?)] = []
                        for await item in group { list.append(item) }
                        return list
                    }
                    for (nid, ms, err) in extraOutcomes {
                        self.applyNodePingOutcome(nodeID: nid, delayMs: ms, error: err)
                        self.pingingNodeIDs.remove(nid)
                        if let ms {
                            okCount += 1
                            singleDelayValue = ms
                        }
                    }
                }

                // B. Enterprise VPN / OpenVPN Protocol-Aware UDP & TCP Reachability Probes
                if !tcpFallbackNodes.isEmpty && !Task.isCancelled {
                    let tcpOutcomes = await withTaskGroup(of: (UUID, SingleProbeOutcome).self) { group in
                        for entry in tcpFallbackNodes {
                            group.addTask {
                                let res = await LatencyProbeService.measureEnterpriseOrUDPProbe(
                                    host: entry.host,
                                    port: entry.port,
                                    engineKind: entry.node.engineKind,
                                    transportProtocol: entry.node.transport,
                                    timeoutSeconds: min(4, timeout)
                                )
                                return (entry.node.id, res)
                            }
                        }
                        var list: [(UUID, SingleProbeOutcome)] = []
                        for await item in group { list.append(item) }
                        return list
                    }
                    for (nid, res) in tcpOutcomes {
                        self.applyNodePingOutcome(nodeID: nid, delayMs: res.delayMs, error: res.error)
                        self.pingingNodeIDs.remove(nid)
                        if let ms = res.delayMs {
                            okCount += 1
                            singleDelayValue = ms
                        }
                    }
                }

                // Process in official 5-node batches so UI latency badges update progressively as each chunk finishes!
                let chunkSize = 5
                var start = 0
                while start < officialBatchNodes.count && !Task.isCancelled {
                    let end = min(start + chunkSize, officialBatchNodes.count)
                    let slice = Array(officialBatchNodes[start..<end])
                    let sliceConfigs = slice.map(\.configJSON)

                    do {
                        let outcomes = try await LibXrayBridge.pingOutbounds(
                            sliceConfigs,
                            url: url,
                            timeoutSeconds: timeout
                        )
                        for (offset, entry) in slice.enumerated() {
                            let outcome = offset < outcomes.count
                                ? outcomes[offset]
                                : LibXrayPingOutcome(success: false, delayMs: nil, error: tr("测速超时"))
                            self.applyNodePingOutcome(
                                nodeID: entry.node.id,
                                delayMs: outcome.delayMs,
                                error: outcome.error
                            )
                            self.pingingNodeIDs.remove(entry.node.id)
                            if let ms = outcome.delayMs {
                                okCount += 1
                                singleDelayValue = ms
                            }
                        }
                    } catch {
                        for entry in slice {
                            self.applyNodePingOutcome(
                                nodeID: entry.node.id,
                                delayMs: nil,
                                error: error.localizedDescription
                            )
                            self.pingingNodeIDs.remove(entry.node.id)
                        }
                    }
                    start = end
                }
            }

            if Task.isCancelled {
                self.showBanner(tr("已取消测速任务"), tone: .info)
                return
            }

            // 2.5 Diagnose exact root cause for any failed nodes (DNS / Port Refused / Unreachable / Wrong UUID or Password)
            let failedTestableNodes = testable.filter { item in
                self.nodes.first(where: { $0.id == item.id })?.latencyMs == nil
            }
            var singleFailureReport: ConnectionFaultReport?
            if !failedTestableNodes.isEmpty && !Task.isCancelled {
                let offlineNow = self.currentPhysicalNetwork.interfaceKind == .offline
                let snapshotNodes = self.nodes
                let diagSlice = Array(failedTestableNodes.prefix(12))
                let reports = await withTaskGroup(of: (UUID, ConnectionFaultReport).self) { group in
                    for failedNode in diagSlice {
                        let rawErr = snapshotNodes.first(where: { $0.id == failedNode.id })?.lastTestError
                        group.addTask {
                            let rep = await ConnectionFaultDiagnoserService.diagnoseNodeFailure(
                                node: failedNode,
                                allNodes: snapshotNodes,
                                isLocalNetworkOffline: offlineNow,
                                rawErrorText: rawErr
                            )
                            return (failedNode.id, rep)
                        }
                    }
                    var list: [(UUID, ConnectionFaultReport)] = []
                    for await pair in group { list.append(pair) }
                    return list
                }
                for (nid, rep) in reports {
                    self.applyNodePingOutcome(nodeID: nid, delayMs: nil, error: rep.shortBadge)
                    if targetNodes.count == 1 {
                        singleFailureReport = rep
                    }
                }
            }

            // 3. Roll up member latencies onto Load Balancer nodes
            for idx in self.nodes.indices where self.nodes[idx].kind == .loadBalancer {
                guard let lb = self.nodes[idx].balancerConfig else { continue }
                let members = self.nodes.filter { lb.memberNodeIDs.contains($0.id) && $0.canJoinLoadBalancer }
                let memberDelays = members.compactMap(\.latencyMs)
                if !memberDelays.isEmpty {
                    let rolled = lb.strategy == .roundRobin
                        ? (memberDelays.reduce(0, +) / memberDelays.count)
                        : (memberDelays.min() ?? memberDelays[0])
                    self.nodes[idx].latencyMs = rolled
                    self.nodes[idx].lastTestError = nil
                    self.nodes[idx].lastTestedAt = Date()
                    if targetNodes.count == 1 && targetNodes.first?.id == self.nodes[idx].id {
                        singleDelayValue = rolled
                    }
                } else if let firstMemberBadge = members.compactMap(\.lastTestError).first {
                    self.nodes[idx].latencyMs = nil
                    self.nodes[idx].lastTestError = firstMemberBadge
                    self.nodes[idx].lastTestedAt = Date()
                }
            }

            self.savePersistedState()

            if announceSingleResult && targetNodes.count == 1 {
                if let ms = singleDelayValue {
                    HapticsManager.playLightTap()
                    self.showBanner(trFormat("测速完毕 %d ms", ms), tone: .success)
                } else {
                    HapticsManager.playConnectFailure()
                    if singleFailureReport == nil, let onlyTarget = targetNodes.first {
                        singleFailureReport = await ConnectionFaultDiagnoserService.diagnoseNodeFailure(
                            node: onlyTarget,
                            allNodes: self.nodes,
                            isLocalNetworkOffline: self.currentPhysicalNetwork.interfaceKind == .offline
                        )
                    }
                    if let rep = singleFailureReport {
                        self.showBanner(rep.title, tone: .error)
                        self.activeConnectionDiagnosis = rep
                    } else {
                        self.showBanner(tr("节点测速超时或不可达"), tone: .error)
                    }
                }
            } else {
                self.showBanner(trFormat("测速完成：%d/%d 节点可达", okCount, testable.count), tone: .success)
            }
        }
    }

    private func applyNodePingOutcome(nodeID: UUID, delayMs: Int?, error: String?) {
        guard let storeIdx = nodes.firstIndex(where: { $0.id == nodeID }) else { return }
        nodes[storeIdx].latencyMs = delayMs
        nodes[storeIdx].lastTestError = error
        nodes[storeIdx].lastTestedAt = Date()
    }

    public func cancelPing() {
        pingTask?.cancel()
        isPinging = false
        pingingNodeIDs.removeAll()
    }

    // MARK: - Subscriptions (Background Auto-Sync + Lossless UUID Preservation)

    private func startSubscriptionAutoRefreshLoop() {
        subscriptionAutoTimerTask?.cancel()
        subscriptionAutoTimerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15 * 60 * 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                await self.refreshDueSubscriptionsIfNeeded()
            }
        }
    }

    public func refreshDueSubscriptionsIfNeeded() async {
        let now = Date()
        let dueIDs: [UUID] = subscriptions.compactMap { sub in
            guard sub.autoUpdateEnabled, !refreshingSubscriptionIDs.contains(sub.id) else {
                return nil
            }
            let intervalSec = TimeInterval(max(1, sub.updateIntervalHours) * 3600)
            if let last = sub.lastUpdatedAt {
                return now.timeIntervalSince(last) >= intervalSec ? sub.id : nil
            }
            return sub.id
        }
        for id in dueIDs {
            await refreshSubscription(id, silentOnSuccess: true)
        }
    }

    public func refreshAllSubscriptions() async {
        let ids = subscriptions.map(\.id)
        guard !ids.isEmpty else { return }
        for id in ids {
            await refreshSubscription(id, silentOnSuccess: ids.count > 1)
        }
        if ids.count > 1 {
            showBanner(trFormat("已完成全部 %d 个订阅源同步", ids.count), tone: .success)
        }
    }

    public func addOrUpdateSubscription(_ source: SubscriptionSource, refreshNow: Bool = true) async {
        let normalizedURL = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetID: UUID
        if let idx = subscriptions.firstIndex(where: { $0.id == source.id }) {
            subscriptions[idx] = source
            targetID = source.id
        } else if let dupIdx = subscriptions.firstIndex(where: {
            $0.url.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(normalizedURL) == .orderedSame
        }) {
            var merged = source
            merged.id = subscriptions[dupIdx].id
            let defaultHost = URL(string: normalizedURL)?.host ?? ""
            if merged.name.isEmpty || merged.name == defaultHost || merged.name == tr("订阅源") {
                merged.name = subscriptions[dupIdx].name
            }
            subscriptions[dupIdx] = merged
            targetID = merged.id
        } else {
            subscriptions.append(source)
            targetID = source.id
        }
        savePersistedState()
        if refreshNow {
            await refreshSubscription(targetID)
        }
    }

    public func refreshSubscription(_ id: UUID, silentOnSuccess: Bool = false) async {
        guard let idx = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        let source = subscriptions[idx]
        guard !refreshingSubscriptionIDs.contains(id) else { return }
        refreshingSubscriptionIDs.insert(id)
        defer { refreshingSubscriptionIDs.remove(id) }

        do {
            let outcome = try await SubscriptionService.fetchSubscription(source)
            if let currentIdx = subscriptions.firstIndex(where: { $0.id == id }) {
                subscriptions[currentIdx] = outcome.updatedSource
            }

            // Lossless Node UUID & Metadata Preservation:
            // Keep existing UUIDs, favorites, and measured latencies for unchanged nodes
            // so `selectedNodeID` and `LoadBalancerConfig.memberNodeIDs` never break on refresh!
            var existingPool = nodes.filter { $0.subscriptionID == id }
            let firstExistingIndex = nodes.firstIndex(where: { $0.subscriptionID == id })

            var mergedFreshNodes: [ServerNode] = []
            for var fresh in outcome.nodes {
                let matchIndex = existingPool.firstIndex(where: {
                    $0.name == fresh.name
                        && $0.protocolName.caseInsensitiveCompare(fresh.protocolName) == .orderedSame
                        && $0.address.caseInsensitiveCompare(fresh.address) == .orderedSame
                        && $0.port == fresh.port
                }) ?? existingPool.firstIndex(where: {
                    !$0.address.isEmpty
                        && $0.protocolName.caseInsensitiveCompare(fresh.protocolName) == .orderedSame
                        && $0.address.caseInsensitiveCompare(fresh.address) == .orderedSame
                        && $0.port == fresh.port
                })

                if let mIdx = matchIndex {
                    let prev = existingPool.remove(at: mIdx)
                    fresh.id = prev.id
                    fresh.isFavorite = prev.isFavorite
                    fresh.latencyMs = prev.latencyMs
                    fresh.lastTestedAt = prev.lastTestedAt
                    fresh.lastTestError = prev.lastTestError
                    fresh.createdAt = prev.createdAt
                }
                mergedFreshNodes.append(fresh)
            }

            nodes.removeAll { $0.subscriptionID == id }
            if let insertAt = firstExistingIndex, insertAt <= nodes.count {
                nodes.insert(contentsOf: mergedFreshNodes, at: insertAt)
            } else {
                nodes.append(contentsOf: mergedFreshNodes)
            }
            reconcileLoadBalancersAndSelection()
            savePersistedState()
            if !silentOnSuccess {
                showBanner(trFormat("订阅「%@」已同步 %d 个节点", source.name, mergedFreshNodes.count), tone: .success)
            }
            publishWidgetState()
        } catch {
            if let currentIdx = subscriptions.firstIndex(where: { $0.id == id }) {
                subscriptions[currentIdx].lastError = error.localizedDescription
            }
            savePersistedState()
            if !silentOnSuccess {
                showBanner("\(tr("订阅更新失败"))：\(error.localizedDescription)", tone: .error)
            }
        }
    }

    public func deleteSubscription(_ id: UUID, removeNodes: Bool = true) {
        let now = Date()
        deletedSyncTombstones[id.uuidString] = now
        subscriptions.removeAll { $0.id == id }
        if removeNodes {
            for item in nodes where item.subscriptionID == id {
                deletedSyncTombstones[item.id.uuidString] = now
            }
            nodes.removeAll { $0.subscriptionID == id }
            if let selectedNodeID, !nodes.contains(where: { $0.id == selectedNodeID }) {
                self.selectedNodeID = nodes.first?.id
            }
        }
        savePersistedState()
        publishWidgetState()
    }

    // MARK: - App Icons, Backup, Logs & Maintenance

    public func applyAppIcon(_ option: SuperRayGlassIconOption, isDarkAppearance: Bool? = nil) async {
        #if os(iOS)
        guard UIApplication.shared.supportsAlternateIcons else {
            showBanner(tr("当前运行环境不支持动态切换图标"), tone: .info)
            return
        }
        do {
            try await UIApplication.shared.setAlternateIconName(option.alternateIconName)
            preferences.selectedIcon = option
            savePersistedState()
            showBanner(trFormat("已切换至「%@」液态玻璃图标", option.displayName), tone: .success)
        } catch {
            showBanner("\(tr("图标切换失败"))：\(error.localizedDescription)", tone: .error)
        }
        #elseif os(macOS)
        preferences.selectedIcon = option
        savePersistedState()
        syncMacDockIcon(isDarkAppearance: isDarkAppearance)
        showBanner(trFormat("已切换至「%@」液态玻璃图标", option.displayName), tone: .success)
        #else
        preferences.selectedIcon = option
        savePersistedState()
        #endif
    }

    #if os(macOS)
    public func syncMacDockIcon(isDarkAppearance: Bool? = nil) {
        let selected = preferences.selectedIcon
        if selected == .autoSystem {
            // Keep `applicationIconImage == nil` so macOS 27 natively renders `AppIcon.icon`
            // (vector Liquid Glass stack with automatic Light / Dark / Clear / Tinted Dock appearances)
            // from millisecond 0 with zero Dock re-compositing flash on launch or quit!
            if appliedMacDockOverrideOption != nil {
                NSApplication.shared.applicationIconImage = nil
                appliedMacDockOverrideOption = nil
            }
            return
        }

        guard appliedMacDockOverrideOption != selected else { return }

        let assetName: String
        switch selected {
        case .autoSystem:
            return
        case .lightFixed:
            assetName = "MacDockIconLight"
        case .darkFixed:
            assetName = "MacDockIconDark"
        case .officialBlue:
            assetName = "MacDockIconBlue"
        }

        if let img = NSImage(named: NSImage.Name(assetName)) {
            NSApplication.shared.applicationIconImage = img
            appliedMacDockOverrideOption = selected
        }
    }
    #endif

    public func makeBackupDocument() throws -> SuperRayBackupFileDocument {
        let archive = SuperRayBackupArchive(
            exportedAt: Date(),
            selectedNodeID: selectedNodeID,
            nodes: nodes,
            subscriptions: subscriptions,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            trafficMetering: trafficMetering
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(archive)
        return SuperRayBackupFileDocument(data: data)
    }

    public func restoreBackup(from data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(SuperRayBackupArchive.self, from: data)
        nodes = archive.nodes
        subscriptions = archive.subscriptions
        selectedNodeID = archive.selectedNodeID ?? archive.nodes.first?.id
        routing = archive.routing
        tunnel = archive.tunnel
        preferences = archive.preferences
        if let restoredTraffic = archive.trafficMetering {
            trafficMetering = restoredTraffic
        }
        AppLanguageCenter.shared.setLanguage(preferences.language)
        savePersistedState()
        publishWidgetState()
        showBanner(trFormat("成功恢复备份（共 %d 个节点，%d 个订阅）", nodes.count, subscriptions.count), tone: .success)
    }

    public func readRuntimeLog(errorLog: Bool) -> String {
        let file = SuperRayConstants.runtimeDirectoryURL()
            .appendingPathComponent(errorLog ? "error.log" : "access.log")
        guard let data = try? Data(contentsOf: file), !data.isEmpty else {
            return tr("暂无运行日志记录。")
        }
        let slice = data.count > 128_000 ? data.suffix(128_000) : data
        return String(decoding: slice, as: UTF8.self)
    }

    public func clearLogs() {
        clearSuperRayRuntimeLogs()
        showBanner(tr("已清空运行日志文件"), tone: .success)
    }

    public func resetSystemVPNProfile() async {
        do {
            try await vpnController.removeSystemVPNProfile()
            showBanner(tr("已移除系统 VPN 描述文件，下次连接将重新授权"), tone: .success)
        } catch {
            showBanner("\(tr("移除系统 VPN 配置失败"))：\(error.localizedDescription)", tone: .error)
        }
    }

    public func clearAllData() async {
        if connectionStatus == .connected || connectionStatus == .connecting {
            await disconnect()
        }
        nodes.removeAll()
        subscriptions.removeAll()
        selectedNodeID = nil
        routing = RoutingSettings()
        tunnel = SuperRayTunnelOptions()
        preferences = AppPreferences()
        trafficMetering = TrafficMeteringConfiguration()
        AppLanguageCenter.shared.setLanguage(preferences.language)
        activeRuntimeJSON = ""
        clearSuperRayRuntimeLogs()
        savePersistedState()
        publishWidgetState()
        showBanner(tr("已重置全部本地节点与配置数据"), tone: .success)
    }

    public func handleIncomingURL(_ url: URL) async {
        guard hasAcceptedFirstLaunchDisclaimer else {
            pendingDeferredIncomingURL = url
            return
        }
        // Support AirDropped / Finder / Files / IM opened `.superray` exclusive packages and config files!
        if url.isFileURL {
            await importFromLocalFileURL(url)
            return
        }

        guard url.scheme?.lowercased() == SuperRayConstants.urlScheme else { return }
        let host = url.host?.lowercased() ?? ""
        switch host {
        case "toggle":
            await toggleConnection()
        case "connect":
            if connectionStatus == .disconnected || connectionStatus == .failed {
                await connect()
            }
        case "disconnect":
            await disconnect()
        case "ping", "ping-all":
            pingNodes(nodes, announceSingleResult: false)
        case "shortcut-issue":
            consumePendingShortcutIssueIfNeeded()
        case "traffic-plans":
            #if os(macOS)
            triggerMacManageTrafficPlans()
            #else
            pendingIOSModalAction = .manageTrafficPlans
            #endif
        case "create-node":
            #if os(macOS)
            triggerMacCreateManualNode()
            #else
            pendingIOSModalAction = .createManualNode
            #endif
        case "tab":
            let targetTab = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
            if !targetTab.isEmpty {
                #if os(macOS)
                if let req = MacRequestedTab(rawValue: targetTab) {
                    pendingMacTabRequest = req
                }
                #else
                pendingIOSTabName = targetTab
                #endif
            }
        case "icloud-key":
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let secret = components.queryItems?.first(where: { $0.name == "k" })?.value?
                   .trimmingCharacters(in: .whitespacesAndNewlines),
               secret.count >= 8 {
                EncryptedICloudSyncService.saveSyncPassphraseToKeychain(secret)
                let fp = EncryptedICloudSyncService.keyFingerprint(for: secret)
                icloudSync.isEnabled = true
                savePersistedState()
                showBanner(trFormat("已配对同步密钥（指纹 %@）", fp), tone: .success)
                await syncWithICloudNow(announceResult: true)
            }
        case "import", "install-config", "add-subscription":
            _ = await importSuperRayShareURL(url, silentBanner: false)
        case "routing", "import-routing":
            _ = await importThirdPartyRoutingInput(url.absoluteString)
        default:
            break
        }
    }

    @discardableResult
    private func importSuperRayShareURL(_ url: URL, silentBanner: Bool) async -> Bool {
        guard let decoded = SuperRayShareCodec.decodeIncomingURL(url) else {
            if !silentBanner {
                showBanner(tr("无法解析该 SuperRay 分享参数"), tone: .error)
            }
            return false
        }

        switch decoded {
        case let .compactShareLink(link, explicitName, explicitGroup):
            do {
                var imported = try await SubscriptionService.parseImportContent(
                    link,
                    groupName: explicitGroup ?? "默认分组"
                )
                if let explicitName, !explicitName.isEmpty, !imported.isEmpty {
                    imported[0].name = explicitName
                }
                nodes.insert(contentsOf: imported, at: 0)
                if selectedNodeID == nil {
                    selectedNodeID = nodes.first?.id
                }
                savePersistedState()
                publishWidgetState()
                if !silentBanner {
                    let displayTitle = imported.first?.name ?? SuperRayConstants.appName
                    showBanner(trFormat("已通过 SuperRay 专属分享导入：%@", displayTitle), tone: .success)
                }
                return true
            } catch {
                if !silentBanner {
                    showBanner(error.localizedDescription, tone: .error)
                }
                return false
            }

        case let .package(pkg):
            await applyImportedSharePackage(pkg, silentBanner: silentBanner)
            return true

        case let .subscription(name, subURL):
            await addOrUpdateSubscription(SubscriptionSource(name: name, url: subURL), refreshNow: true)
            return true
        }
    }

    private func applyImportedSharePackage(_ pkg: SuperRaySharePackage, silentBanner: Bool = false) async {
        let instantiated = SuperRayShareCodec.instantiateImportedNodes(from: pkg.nodes)
        if !instantiated.isEmpty {
            nodes.insert(contentsOf: instantiated, at: 0)
            if selectedNodeID == nil {
                selectedNodeID = instantiated.first?.id
            }
        }
        for sub in pkg.subscriptions {
            var newSub = sub
            newSub.id = UUID()
            await addOrUpdateSubscription(newSub, refreshNow: true)
        }
        reconcileLoadBalancersAndSelection()
        savePersistedState()
        publishWidgetState()
        if !silentBanner {
            if instantiated.count > 1 {
                showBanner(trFormat("已通过 SuperRay 专属包导入 %d 个节点", instantiated.count), tone: .success)
            } else {
                showBanner(trFormat("已通过 SuperRay 专属分享导入：%@", pkg.primaryTitle), tone: .success)
            }
        }
    }

    // MARK: - End-to-End Encrypted Multi-Device iCloud Sync

    public func syncWithICloudNow(announceResult: Bool = true) async {
        guard !isSyncingICloud else { return }
        guard let passphrase = EncryptedICloudSyncService.loadSyncPassphraseFromKeychain(),
              passphrase.trimmingCharacters(in: .whitespacesAndNewlines).count >= 8 else {
            if announceResult {
                showBanner(tr("请先设置或生成端到端加密同步密钥。"), tone: .error)
            }
            return
        }

        isSyncingICloud = true
        defer { isSyncingICloud = false }

        let localNodesSnapshot = nodes
        let localSubsSnapshot = subscriptions
        let localRoutingSnapshot = routing
        let localTunnelSnapshot = tunnel
        let localTombstonesSnapshot = deletedSyncTombstones
        let localSelectedID = selectedNodeID
        let shouldSyncRouting = icloudSync.syncRoutingRules
        let deviceName = EncryptedICloudSyncService.currentDeviceDisplayName()

        do {
            let outcome = try await Task.detached(priority: .userInitiated) { () throws -> (SyncMergeSummary?, Date) in
                var summary: SyncMergeSummary?
                if let remoteEnvelope = try EncryptedICloudSyncService.pullEncryptedVault() {
                    let remoteCleartext = try EncryptedICloudSyncService.decryptEnvelope(
                        remoteEnvelope,
                        passphrase: passphrase
                    )
                    summary = EncryptedICloudSyncService.mergeRemotePayload(
                        remoteCleartext,
                        localNodes: localNodesSnapshot,
                        localSubscriptions: localSubsSnapshot,
                        localTombstones: localTombstonesSnapshot,
                        syncRoutingRules: shouldSyncRouting
                    )
                }

                let finalNodes = summary?.mergedNodes ?? localNodesSnapshot
                let finalSubs = summary?.mergedSubscriptions ?? localSubsSnapshot
                let finalRouting = summary?.mergedRouting ?? localRoutingSnapshot
                let finalTunnel = summary?.mergedTunnel ?? localTunnelSnapshot
                let finalTombstones = summary?.mergedTombstones ?? localTombstonesSnapshot
                let now = Date()

                let outgoingPayload = SyncedCleartextPayload(
                    originDeviceName: deviceName,
                    exportedAt: now,
                    selectedNodeID: localSelectedID,
                    nodes: finalNodes,
                    subscriptions: finalSubs,
                    routing: finalRouting,
                    tunnel: finalTunnel,
                    deletedItemTimestamps: finalTombstones
                )
                let encryptedEnvelope = try EncryptedICloudSyncService.encryptPayload(
                    outgoingPayload,
                    passphrase: passphrase
                )
                try EncryptedICloudSyncService.pushEncryptedVault(encryptedEnvelope)
                return (summary, now)
            }.value

            suppressICloudAutoPush = true
            defer { suppressICloudAutoPush = false }

            if let merged = outcome.0 {
                nodes = merged.mergedNodes
                subscriptions = merged.mergedSubscriptions
                deletedSyncTombstones = merged.mergedTombstones
                if let r = merged.mergedRouting, merged.remoteExportedAt > (icloudSync.lastSyncedAt ?? .distantPast) {
                    routing = r
                }
                if let t = merged.mergedTunnel, merged.remoteExportedAt > (icloudSync.lastSyncedAt ?? .distantPast) {
                    tunnel = t
                }
                reconcileLoadBalancersAndSelection()
                icloudSync.lastSyncedDeviceName = merged.remoteDeviceName
            } else {
                icloudSync.lastSyncedDeviceName = deviceName
            }

            icloudSync.lastSyncedAt = outcome.1
            icloudSync.lastSyncStatusMessage = tr("AES-256-GCM 双向加密同步成功")
            savePersistedState()
            publishWidgetState()

            if announceResult {
                if let merged = outcome.0, (merged.addedNodeCount > 0 || merged.addedSubscriptionCount > 0) {
                    showBanner(
                        trFormat("iCloud 加密合并完成（新增 %d 个节点，%d 个订阅）", merged.addedNodeCount, merged.addedSubscriptionCount),
                        tone: .success
                    )
                } else {
                    showBanner(tr("iCloud 端到端加密同步已完成"), tone: .success)
                }
            }
        } catch {
            icloudSync.lastSyncStatusMessage = error.localizedDescription
            suppressICloudAutoPush = true
            savePersistedState()
            suppressICloudAutoPush = false
            if announceResult {
                showBanner(error.localizedDescription, tone: .error)
            }
        }
    }

    public func pushLocalToICloudOnly() async {
        guard !isSyncingICloud else { return }
        guard let passphrase = EncryptedICloudSyncService.loadSyncPassphraseFromKeychain(),
              passphrase.trimmingCharacters(in: .whitespacesAndNewlines).count >= 8 else {
            showBanner(tr("请先设置或生成端到端加密同步密钥。"), tone: .error)
            return
        }

        isSyncingICloud = true
        defer { isSyncingICloud = false }

        let now = Date()
        let deviceName = EncryptedICloudSyncService.currentDeviceDisplayName()
        let payload = SyncedCleartextPayload(
            originDeviceName: deviceName,
            exportedAt: now,
            selectedNodeID: selectedNodeID,
            nodes: nodes,
            subscriptions: subscriptions,
            routing: routing,
            tunnel: tunnel,
            deletedItemTimestamps: deletedSyncTombstones
        )

        do {
            try await Task.detached(priority: .userInitiated) {
                let envelope = try EncryptedICloudSyncService.encryptPayload(payload, passphrase: passphrase)
                try EncryptedICloudSyncService.pushEncryptedVault(envelope)
            }.value

            suppressICloudAutoPush = true
            icloudSync.lastSyncedAt = now
            icloudSync.lastSyncedDeviceName = deviceName
            icloudSync.lastSyncStatusMessage = tr("已加密推送至 iCloud")
            savePersistedState()
            suppressICloudAutoPush = false
            showBanner(tr("已将本机配置端到端加密上传至 iCloud"), tone: .success)
        } catch {
            showBanner(error.localizedDescription, tone: .error)
        }
    }

    private func scheduleDebouncedICloudPushIfNeeded() {
        guard icloudSync.isEnabled, icloudSync.autoSyncOnChanges, !suppressICloudAutoPush else {
            return
        }
        icloudDebouncePushTask?.cancel()
        icloudDebouncePushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard let self, !Task.isCancelled, self.icloudSync.isEnabled else { return }
            await self.syncWithICloudNow(announceResult: false)
        }
    }

    // MARK: - Persistence & Notifications

    public func savePersistedState() {
        let payload = PersistedPayload(
            nodes: nodes,
            subscriptions: subscriptions,
            selectedNodeID: selectedNodeID,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            sortOrder: sortOrder,
            icloudSync: icloudSync,
            trafficMetering: trafficMetering,
            deletedSyncTombstones: deletedSyncTombstones
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload) else { return }
        let url = Self.persistenceFileURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
        scheduleDebouncedICloudPushIfNeeded()
    }

    private func loadPersistedState() {
        let url = Self.persistenceFileURL
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode(PersistedPayload.self, from: data) else { return }
        nodes = decoded.nodes
        subscriptions = decoded.subscriptions
        selectedNodeID = decoded.selectedNodeID
        routing = decoded.routing
        tunnel = decoded.tunnel
        preferences = decoded.preferences
        AppLanguageCenter.shared.setLanguage(preferences.language)
        sortOrder = decoded.sortOrder
        icloudSync = decoded.icloudSync ?? ICloudSyncConfiguration()
        trafficMetering = decoded.trafficMetering ?? TrafficMeteringConfiguration()
        deletedSyncTombstones = decoded.deletedSyncTombstones ?? [:]
        rollOverTrafficBillingCyclesIfNeeded()
    }

    private static var persistenceFileURL: URL {
        SuperRayConstants.sharedContainerURL()
            .appendingPathComponent("store/superray-state.json")
    }

    private struct PersistedPayload: Codable {
        var nodes: [ServerNode]
        var subscriptions: [SubscriptionSource]
        var selectedNodeID: UUID?
        var routing: RoutingSettings
        var tunnel: SuperRayTunnelOptions
        var preferences: AppPreferences
        var sortOrder: NodeSortOrder
        var icloudSync: ICloudSyncConfiguration?
        var trafficMetering: TrafficMeteringConfiguration?
        var deletedSyncTombstones: [String: Date]?
    }

    public func showBanner(_ title: String, tone: BannerNotice.Tone = .info) {
        let notice = BannerNotice(title: title, tone: tone)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            bannerMessage = notice
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            if self.bannerMessage?.id == notice.id {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.bannerMessage = nil
                }
            }
        }
    }

    private func publishWidgetState(reloadWidgets: Bool = true, forceLiveActivity: Bool = true) {
        let node = selectedNode
        let quota = activeTrafficSnapshotForCurrentSelection()
        let resetText: String = {
            if let days = quota.daysUntilReset {
                return "\(quota.cycleDescription) · \(trFormat("剩 %d 天", days))"
            }
            return quota.cycleDescription
        }()
        let resolvedStatusTitle: String = {
            if isConnectionPaused && connectionStatus == .disconnected {
                return tr("已暂停")
            }
            if isInDirectStandbyMode && connectionStatus == .connected {
                return tr("常驻直连待命")
            }
            return connectionStatus.localizedTitle
        }()

        let snap = SuperRayWidgetSnapshot(
            status: connectionStatus,
            statusTitle: resolvedStatusTitle,
            isPaused: isConnectionPaused,
            isDirectStandby: isInDirectStandbyMode,
            activeSceneLabel: activeSceneRuleSummary,
            serverName: activeServerSnapshotName ?? node?.name ?? tr("未选择节点"),
            serverProtocol: isInDirectStandbyMode ? "DIRECT" : (node?.protocolName ?? "Xray"),
            routingModeTitle: isInDirectStandbyMode ? tr("纯直连待命") : routing.mode.title,
            connectedAt: connectedAt,
            uplinkBytes: telemetry.uplinkBytes,
            downlinkBytes: telemetry.downlinkBytes,
            downlinkSpeedText: TrafficFormatter.formatSpeed(connectionStatus == .connected ? telemetry.downlinkRateBytesPerSec : 0),
            uplinkSpeedText: TrafficFormatter.formatSpeed(connectionStatus == .connected ? telemetry.uplinkRateBytesPerSec : 0),
            cyclePlanTitle: quota.title,
            cycleIsUnlimited: quota.isUnlimited,
            cycleUsedBytes: quota.usedBytes,
            cycleLimitBytes: quota.limitBytes,
            cycleUsedText: TrafficFormatter.formatBytes(quota.usedBytes),
            cycleLimitText: quota.isUnlimited ? "∞" : TrafficFormatter.formatBytes(quota.limitBytes),
            cycleResetSummary: resetText,
            updatedAt: Date()
        )
        SuperRayWidgetBridge.publish(snap, reloadWidgets: reloadWidgets)

        #if os(iOS)
        SuperRayLiveActivityController.shared.sync(
            snapshot: snap,
            sessionTotalText: TrafficFormatter.formatBytes(telemetry.downlinkBytes + telemetry.uplinkBytes),
            forceImmediate: forceLiveActivity
        )
        if forceLiveActivity || reloadWidgets {
            SuperRayQuickActionCenter.shared.refreshDynamicShortcutItems(
                status: connectionStatus,
                isPaused: isConnectionPaused,
                selectedServerName: activeServerSnapshotName ?? node?.name
            )
        }
        #endif
    }

    // MARK: - Traffic Metering, Multi-Node Quota Pools & Custom Billing Cycles Engine

    private func beginSessionTrafficAccounting(for node: ServerNode) {
        rollOverTrafficBillingCyclesIfNeeded()
        activeAccountingNodeID = node.id
        if node.kind == .loadBalancer, let cfg = node.balancerConfig {
            activeAccountingBalancerMemberIDs = cfg.memberNodeIDs.compactMap { mid in
                nodes.first(where: { $0.id == mid && $0.canJoinLoadBalancer })?.id
            }
        } else {
            activeAccountingBalancerMemberIDs = []
        }
        prevAccountedSessionUplink = 0
        prevAccountedSessionDownlink = 0
        prevAccountedBalancerMemberBytes = [:]
        trafficPersistTickCounter = 0
    }

    private func flushActiveSessionTrafficAccounting() {
        if prevAccountedSessionUplink > 0 || prevAccountedSessionDownlink > 0 {
            savePersistedState()
        }
        activeAccountingNodeID = nil
        activeAccountingBalancerMemberIDs = []
        prevAccountedSessionUplink = 0
        prevAccountedSessionDownlink = 0
        prevAccountedBalancerMemberBytes = [:]
        trafficPersistTickCounter = 0
    }

    @discardableResult
    public func rollOverTrafficBillingCyclesIfNeeded(now: Date = Date()) -> Bool {
        var changed = false
        if trafficMetering.globalPlan.rollOverIfNeeded(now: now) {
            trafficMetering.perNodeCycleUsage.removeAll()
            changed = true
        }
        for idx in trafficMetering.customPlans.indices {
            if trafficMetering.customPlans[idx].rollOverIfNeeded(now: now) {
                changed = true
            }
        }
        return changed
    }

    private func recordIncrementalTrafficUsage(from metrics: TrafficTelemetry) {
        guard connectionStatus == .connected, let activeNodeID = activeAccountingNodeID else { return }
        let now = Date()
        let rolledOver = rollOverTrafficBillingCyclesIfNeeded(now: now)

        let rawUp: Int64
        let rawDown: Int64
        if trafficMetering.countProxyTrafficOnly && (metrics.proxyUplinkBytes + metrics.proxyDownlinkBytes) > 0 {
            rawUp = metrics.proxyUplinkBytes
            rawDown = metrics.proxyDownlinkBytes
        } else if !trafficMetering.countProxyTrafficOnly {
            rawUp = metrics.uplinkBytes
            rawDown = metrics.downlinkBytes
        } else {
            // If Xray stats only saw direct traffic while countProxyTrafficOnly is true, 0 proxy bytes were consumed
            let totalDirect = metrics.directUplinkBytes + metrics.directDownlinkBytes
            if totalDirect > 0 && (metrics.proxyUplinkBytes + metrics.proxyDownlinkBytes) == 0 {
                rawUp = 0
                rawDown = 0
            } else {
                rawUp = metrics.uplinkBytes
                rawDown = metrics.downlinkBytes
            }
        }

        // Guard against counter resets
        if rawUp < prevAccountedSessionUplink { prevAccountedSessionUplink = 0 }
        if rawDown < prevAccountedSessionDownlink { prevAccountedSessionDownlink = 0 }

        let deltaUp = max(0, rawUp - prevAccountedSessionUplink)
        let deltaDown = max(0, rawDown - prevAccountedSessionDownlink)
        prevAccountedSessionUplink = rawUp
        prevAccountedSessionDownlink = rawDown

        guard deltaUp > 0 || deltaDown > 0 || rolledOver else { return }

        // 1. Global Plan Accumulation
        trafficMetering.globalPlan.recordedUplinkBytes += deltaUp
        trafficMetering.globalPlan.recordedDownlinkBytes += deltaDown

        // 2. Per-Node & Load-Balancer Member Attribution
        var nodeDeltas: [(UUID, Int64, Int64)] = []
        if !activeAccountingBalancerMemberIDs.isEmpty && !metrics.balancerMemberBytes.isEmpty {
            // Record on the Load Balancer node itself for display, and split across underlying physical member nodes for pool accounting
            var lbEntry = trafficMetering.perNodeCycleUsage[activeNodeID.uuidString] ?? NodeTrafficUsageEntry()
            lbEntry.uplinkBytes += deltaUp
            lbEntry.downlinkBytes += deltaDown
            lbEntry.lastActiveAt = now
            trafficMetering.perNodeCycleUsage[activeNodeID.uuidString] = lbEntry

            let totalDelta = max(1, deltaUp + deltaDown)
            let upShareRatio = Double(deltaUp) / Double(totalDelta)

            for (idx, memberID) in activeAccountingBalancerMemberIDs.enumerated() {
                let tagA = "lb-member-\(idx)"
                let tagB = "lb-node-\(idx)"
                let curMemberTotal = metrics.balancerMemberBytes[tagA] ?? metrics.balancerMemberBytes[tagB] ?? 0
                let prevMemberTotal = prevAccountedBalancerMemberBytes[memberID.uuidString] ?? 0
                let cleanPrev = curMemberTotal < prevMemberTotal ? 0 : prevMemberTotal
                let memberDelta = max(0, curMemberTotal - cleanPrev)
                prevAccountedBalancerMemberBytes[memberID.uuidString] = curMemberTotal
                if memberDelta > 0 {
                    let mUp = Int64((Double(memberDelta) * upShareRatio).rounded())
                    let mDown = max(0, memberDelta - mUp)
                    nodeDeltas.append((memberID, mUp, mDown))
                }
            }
            if nodeDeltas.isEmpty {
                nodeDeltas.append((activeNodeID, deltaUp, deltaDown))
            }
        } else {
            nodeDeltas.append((activeNodeID, deltaUp, deltaDown))
        }

        for (nid, dUp, dDown) in nodeDeltas {
            var entry = trafficMetering.perNodeCycleUsage[nid.uuidString] ?? NodeTrafficUsageEntry()
            entry.uplinkBytes += dUp
            entry.downlinkBytes += dDown
            entry.lastActiveAt = now
            trafficMetering.perNodeCycleUsage[nid.uuidString] = entry

            let nodeSubID = nodes.first(where: { $0.id == nid })?.subscriptionID

            for idx in trafficMetering.customPlans.indices {
                let plan = trafficMetering.customPlans[idx]
                let matches: Bool = {
                    switch plan.scopeKind {
                    case .allNodes:
                        return true
                    case .subscription:
                        return nodeSubID != nil && nodeSubID == plan.subscriptionID
                    case .customNodes:
                        return plan.memberNodeIDs.contains(nid) || plan.memberNodeIDs.contains(activeNodeID)
                    }
                }()
                if matches {
                    trafficMetering.customPlans[idx].recordedUplinkBytes += dUp
                    trafficMetering.customPlans[idx].recordedDownlinkBytes += dDown
                }
            }
        }

        // 3. Check Quota Auto-Pause Protection
        checkActiveQuotaExhaustionAndAutoPauseIfNeeded(activeNodeID: activeNodeID)

        // 4. Throttled Disk Persistence (every 10s during live streaming; flushed immediately on disconnect)
        trafficPersistTickCounter += 1
        if rolledOver || trafficPersistTickCounter >= 10 {
            trafficPersistTickCounter = 0
            savePersistedState()
        }
    }

    private func checkActiveQuotaExhaustionAndAutoPauseIfNeeded(activeNodeID: UUID) {
        // Check Global Plan
        let globalSnap = resolveTrafficPlanSnapshot(for: trafficMetering.globalPlan)
        if !trafficMetering.globalPlan.isUnlimited,
           trafficMetering.globalPlan.autoPauseOnExhaustion,
           globalSnap.limitBytes > 0,
           globalSnap.usedBytes >= globalSnap.limitBytes {
            let planTitle = globalSnap.title
            Task { @MainActor [weak self] in
                await self?.pauseConnection()
                self?.showBanner(trFormat("「%@」流量已达上限，已自动暂停连接", planTitle), tone: .error)
            }
            return
        }

        let activeSubID = nodes.first(where: { $0.id == activeNodeID })?.subscriptionID
        for plan in trafficMetering.customPlans where !plan.isUnlimited && plan.autoPauseOnExhaustion {
            let applies: Bool = {
                switch plan.scopeKind {
                case .allNodes: return true
                case .subscription: return activeSubID != nil && activeSubID == plan.subscriptionID
                case .customNodes:
                    return plan.memberNodeIDs.contains(activeNodeID)
                        || !Set(plan.memberNodeIDs).isDisjoint(with: activeAccountingBalancerMemberIDs)
                }
            }()
            guard applies else { continue }
            let snap = resolveTrafficPlanSnapshot(for: plan)
            if snap.limitBytes > 0 && snap.usedBytes >= snap.limitBytes {
                Task { @MainActor [weak self] in
                    await self?.pauseConnection()
                    self?.showBanner(trFormat("「%@」流量已达上限，已自动暂停连接", snap.title), tone: .error)
                }
                return
            }
        }
    }

    public func resolveTrafficPlanSnapshot(for plan: TrafficQuotaPlan, now: Date = Date()) -> ResolvedTrafficPlanSnapshot {
        let window = plan.currentWindow(now: now)
        let daysLeft: Int? = window.nextReset.map { reset in
            max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: reset).day ?? 0)
        }

        var usedBytes = plan.manualUsedOffsetBytes + plan.recordedUplinkBytes + plan.recordedDownlinkBytes
        var limitBytes = plan.quotaLimitBytes
        var coveredCount = nodes.count
        var scopeLabel = tr("全部节点")

        switch plan.scopeKind {
        case .allNodes:
            coveredCount = nodes.count
            scopeLabel = tr("全局汇总")
        case .subscription:
            if let subID = plan.subscriptionID,
               let sub = subscriptions.first(where: { $0.id == subID }) {
                coveredCount = nodes.filter { $0.subscriptionID == subID }.count
                scopeLabel = "\(tr("订阅合算")) · \(coveredCount)"
                if plan.syncUpstreamSubscriptionUsage {
                    if let upstreamUsed = sub.usedTrafficBytes {
                        usedBytes = max(usedBytes, upstreamUsed + plan.recordedUplinkBytes + plan.recordedDownlinkBytes)
                    }
                    if !plan.isUnlimited, let upstreamTotal = sub.totalTrafficBytes, upstreamTotal > 0, plan.quotaLimitBytes == 0 {
                        limitBytes = upstreamTotal
                    }
                }
            } else {
                coveredCount = 0
                scopeLabel = tr("订阅合算")
            }
        case .customNodes:
            let validCount = nodes.filter { plan.memberNodeIDs.contains($0.id) }.count
            coveredCount = validCount
            scopeLabel = validCount <= 1 ? tr("单节点独立") : trFormat("%d 节点合算", validCount)
        }

        let displayTitle = plan.scopeKind == .allNodes && plan.name == "全局月度流量"
            ? tr("全局周期总流量")
            : plan.name

        return ResolvedTrafficPlanSnapshot(
            id: plan.id,
            title: displayTitle,
            scopeLabel: scopeLabel,
            scopeKind: plan.scopeKind,
            isUnlimited: plan.isUnlimited,
            usedBytes: max(0, usedBytes),
            uplinkBytes: plan.recordedUplinkBytes,
            downlinkBytes: plan.recordedDownlinkBytes,
            limitBytes: max(0, limitBytes),
            cycleDescription: plan.cycleRuleShortDescription,
            nextResetDate: window.nextReset,
            daysUntilReset: daysLeft,
            coveredNodeCount: coveredCount,
            isAutoSynthesizedSubscription: false
        )
    }

    public func globalTrafficSnapshot() -> ResolvedTrafficPlanSnapshot {
        resolveTrafficPlanSnapshot(for: trafficMetering.globalPlan)
    }

    /// Resolves the most specific traffic plan for the currently selected server node:
    /// 1) Custom single-node / multi-node combined pool covering `selectedNode` (or its LB members)
    /// 2) Custom `.subscription` plan for `selectedNode.subscriptionID`
    /// 3) Automatic upstream `Subscription-Userinfo` pool if the subscription reports traffic
    /// 4) Global billing cycle plan (`全局周期总流量`)
    public func activeTrafficSnapshotForCurrentSelection() -> ResolvedTrafficPlanSnapshot {
        let now = Date()
        if let node = selectedNode {
            let memberSet: Set<UUID> = {
                if node.kind == .loadBalancer, let ids = node.balancerConfig?.memberNodeIDs {
                    return Set(ids).union([node.id])
                }
                return [node.id]
            }()

            if let customNodePlan = trafficMetering.customPlans.first(where: {
                $0.scopeKind == .customNodes && !Set($0.memberNodeIDs).isDisjoint(with: memberSet)
            }) {
                return resolveTrafficPlanSnapshot(for: customNodePlan, now: now)
            }

            if let subID = node.subscriptionID {
                if let subPlan = trafficMetering.customPlans.first(where: {
                    $0.scopeKind == .subscription && $0.subscriptionID == subID
                }) {
                    return resolveTrafficPlanSnapshot(for: subPlan, now: now)
                }

                if let sub = subscriptions.first(where: { $0.id == subID }),
                   ((sub.totalTrafficBytes ?? 0) > 0 || (sub.usedTrafficBytes ?? 0) > 0) {
                    let subNodes = nodes.filter { $0.subscriptionID == subID }
                    let localUp = subNodes.reduce(Int64(0)) { $0 + (trafficMetering.perNodeCycleUsage[$1.id.uuidString]?.uplinkBytes ?? 0) }
                    let localDown = subNodes.reduce(Int64(0)) { $0 + (trafficMetering.perNodeCycleUsage[$1.id.uuidString]?.downlinkBytes ?? 0) }
                    let totalLimit = sub.totalTrafficBytes ?? 0
                    let used = max(sub.usedTrafficBytes ?? 0, localUp + localDown)
                    let daysLeft = sub.expireDate.map { exp in
                        max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: exp).day ?? 0)
                    }
                    return ResolvedTrafficPlanSnapshot(
                        id: sub.id,
                        title: sub.name,
                        scopeLabel: trFormat("订阅包 · %d 节点合算", subNodes.count),
                        scopeKind: .subscription,
                        isUnlimited: totalLimit <= 0,
                        usedBytes: used,
                        uplinkBytes: localUp,
                        downlinkBytes: localDown,
                        limitBytes: totalLimit,
                        cycleDescription: sub.expireDate != nil ? tr("按订阅账单周期") : tr("上游订阅总账"),
                        nextResetDate: sub.expireDate,
                        daysUntilReset: daysLeft,
                        coveredNodeCount: subNodes.count,
                        isAutoSynthesizedSubscription: true
                    )
                }
            }
        }
        return resolveTrafficPlanSnapshot(for: trafficMetering.globalPlan, now: now)
    }

    public func recordedCycleBytes(for nodeID: UUID) -> Int64 {
        trafficMetering.perNodeCycleUsage[nodeID.uuidString]?.totalBytes ?? 0
    }

    public func upsertTrafficPlan(_ plan: TrafficQuotaPlan) {
        if plan.id == trafficMetering.globalPlan.id || plan.scopeKind == .allNodes {
            var updated = plan
            updated.id = trafficMetering.globalPlan.id
            updated.scopeKind = .allNodes
            trafficMetering.globalPlan = updated
        } else if let idx = trafficMetering.customPlans.firstIndex(where: { $0.id == plan.id }) {
            trafficMetering.customPlans[idx] = plan
        } else {
            trafficMetering.customPlans.append(plan)
        }
        savePersistedState()
        publishWidgetState()
    }

    public func deleteTrafficPlan(_ planID: UUID) {
        guard planID != trafficMetering.globalPlan.id else { return }
        trafficMetering.customPlans.removeAll { $0.id == planID }
        savePersistedState()
        publishWidgetState()
    }

    public func resetTrafficPlanCurrentCycle(_ planID: UUID) {
        let now = Date()
        if planID == trafficMetering.globalPlan.id {
            trafficMetering.globalPlan.recordedUplinkBytes = 0
            trafficMetering.globalPlan.recordedDownlinkBytes = 0
            trafficMetering.globalPlan.manualUsedOffsetBytes = 0
            trafficMetering.globalPlan.trackedPeriodStart = trafficMetering.globalPlan.currentWindow(now: now).start
            trafficMetering.perNodeCycleUsage.removeAll()
        } else if let idx = trafficMetering.customPlans.firstIndex(where: { $0.id == planID }) {
            trafficMetering.customPlans[idx].recordedUplinkBytes = 0
            trafficMetering.customPlans[idx].recordedDownlinkBytes = 0
            trafficMetering.customPlans[idx].manualUsedOffsetBytes = 0
            trafficMetering.customPlans[idx].trackedPeriodStart = trafficMetering.customPlans[idx].currentWindow(now: now).start
        }
        savePersistedState()
        publishWidgetState()
        showBanner(tr("已清零当前周期的流量统计"), tone: .success)
    }
}
