import Foundation
import WidgetKit
#if !SUPERRAY_TUNNEL_EXTENSION
import AppIntents
#endif
#if os(iOS) && canImport(ActivityKit) && !SUPERRAY_TUNNEL_EXTENSION
import ActivityKit
#endif

public enum SuperRayConnectionStatus: String, Codable, Sendable {
    case disconnected
    case connecting
    case connected
    case disconnecting
    case failed

    public var title: String {
        switch self {
        case .disconnected: return "未连接"
        case .connecting: return "正在连接…"
        case .connected: return "已保护连接"
        case .disconnecting: return "正在断开…"
        case .failed: return "连接异常"
        }
    }

    public var symbolName: String {
        switch self {
        case .disconnected: return "bolt.shield"
        case .connecting, .disconnecting: return "arrow.trianglehead.2.clockwise.rotate.90"
        case .connected: return "bolt.shield.fill"
        case .failed: return "exclamationmark.shield.fill"
        }
    }

    public var isActiveOrTransitioning: Bool {
        self == .connected || self == .connecting
    }
}

public struct SuperRayWidgetSnapshot: Codable, Sendable, Equatable {
    public var status: SuperRayConnectionStatus
    public var statusTitle: String?
    public var isPaused: Bool
    public var isDirectStandby: Bool
    public var activeSceneLabel: String?
    public var serverName: String
    public var serverProtocol: String
    public var routingModeTitle: String
    public var connectedAt: Date?
    public var uplinkBytes: Int64
    public var downlinkBytes: Int64
    public var downlinkSpeedText: String
    public var uplinkSpeedText: String
    public var cyclePlanTitle: String
    public var cycleIsUnlimited: Bool
    public var cycleUsedBytes: Int64
    public var cycleLimitBytes: Int64
    public var cycleUsedText: String
    public var cycleLimitText: String
    public var cycleResetSummary: String
    public var updatedAt: Date

    private static func activeFallbackLanguageCode() -> String {
        if let saved = UserDefaults(suiteName: SuperRayConstants.appGroupID)?.string(forKey: "superray.resolvedLanguageCode"),
           !saved.isEmpty {
            return saved
        }
        let candidates = UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? Locale.preferredLanguages
        guard let firstRaw = candidates.first?.trimmingCharacters(in: .whitespacesAndNewlines),
              !firstRaw.isEmpty else {
            return "en"
        }
        let normalized = firstRaw.lowercased().replacingOccurrences(of: "_", with: "-")
        let subtags = normalized.split(separator: "-").map(String.init)
        guard let primary = subtags.first else { return "en" }
        switch primary {
        case "en": return "en"
        case "zh", "yue":
            if subtags.contains("hans") { return "zh-Hans" }
            if subtags.contains("hant") || subtags.contains("tw") || subtags.contains("hk") || subtags.contains("mo") {
                return "zh-Hant"
            }
            return "zh-Hans"
        case "ja": return "ja"
        case "ko": return "ko"
        case "ru": return "ru"
        case "es": return "es"
        case "fr": return "fr"
        default: return "en"
        }
    }

