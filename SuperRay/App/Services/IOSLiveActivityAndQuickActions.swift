import AppIntents
import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#endif
#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Apple Shortcuts, Siri & iPhone Action Button Provider (Main App Target Only)

public struct SuperRayShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleSuperRayVPNIntent(),
            phrases: [
                "切换 \(.applicationName) 连接",
                "使用 \(.applicationName) 开关代理",
            ],
            shortTitle: "切换代理连接",
            systemImageName: "bolt.horizontal.circle.fill"
        )
        AppShortcut(
            intent: ConnectSuperRayVPNIntent(),
            phrases: [
                "开启 \(.applicationName) 连接",
                "启动 \(.applicationName) 保护",
            ],
            shortTitle: "开启代理连接",
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: PauseSuperRayVPNIntent(),
            phrases: [
                "暂停 \(.applicationName) 连接",
            ],
            shortTitle: "暂停代理连接",
            systemImageName: "pause.circle.fill"
        )
        AppShortcut(
            intent: DisconnectSuperRayVPNIntent(),
            phrases: [
                "断开 \(.applicationName) 连接",
                "关闭 \(.applicationName) 代理",
            ],
            shortTitle: "断开代理连接",
            systemImageName: "stop.circle.fill"
        )
        AppShortcut(
            intent: SwitchSuperRayRoutingModeIntent(),
            phrases: [
                "切换 \(.applicationName) 分流模式",
            ],
            shortTitle: "切换分流模式",
            systemImageName: "move.3d"
        )
    }
}

#if os(iOS)
// MARK: - Dynamic Island & Lock Screen Live Activity Lifecycle Controller

@MainActor
public final class SuperRayLiveActivityController {
    public static let shared = SuperRayLiveActivityController()

    private var lastUpdateDate: Date = .distantPast

    private init() {}

    public func sync(
        snapshot: SuperRayWidgetSnapshot,
        sessionTotalText: String,
        forceImmediate: Bool = false
    ) {
        #if canImport(ActivityKit)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let state = SuperRayLiveActivityAttributes.ContentState(
            status: snapshot.status,
            statusTitle: snapshot.effectiveStatusTitle,
            isPaused: snapshot.isPaused,
            serverName: snapshot.serverName,
            serverProtocol: snapshot.serverProtocol,
            routingModeTitle: snapshot.routingModeTitle,
            connectedAt: snapshot.connectedAt,
            downlinkSpeedText: snapshot.downlinkSpeedText,
            uplinkSpeedText: snapshot.uplinkSpeedText,
            sessionTotalText: sessionTotalText,
            cyclePlanTitle: snapshot.cyclePlanTitle,
            cycleIsUnlimited: snapshot.cycleIsUnlimited,
            cycleUsedText: snapshot.cycleUsedText,
            cycleLimitText: snapshot.cycleLimitText,
            cycleUsageFraction: snapshot.cycleUsageFraction
        )

        let existing = Activity<SuperRayLiveActivityAttributes>.activities

        switch snapshot.status {
        case .connected, .connecting:
            if let active = existing.first {
                let now = Date()
                guard forceImmediate || now.timeIntervalSince(lastUpdateDate) >= 4.0 else {
                    return
                }
                lastUpdateDate = now
                let content = ActivityContent(state: state, staleDate: now.addingTimeInterval(180))
                Task {
                    await active.update(content)
                }
            } else if snapshot.status == .connected {
                lastUpdateDate = Date()
                let attrs = SuperRayLiveActivityAttributes(sessionTag: "SuperRay")
                let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(180))
                _ = try? Activity.request(
                    attributes: attrs,
                    content: content,
                    pushType: nil
                )
            }

        case .disconnected, .disconnecting, .failed:
            guard !existing.isEmpty else { return }
            lastUpdateDate = .distantPast
            let finalContent = ActivityContent(state: state, staleDate: nil)
            Task {
                for activity in existing {
                    await activity.end(finalContent, dismissalPolicy: .immediate)
                }
            }
        }
        #endif
    }
}

// MARK: - Home Screen Haptic-Touch Quick Actions (iPhone & iPad)

public enum SuperRayHomeQuickAction: String, Sendable {
    case toggleConnection = "com.superray.app.quick.toggle"
    case speedTest = "com.superray.app.quick.speedtest"
    case scanQR = "com.superray.app.quick.scanqr"
    case importClipboard = "com.superray.app.quick.paste"
}

@MainActor
public final class SuperRayQuickActionCenter {
    public static let shared = SuperRayQuickActionCenter()
    public static let didEnqueueNotification = Notification.Name("com.superray.app.homeQuickActionDidEnqueue")

    private var pendingAction: SuperRayHomeQuickAction?

    private init() {}

    public func enqueue(rawType: String) {
        guard let action = SuperRayHomeQuickAction(rawValue: rawType) else { return }
        pendingAction = action
        NotificationCenter.default.post(name: Self.didEnqueueNotification, object: nil)
    }

    public func consumePendingAction() -> SuperRayHomeQuickAction? {
        let current = pendingAction
        pendingAction = nil
        return current
    }

    public func refreshDynamicShortcutItems(
        status: SuperRayConnectionStatus,
        isPaused: Bool,
        selectedServerName: String?
    ) {
        let toggleTitle: String
        let toggleIcon: UIApplicationShortcutIcon
        if status == .connected || status == .connecting {
            toggleTitle = tr("断开代理连接")
            toggleIcon = UIApplicationShortcutIcon(systemImageName: "stop.circle.fill")
        } else if isPaused {
            toggleTitle = tr("恢复代理连接")
            toggleIcon = UIApplicationShortcutIcon(systemImageName: "play.circle.fill")
        } else {
            toggleTitle = tr("立即开启连接")
            toggleIcon = UIApplicationShortcutIcon(systemImageName: "bolt.horizontal.circle.fill")
        }

        let toggleItem = UIApplicationShortcutItem(
            type: SuperRayHomeQuickAction.toggleConnection.rawValue,
            localizedTitle: toggleTitle,
            localizedSubtitle: selectedServerName,
            icon: toggleIcon
        )
        let speedItem = UIApplicationShortcutItem(
            type: SuperRayHomeQuickAction.speedTest.rawValue,
            localizedTitle: tr("测速当前节点"),
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "speedometer")
        )
        let scanItem = UIApplicationShortcutItem(
            type: SuperRayHomeQuickAction.scanQR.rawValue,
            localizedTitle: tr("扫描二维码导入"),
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "qrcode.viewfinder")
        )
        let pasteItem = UIApplicationShortcutItem(
            type: SuperRayHomeQuickAction.importClipboard.rawValue,
            localizedTitle: tr("从剪贴板导入"),
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "doc.on.clipboard")
        )

        UIApplication.shared.shortcutItems = [toggleItem, speedItem, scanItem, pasteItem]
    }
}

public final class SuperRayIOSAppDelegate: NSObject, UIApplicationDelegate {
    private static let legacyShortcutLaunchKey = UIApplication.LaunchOptionsKey(rawValue: "UIApplicationLaunchOptionsShortcutItemKey")

    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if let item = launchOptions?[Self.legacyShortcutLaunchKey] as? UIApplicationShortcutItem {
            let itemType = item.type
            Task { @MainActor in
                SuperRayQuickActionCenter.shared.enqueue(rawType: itemType)
            }
            return false
        }
        return true
    }

    public func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let itemType = shortcutItem.type
        Task { @MainActor in
            SuperRayQuickActionCenter.shared.enqueue(rawType: itemType)
        }
        completionHandler(true)
    }
}
#endif