    private static func localizedDefault(_ key: String) -> String {
        let lang = activeFallbackLanguageCode()
        switch (key, lang) {
        case ("disconnected", "zh-Hans"): return "未连接"
        case ("disconnected", "zh-Hant"): return "未連線"
        case ("disconnected", "ja"): return "未接続"
        case ("disconnected", "ko"): return "연결 안 됨"
        case ("disconnected", "ru"): return "Отключено"
        case ("disconnected", "es"): return "Desconectado"
        case ("disconnected", "fr"): return "Déconnecté"
        case ("disconnected", _): return "Disconnected"

        case ("paused", "zh-Hans"): return "已暂停"
        case ("paused", "zh-Hant"): return "已暫停"
        case ("paused", "ja"): return "一時停止中"
        case ("paused", "ko"): return "일시 정지됨"
        case ("paused", "ru"): return "Пауза"
        case ("paused", "es"): return "En pausa"
        case ("paused", "fr"): return "En pause"
        case ("paused", _): return "Paused"

        case ("standby", "zh-Hans"): return "常驻直连待命"
        case ("standby", "zh-Hant"): return "常駐直連待命"
        case ("standby", "ja"): return "常駐直結待機"
        case ("standby", "ko"): return "상시 직접 연결 대기"
        case ("standby", "ru"): return "Прямой режим ожидания"
        case ("standby", "es"): return "Espera directa activa"
        case ("standby", "fr"): return "Veille directe active"
        case ("standby", _): return "Direct Standby"

        case ("noNode", "zh-Hans"): return "未选择节点"
        case ("noNode", "zh-Hant"): return "未選擇節點"
        case ("noNode", "ja"): return "ノード未選択"
        case ("noNode", "ko"): return "노드 미선택"
        case ("noNode", "ru"): return "Узел не выбран"
        case ("noNode", "es"): return "Sin nodo seleccionado"
        case ("noNode", "fr"): return "Aucun nœud sélectionné"
        case ("noNode", _): return "No Node Selected"

        case ("smartRouting", "zh-Hans"): return "智能分流"
        case ("smartRouting", "zh-Hant"): return "智慧分流"
        case ("smartRouting", "ja"): return "スマート分流"
        case ("smartRouting", "ko"): return "스마트 라우팅"
        case ("smartRouting", "ru"): return "Умная маршрутизация"
        case ("smartRouting", "es"): return "Enrutamiento inteligente"
        case ("smartRouting", "fr"): return "Routage intelligent"
        case ("smartRouting", _): return "Smart Routing"

        case ("globalTraffic", "zh-Hans"): return "全局周期总流量"
        case ("globalTraffic", "zh-Hant"): return "全域週期總流量"
        case ("globalTraffic", "ja"): return "周期総通信量"
        case ("globalTraffic", "ko"): return "주기 총 트래픽"
        case ("globalTraffic", "ru"): return "Общий трафик за цикл"
        case ("globalTraffic", "es"): return "Tráfico total del ciclo"
        case ("globalTraffic", "fr"): return "Trafic total du cycle"
        case ("globalTraffic", _): return "Total Cycle Traffic"

        case ("monthlyReset", "zh-Hans"): return "每月 1 日重置"
        case ("monthlyReset", "zh-Hant"): return "每月 1 日重置"
        case ("monthlyReset", "ja"): return "毎月1日にリセット"
        case ("monthlyReset", "ko"): return "매월 1일 초기화"
        case ("monthlyReset", "ru"): return "Сброс 1-го числа"
        case ("monthlyReset", "es"): return "Reinicio el día 1"
        case ("monthlyReset", "fr"): return "Réinit. le 1er du mois"
        default: return "Resets on Day 1"
        }
    }

    public var effectiveStatusTitle: String {
        if isPaused && status == .disconnected {
            return statusTitle ?? Self.localizedDefault("paused")
        }
        if isDirectStandby && status == .connected {
            return statusTitle ?? Self.localizedDefault("standby")
        }
        if let statusTitle, !statusTitle.isEmpty {
            return statusTitle
        }
        if status == .disconnected {
            return Self.localizedDefault("disconnected")
        }
        return status.title
    }

    public var cycleUsageFraction: Double {
        guard !cycleIsUnlimited, cycleLimitBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(cycleUsedBytes) / Double(cycleLimitBytes)))
    }

    public var cyclePercentageInt: Int {
        Int((cycleUsageFraction * 100.0).rounded())
    }

    public init(
        status: SuperRayConnectionStatus = .disconnected,
        statusTitle: String? = nil,
        isPaused: Bool = false,
        isDirectStandby: Bool = false,
        activeSceneLabel: String? = nil,
        serverName: String? = nil,
        serverProtocol: String = "VPN",
        routingModeTitle: String? = nil,
        connectedAt: Date? = nil,
        uplinkBytes: Int64 = 0,
        downlinkBytes: Int64 = 0,
        downlinkSpeedText: String = "0 B/s",
        uplinkSpeedText: String = "0 B/s",
        cyclePlanTitle: String? = nil,
        cycleIsUnlimited: Bool = true,
        cycleUsedBytes: Int64 = 0,
        cycleLimitBytes: Int64 = 0,
        cycleUsedText: String = "0 B",
        cycleLimitText: String = "∞",
        cycleResetSummary: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.status = status
        self.statusTitle = statusTitle
        self.isPaused = isPaused
        self.isDirectStandby = isDirectStandby
        self.activeSceneLabel = activeSceneLabel
        self.serverName = serverName ?? Self.localizedDefault("noNode")
        self.serverProtocol = serverProtocol
        self.routingModeTitle = routingModeTitle ?? Self.localizedDefault("smartRouting")
        self.connectedAt = connectedAt
        self.uplinkBytes = uplinkBytes
        self.downlinkBytes = downlinkBytes
        self.downlinkSpeedText = downlinkSpeedText
        self.uplinkSpeedText = uplinkSpeedText
        self.cyclePlanTitle = cyclePlanTitle ?? Self.localizedDefault("globalTraffic")
        self.cycleIsUnlimited = cycleIsUnlimited
        self.cycleUsedBytes = cycleUsedBytes
        self.cycleLimitBytes = cycleLimitBytes
        self.cycleUsedText = cycleUsedText
        self.cycleLimitText = cycleLimitText
        self.cycleResetSummary = cycleResetSummary ?? Self.localizedDefault("monthlyReset")
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.status = try c.decodeIfPresent(SuperRayConnectionStatus.self, forKey: .status) ?? .disconnected
        self.statusTitle = try c.decodeIfPresent(String.self, forKey: .statusTitle)
        self.isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        self.isDirectStandby = try c.decodeIfPresent(Bool.self, forKey: .isDirectStandby) ?? false
        self.activeSceneLabel = try c.decodeIfPresent(String.self, forKey: .activeSceneLabel)
        self.serverName = try c.decodeIfPresent(String.self, forKey: .serverName) ?? "未选择节点"
        self.serverProtocol = try c.decodeIfPresent(String.self, forKey: .serverProtocol) ?? "Xray"
        self.routingModeTitle = try c.decodeIfPresent(String.self, forKey: .routingModeTitle) ?? "智能分流"
        self.connectedAt = try c.decodeIfPresent(Date.self, forKey: .connectedAt)
        self.uplinkBytes = try c.decodeIfPresent(Int64.self, forKey: .uplinkBytes) ?? 0
        self.downlinkBytes = try c.decodeIfPresent(Int64.self, forKey: .downlinkBytes) ?? 0
        self.downlinkSpeedText = try c.decodeIfPresent(String.self, forKey: .downlinkSpeedText) ?? "0 B/s"
        self.uplinkSpeedText = try c.decodeIfPresent(String.self, forKey: .uplinkSpeedText) ?? "0 B/s"
        self.cyclePlanTitle = try c.decodeIfPresent(String.self, forKey: .cyclePlanTitle) ?? "全局周期总流量"
        self.cycleIsUnlimited = try c.decodeIfPresent(Bool.self, forKey: .cycleIsUnlimited) ?? true
        self.cycleUsedBytes = try c.decodeIfPresent(Int64.self, forKey: .cycleUsedBytes) ?? 0
        self.cycleLimitBytes = try c.decodeIfPresent(Int64.self, forKey: .cycleLimitBytes) ?? 0
        self.cycleUsedText = try c.decodeIfPresent(String.self, forKey: .cycleUsedText) ?? "0 B"
        self.cycleLimitText = try c.decodeIfPresent(String.self, forKey: .cycleLimitText) ?? "∞"
        self.cycleResetSummary = try c.decodeIfPresent(String.self, forKey: .cycleResetSummary) ?? ""
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

public struct SuperRayShortcutConnectionIssue: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case noNodeConfigured
        case nodeUnreachable
        case tunnelStartFailed
        case licenseRequired
    }

    public var id: UUID
    public var kind: Kind
    public var title: String
    public var message: String
    public var failedNodeID: UUID?
    public var failedNodeName: String?
    public var technicalDetail: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        kind: Kind,
        title: String,
        message: String,
        failedNodeID: UUID? = nil,
        failedNodeName: String? = nil,
        technicalDetail: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.failedNodeID = failedNodeID
        self.failedNodeName = failedNodeName
        self.technicalDetail = technicalDetail
        self.createdAt = createdAt
    }
}

public enum SuperRayShortcutExecutionOutcome: Sendable, Equatable {
    case completedSilently
    case requiresForegroundAttention(SuperRayShortcutConnectionIssue)
}

public struct SuperRayQueuedIntentCommand: Codable, Sendable, Equatable {
    public enum Action: String, Codable, Sendable {
        case toggle
        case connect
        case pause
        case disconnect
        case setRoutingMode
    }

    public var action: Action
    public var argument: String?
    public var timestamp: TimeInterval

    public init(action: Action, argument: String? = nil, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        self.action = action
        self.argument = argument
        self.timestamp = timestamp
    }
}

public enum SuperRayWidgetBridge {
    public static let intentCommandNotificationName = Notification.Name("com.superray.app.intentCommand")
    public static let shortcutIssueNotificationName = Notification.Name("com.superray.app.shortcutIssue")
    private static let defaultsKey = "superray.widget.snapshot"
    private static let pendingToggleKey = "superray.widget.pending_toggle"
    private static let pendingCommandKey = "superray.widget.pending_command_v2"
    private static let pendingShortcutIssueKey = "superray.widget.pending_shortcut_issue_v1"

    private static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: SuperRayConstants.appGroupID)
    }

    private static var fileURL: URL {
        SuperRayConstants.sharedContainerURL()
            .appendingPathComponent(SuperRayConstants.widgetSnapshotRelativePath)
    }

    public static func loadSnapshot() -> SuperRayWidgetSnapshot {
        let decoder = JSONDecoder()
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? decoder.decode(SuperRayWidgetSnapshot.self, from: data) {
            return decoded
        }
        if let data = sharedDefaults?.data(forKey: defaultsKey),
           let decoded = try? decoder.decode(SuperRayWidgetSnapshot.self, from: data) {
            return decoded
        }
        return SuperRayWidgetSnapshot()
    }

    public static func publish(_ snapshot: SuperRayWidgetSnapshot, reloadWidgets: Bool = true) {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(snapshot) else { return }
        sharedDefaults?.set(data, forKey: defaultsKey)
        let url = fileURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
        if reloadWidgets {
            WidgetCenter.shared.reloadAllTimelines()
            #if os(iOS)
            if #available(iOS 18.0, *) {
                ControlCenter.shared.reloadAllControls()
            }
            #endif
        }
    }

    public static func updateStatusOnly(_ status: SuperRayConnectionStatus) {
        var current = loadSnapshot()
        current.status = status
        if status == .connected && current.connectedAt == nil {
            current.connectedAt = Date()
        } else if status == .disconnected {
            current.connectedAt = nil
            current.uplinkBytes = 0
            current.downlinkBytes = 0
            current.downlinkSpeedText = "0 B/s"
            current.uplinkSpeedText = "0 B/s"
        }
        current.updatedAt = Date()
        publish(current)
    }

    public static func enqueueIntentCommand(_ action: SuperRayQueuedIntentCommand.Action, argument: String? = nil) {
        let cmd = SuperRayQueuedIntentCommand(action: action, argument: argument)
        if let data = try? JSONEncoder().encode(cmd) {
            sharedDefaults?.set(data, forKey: pendingCommandKey)
        }
        NotificationCenter.default.post(name: intentCommandNotificationName, object: nil)
    }

    public static func consumePendingIntentCommand() -> SuperRayQueuedIntentCommand? {
        if let data = sharedDefaults?.data(forKey: pendingCommandKey) {
            sharedDefaults?.removeObject(forKey: pendingCommandKey)
            if let cmd = try? JSONDecoder().decode(SuperRayQueuedIntentCommand.self, from: data),
               Date().timeIntervalSince1970 - cmd.timestamp < 90 {
                return cmd
            }
        }
        if consumePendingToggleRequest() {
            return SuperRayQueuedIntentCommand(action: .toggle)
        }
        return nil
    }

    public static func markPendingToggleRequest() {
        enqueueIntentCommand(.toggle)
    }

    public static func consumePendingToggleRequest() -> Bool {
        guard let ts = sharedDefaults?.object(forKey: pendingToggleKey) as? Double else {
            return false
        }
        sharedDefaults?.removeObject(forKey: pendingToggleKey)
        return Date().timeIntervalSince1970 - ts < 60
    }

    public static func savePendingShortcutIssue(_ issue: SuperRayShortcutConnectionIssue) {
        if let data = try? JSONEncoder().encode(issue) {
            sharedDefaults?.set(data, forKey: pendingShortcutIssueKey)
            let url = SuperRayConstants.runtimeDirectoryURL().appendingPathComponent("pending-shortcut-issue.json")
            try? data.write(to: url, options: .atomic)
        }
        NotificationCenter.default.post(name: shortcutIssueNotificationName, object: nil)
    }

    public static func consumePendingShortcutIssue() -> SuperRayShortcutConnectionIssue? {
        let fileURL = SuperRayConstants.runtimeDirectoryURL().appendingPathComponent("pending-shortcut-issue.json")
        var rawData: Data?
        if let fileData = try? Data(contentsOf: fileURL) {
            rawData = fileData
            try? FileManager.default.removeItem(at: fileURL)
        }
        if let defData = sharedDefaults?.data(forKey: pendingShortcutIssueKey) {
            if rawData == nil { rawData = defData }
            sharedDefaults?.removeObject(forKey: pendingShortcutIssueKey)
        }
        guard let data = rawData,
              let issue = try? JSONDecoder().decode(SuperRayShortcutConnectionIssue.self, from: data),
              Date().timeIntervalSince(issue.createdAt) < 180 else {
            return nil
        }
        return issue
    }
}

// MARK: - Live Activity Attributes (Dynamic Island & Lock Screen Banner on iOS / iPadOS)

#if os(iOS) && canImport(ActivityKit) && !SUPERRAY_TUNNEL_EXTENSION
public struct SuperRayLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var status: SuperRayConnectionStatus
        public var statusTitle: String
        public var isPaused: Bool
        public var serverName: String
        public var serverProtocol: String
        public var routingModeTitle: String
        public var connectedAt: Date?
        public var downlinkSpeedText: String
        public var uplinkSpeedText: String
        public var sessionTotalText: String
        public var cyclePlanTitle: String
        public var cycleIsUnlimited: Bool
        public var cycleUsedText: String
        public var cycleLimitText: String
        public var cycleUsageFraction: Double

        public init(
            status: SuperRayConnectionStatus,
            statusTitle: String,
            isPaused: Bool = false,
            serverName: String,
            serverProtocol: String,
            routingModeTitle: String,
            connectedAt: Date?,
            downlinkSpeedText: String,
            uplinkSpeedText: String,
            sessionTotalText: String,
            cyclePlanTitle: String,
            cycleIsUnlimited: Bool,
            cycleUsedText: String,
            cycleLimitText: String,
            cycleUsageFraction: Double
        ) {
            self.status = status
            self.statusTitle = statusTitle
            self.isPaused = isPaused
            self.serverName = serverName
            self.serverProtocol = serverProtocol
            self.routingModeTitle = routingModeTitle
            self.connectedAt = connectedAt
            self.downlinkSpeedText = downlinkSpeedText
            self.uplinkSpeedText = uplinkSpeedText
            self.sessionTotalText = sessionTotalText
            self.cyclePlanTitle = cyclePlanTitle
            self.cycleIsUnlimited = cycleIsUnlimited
            self.cycleUsedText = cycleUsedText
            self.cycleLimitText = cycleLimitText
            self.cycleUsageFraction = cycleUsageFraction
        }
    }

    public var sessionTag: String

    public init(sessionTag: String = "SuperRay") {
        self.sessionTag = sessionTag
    }
}
#endif

// MARK: - Shared App Intents (Silent Background Execution + Dynamic Foreground Continuation on Error)

#if !SUPERRAY_TUNNEL_EXTENSION
@MainActor
public final class SuperRayIntentExecutionBridge {
    public static let shared = SuperRayIntentExecutionBridge()

    public var backgroundExecutor: ((SuperRayQueuedIntentCommand) async -> SuperRayShortcutExecutionOutcome)?
    public var foregroundIssuePresenter: ((SuperRayShortcutConnectionIssue) -> Void)?

    private init() {}

    public nonisolated static func execute(_ command: SuperRayQueuedIntentCommand) async -> SuperRayShortcutExecutionOutcome {
        // Wait up to 2.0s during a headless cold background launch for `SuperRayMainEntry` / `AppStore` to register
        for _ in 0..<80 {
            let handler = await MainActor.run { shared.backgroundExecutor }
            if let handler {
                return await handler(command)
            }
            try? await Task.sleep(nanoseconds: 25_000_000)
        }

        // Fallback if executed outside main app binary: enqueue and wake foreground if trying to connect without nodes
        let snap = SuperRayWidgetBridge.loadSnapshot()
        if (command.action == .connect || (command.action == .toggle && !snap.status.isActiveOrTransitioning)),
           snap.serverName == "未选择节点" {
            return .requiresForegroundAttention(
                SuperRayShortcutConnectionIssue(
                    kind: .noNodeConfigured,
                    title: "尚未设置代理节点",
                    message: "当前尚未设置或选择任何可用节点，请打开 SuperRay 添加或选择节点后再开启连接。"
                )
            )
        }
        SuperRayWidgetBridge.enqueueIntentCommand(command.action, argument: command.argument)
        return .completedSilently
    }

    public nonisolated static func presentIssueInForeground(_ issue: SuperRayShortcutConnectionIssue) async {
        await MainActor.run {
            shared.foregroundIssuePresenter?(issue)
        }
    }
}

public struct SetSuperRayVPNStateIntent: SetValueIntent {
    public static let title: LocalizedStringResource = "开关 SuperRay 连接"
    public static let description = IntentDescription("从控制中心或锁屏快捷键静默开启或关闭 SuperRay；仅当未设置节点或节点连接不通时自动打开应用提示处理。")
    public static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(iOS 27.0, macOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    @Parameter(title: "开启连接")
    public var value: Bool

    public init() {
        self.value = false
    }

    public init(value: Bool) {
        self.value = value
    }

    public func perform() async throws -> some IntentResult {
        let cmd = SuperRayQueuedIntentCommand(action: value ? .connect : .disconnect)
        let outcome = await SuperRayIntentExecutionBridge.execute(cmd)
        if case let .requiresForegroundAttention(issue) = outcome {
            SuperRayWidgetBridge.savePendingShortcutIssue(issue)
            try await continueInForeground(
                IntentDialog(stringLiteral: issue.message),
                alwaysConfirm: false
            )
            await SuperRayIntentExecutionBridge.presentIssueInForeground(issue)
        }
        return .result()
    }
}

public struct ToggleSuperRayVPNIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 SuperRay 连接"
    public static let description = IntentDescription("在后台快速开启或断开 SuperRay 加密隧道；若未配置节点或节点不可达则自动打开应用提示。")
    public static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(iOS 27.0, macOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    public init() {}

    public func perform() async throws -> some IntentResult {
        let outcome = await SuperRayIntentExecutionBridge.execute(SuperRayQueuedIntentCommand(action: .toggle))
        if case let .requiresForegroundAttention(issue) = outcome {
            SuperRayWidgetBridge.savePendingShortcutIssue(issue)
            try await continueInForeground(
                IntentDialog(stringLiteral: issue.message),
                alwaysConfirm: false
            )
            await SuperRayIntentExecutionBridge.presentIssueInForeground(issue)
        }
        return .result()
    }
}

public struct ConnectSuperRayVPNIntent: AppIntent {
    public static let title: LocalizedStringResource = "开启 SuperRay 连接"
    public static let description = IntentDescription("在后台静默启动 SuperRay 默认节点连接；若未配置节点或节点连接不通则自动打开应用提示。")
    public static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(iOS 27.0, macOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    public init() {}

    public func perform() async throws -> some IntentResult {
        let outcome = await SuperRayIntentExecutionBridge.execute(SuperRayQueuedIntentCommand(action: .connect))
        if case let .requiresForegroundAttention(issue) = outcome {
            SuperRayWidgetBridge.savePendingShortcutIssue(issue)
            try await continueInForeground(
                IntentDialog(stringLiteral: issue.message),
                alwaysConfirm: false
            )
            await SuperRayIntentExecutionBridge.presentIssueInForeground(issue)
        }
        return .result()
    }
}

public struct PauseSuperRayVPNIntent: AppIntent {
    public static let title: LocalizedStringResource = "暂停 SuperRay 连接"
    public static let description = IntentDescription("在后台临时暂停当前 SuperRay 代理连接，无需打开主应用界面。")
    public static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(iOS 27.0, macOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    public init() {}

    public func perform() async throws -> some IntentResult {
        _ = await SuperRayIntentExecutionBridge.execute(SuperRayQueuedIntentCommand(action: .pause))
        return .result()
    }
}

public struct DisconnectSuperRayVPNIntent: AppIntent {
    public static let title: LocalizedStringResource = "断开 SuperRay 连接"
    public static let description = IntentDescription("在后台静默停止并关闭当前 SuperRay 加密隧道连接，无需打开主应用界面。")
    public static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(iOS 27.0, macOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    public init() {}

    public func perform() async throws -> some IntentResult {
        _ = await SuperRayIntentExecutionBridge.execute(SuperRayQueuedIntentCommand(action: .disconnect))
        return .result()
    }
}

public enum SuperRayShortcutRoutingOption: String, AppEnum, Sendable {
    case smart
    case globalProxy
    case customRules
    case directAll

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "SuperRay 分流模式")
    public static let caseDisplayRepresentations: [SuperRayShortcutRoutingOption: DisplayRepresentation] = [
        .smart: DisplayRepresentation(title: "智能分流"),
        .globalProxy: DisplayRepresentation(title: "全局代理"),
        .customRules: DisplayRepresentation(title: "自定义规则"),
        .directAll: DisplayRepresentation(title: "全部直连"),
    ]
}

public struct SwitchSuperRayRoutingModeIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 SuperRay 分流模式"
    public static let description = IntentDescription("在后台静默切换 SuperRay 为智能分流、全局代理、自定义规则或全部直连模式。")
    public static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @available(iOS 27.0, macOS 27.0, *)
    public static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    @Parameter(title: "目标分流模式", default: .smart)
    public var targetMode: SuperRayShortcutRoutingOption

    public init() {
        self.targetMode = .smart
    }

    public init(targetMode: SuperRayShortcutRoutingOption) {
        self.targetMode = targetMode
    }

    public func perform() async throws -> some IntentResult {
        _ = await SuperRayIntentExecutionBridge.execute(
            SuperRayQueuedIntentCommand(action: .setRoutingMode, argument: targetMode.rawValue)
        )
        return .result()
    }
}

#if os(iOS)
extension SetSuperRayVPNStateIntent: LiveActivityIntent {}
extension ToggleSuperRayVPNIntent: LiveActivityIntent {}
extension ConnectSuperRayVPNIntent: LiveActivityIntent {}
extension PauseSuperRayVPNIntent: LiveActivityIntent {}
extension DisconnectSuperRayVPNIntent: LiveActivityIntent {}
extension SwitchSuperRayRoutingModeIntent: LiveActivityIntent {}
#endif
#endif
