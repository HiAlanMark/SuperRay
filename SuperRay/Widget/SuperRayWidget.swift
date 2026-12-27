import AppIntents
import SwiftUI
import WidgetKit
#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

struct SuperRayTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: SuperRayWidgetSnapshot
}

struct SuperRayTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SuperRayTimelineEntry {
        SuperRayTimelineEntry(
            date: Date(),
            snapshot: SuperRayWidgetSnapshot(
                status: .connected,
                statusTitle: "已保护连接",
                isPaused: false,
                serverName: "Tokyo Reality 01",
                serverProtocol: "VLESS",
                routingModeTitle: "智能分流",
                connectedAt: Date().addingTimeInterval(-1840),
                uplinkBytes: 86 * 1024 * 1024,
                downlinkBytes: 640 * 1024 * 1024,
                downlinkSpeedText: "4.8 MB/s",
                uplinkSpeedText: "620 KB/s",
                cyclePlanTitle: "主力订阅池",
                cycleIsUnlimited: false,
                cycleUsedBytes: 46 * 1024 * 1024 * 1024,
                cycleLimitBytes: 200 * 1024 * 1024 * 1024,
                cycleUsedText: "46.0 GB",
                cycleLimitText: "200 GB",
                cycleResetSummary: "每月 1 日重置"
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SuperRayTimelineEntry) -> Void) {
        completion(SuperRayTimelineEntry(date: Date(), snapshot: SuperRayWidgetBridge.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SuperRayTimelineEntry>) -> Void) {
        let entry = SuperRayTimelineEntry(date: Date(), snapshot: SuperRayWidgetBridge.loadSnapshot())
        let refresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

struct SuperRayHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: SuperRayConstants.widgetKind,
            provider: SuperRayTimelineProvider()
        ) { entry in
            SuperRayWidgetView(entry: entry)
                .widgetURL(URL(string: "\(SuperRayConstants.urlScheme)://connect"))
        }
        .configurationDisplayName("SuperRay")
        .description("查看连接状态、周期流量额度进度并一键开启、暂停或断开加密隧道。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

struct SuperRayControlValueProvider: ControlValueProvider {
    var previewValue: SuperRayWidgetSnapshot {
        SuperRayWidgetSnapshot(status: .connected, serverName: "SuperRay")
    }

    func currentValue() async throws -> SuperRayWidgetSnapshot {
        SuperRayWidgetBridge.loadSnapshot()
    }
}

struct SuperRayControlCenterWidget: ControlWidget {
    private static let brandBlue = Color(red: 0.024, green: 0.435, blue: 0.941)

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: SuperRayConstants.controlWidgetKind,
            provider: SuperRayControlValueProvider()
        ) { snapshot in
            ControlWidgetToggle(
                "SuperRay",
                isOn: snapshot.status.isActiveOrTransitioning,
                action: SetSuperRayVPNStateIntent()
            ) { _ in
                Label {
                    Text("SuperRay")
                } icon: {
                    Image("SuperRayControlMark")
                }
                .controlWidgetStatus(Text(snapshot.effectiveStatusTitle))
            }
            .tint(Self.brandBlue)
        }
        .displayName("SuperRay")
        .description("使用 SuperRay 专属品牌图标在控制中心与锁屏一键开启或关闭隧道。")
    }
}

// MARK: - Dynamic Island & Lock Screen Live Activity Widget (iOS / iPadOS)

#if os(iOS) && canImport(ActivityKit)
struct SuperRayConnectionLiveActivity: Widget {
    private let brandBlue = Color(red: 0.024, green: 0.435, blue: 0.941)
    private let brandCyan = Color(red: 0.0, green: 0.86, blue: 0.92)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SuperRayLiveActivityAttributes.self) { context in
            lockScreenLiveActivityBanner(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.76))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 7) {
                        ZStack {
                            Circle()
                                .fill(brandBlue.opacity(0.22))
                                .frame(width: 28, height: 28)
                            WidgetSuperRayMarkShape()
                                .fill(
                                    LinearGradient(
                                        colors: [brandBlue, brandCyan],
                                        startPoint: .bottomLeading,
                                        endPoint: .topTrailing
                                    )
                                )
                                .frame(width: 16, height: 12.4)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(state.serverName)
                                .font(.system(size: 13.5, weight: .semibold))
                                .lineLimit(1)
                            Text("\(state.serverProtocol) · \(state.routingModeTitle)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 2)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        if let start = state.connectedAt, state.status == .connected {
                            Text(start, style: .timer)
                                .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.green)
                                .multilineTextAlignment(.trailing)
                        } else {
                            Text(state.statusTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text("↓ \(state.downlinkSpeedText)")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.trailing, 2)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 9) {
                        // Cycle Traffic Quota Bar inside Dynamic Island
                        VStack(spacing: 4) {
                            HStack {
                                Text(state.cyclePlanTitle)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                if state.cycleIsUnlimited {
                                    Text("\(state.cycleUsedText) · ∞")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.primary)
                                } else {
                                    Text("\(state.cycleUsedText) / \(state.cycleLimitText)")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.primary)
                                }
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.14))
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [brandBlue, brandCyan],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(
                                            width: state.cycleIsUnlimited
                                                ? max(18, geo.size.width * 0.35)
                                                : max(8, geo.size.width * min(1.0, max(0.03, state.cycleUsageFraction)))
                                        )
                                }
                            }
                            .frame(height: 4.5)
                        }

                        // Quick Action Buttons (Pause & Disconnect)
                        HStack(spacing: 10) {
                            Button(intent: PauseSuperRayVPNIntent()) {
                                HStack(spacing: 5) {
                                    Image(systemName: "pause.fill")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("暂停")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6.5)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                            }
                            .buttonStyle(.plain)

                            Button(intent: DisconnectSuperRayVPNIntent()) {
                                HStack(spacing: 5) {
                                    Image(systemName: "stop.fill")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("断开")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.45))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6.5)
                                .background(Capsule().fill(Color.red.opacity(0.18)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(state.status == .connected ? Color.green : Color.orange)
                        .frame(width: 6.5, height: 6.5)
                    WidgetSuperRayMarkShape()
                        .fill(
                            LinearGradient(
                                colors: [brandBlue, brandCyan],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                        )
                        .frame(width: 14, height: 10.8)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                if let start = state.connectedAt, state.status == .connected {
                    Text(start, style: .timer)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.green)
                        .frame(maxWidth: 54)
                } else {
                    Text(state.statusTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                }
            } minimal: {
                WidgetSuperRayMarkShape()
                    .fill(
                        LinearGradient(
                            colors: [brandBlue, brandCyan],
                            startPoint: .bottomLeading,
                            endPoint: .topTrailing
                        )
                    )
                    .frame(width: 14, height: 10.8)
            }
            .widgetURL(URL(string: "\(SuperRayConstants.urlScheme)://connect"))
        }
    }

    private func lockScreenLiveActivityBanner(state: SuperRayLiveActivityAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(brandBlue.opacity(0.24))
                        .frame(width: 34, height: 34)
                    WidgetSuperRayMarkShape()
                        .fill(
                            LinearGradient(
                                colors: [brandBlue, brandCyan],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                        )
                        .frame(width: 18, height: 14)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(state.status == .connected ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text(state.serverName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    Text("SuperRay · \(state.routingModeTitle) · \(state.serverProtocol)")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 2) {
                    if let start = state.connectedAt, state.status == .connected {
                        Text(start, style: .timer)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.green)
                            .multilineTextAlignment(.trailing)
                    } else {
                        Text(state.statusTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Text("↓ \(state.downlinkSpeedText) · ↑ \(state.uplinkSpeedText)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }

            // Cycle Quota Bar + Pause / Disconnect Controls
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(state.cyclePlanTitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(
                            state.cycleIsUnlimited
                                ? "\(state.cycleUsedText) · ∞"
                                : "\(state.cycleUsedText) / \(state.cycleLimitText)"
                        )
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.16))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [brandBlue, brandCyan],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(
                                    width: state.cycleIsUnlimited
                                        ? max(16, geo.size.width * 0.35)
                                        : max(8, geo.size.width * min(1.0, max(0.04, state.cycleUsageFraction)))
                                )
                        }
                    }
                    .frame(height: 5)
                }

                HStack(spacing: 7) {
                    Button(intent: PauseSuperRayVPNIntent()) {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 30)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                    }
                    .buttonStyle(.plain)

                    Button(intent: DisconnectSuperRayVPNIntent()) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.48))
                            .frame(width: 32, height: 30)
                            .background(Capsule().fill(Color.red.opacity(0.24)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}
#endif

@main
struct SuperRayWidgetBundle: WidgetBundle {
    var body: some Widget {
        SuperRayHomeWidget()
        SuperRayControlCenterWidget()
        #if os(iOS) && canImport(ActivityKit)
        SuperRayConnectionLiveActivity()
        #endif
    }
}

// MARK: - Minimalist Apple First-Party Liquid Glass Widget Views (With Cycle Traffic Quota Progress)

private struct SuperRayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    let entry: SuperRayTimelineEntry

    private var snap: SuperRayWidgetSnapshot { entry.snapshot }
    private var isConnected: Bool { snap.status == .connected }
    private var isPaused: Bool { snap.isPaused && snap.status == .disconnected }

    private let brandBlue = Color(red: 0.024, green: 0.435, blue: 0.941)
    private let brandCyan = Color(red: 0.0, green: 0.88, blue: 0.92)

    private var statusDotColor: Color {
        if isConnected { return Color(.systemGreen) }
        if isPaused { return Color(.systemOrange) }
        return Color(.tertiaryLabel)
    }

    private var quotaBarTint: Color {
        if snap.cycleIsUnlimited { return brandBlue }
        let r = snap.cycleUsageFraction
        if r >= 0.90 { return Color(.systemRed) }
        if r >= 0.75 { return Color(.systemOrange) }
        return brandBlue
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallWidget
            case .systemMedium:
                mediumWidget
            case .systemLarge:
                largeWidget
            case .accessoryCircular:
                circularLockWidget
            case .accessoryRectangular:
                rectangularLockWidget
            case .accessoryInline:
                inlineLockWidget
            default:
                smallWidget
            }
        }
        .containerBackground(for: .widget) {
            if renderingMode == .accented {
                Color.clear
            } else {
                Color(.systemBackground)
            }
        }
    }

    // MARK: - Small Home Widget

    private var smallWidget: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 8, height: 8)
                    .widgetAccentable()

                Text("SuperRay")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Button(intent: ToggleSuperRayVPNIntent()) {
                    Group {
                        if isConnected {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                        } else {
                            WidgetSuperRayMarkShape()
                                .fill(
                                    LinearGradient(
                                        colors: [brandBlue, brandCyan],
                                        startPoint: .bottomLeading,
                                        endPoint: .topTrailing
                                    )
                                )
                                .frame(width: 15, height: 11.6)
                        }
                    }
                    .frame(width: 28, height: 28)
                }
                .buttonStyle(.glass)
            }

            Spacer(minLength: 2)

            Text(snap.effectiveStatusTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .widgetAccentable()

            Text(snap.serverName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            // Compact Cycle Quota Mini Strip
            VStack(alignment: .leading, spacing: 3) {
                Text(
                    snap.cycleIsUnlimited
                        ? "\(snap.cycleUsedText) · ∞"
                        : "\(snap.cycleUsedText) / \(snap.cycleLimitText)"
                )
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)

                quotaProgressBar(height: 3.5)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Medium Home Widget (With Full Cycle Quota Progress)

    private var mediumWidget: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 8, height: 8)
                            .widgetAccentable()
                        Text("SuperRay · \(snap.routingModeTitle)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Text(snap.effectiveStatusTitle)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .widgetAccentable()

                    Text("\(snap.serverName) · \(snap.serverProtocol)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 5) {
                    Button(intent: ToggleSuperRayVPNIntent()) {
                        Group {
                            if isConnected {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 13.5, weight: .semibold))
                            } else {
                                WidgetSuperRayMarkShape()
                                    .fill(
                                        LinearGradient(
                                            colors: [brandBlue, brandCyan],
                                            startPoint: .bottomLeading,
                                            endPoint: .topTrailing
                                        )
                                    )
                                    .frame(width: 19, height: 14.6)
                            }
                        }
                        .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.glass)
                    .widgetAccentable()

                    if isConnected, let start = snap.connectedAt {
                        Text(start, style: .timer)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 0)

            // Cycle Quota Bar Row
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(snap.cyclePlanTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(
                        snap.cycleIsUnlimited
                            ? "已用 \(snap.cycleUsedText) · 无限流量"
                            : "\(snap.cycleUsedText) / \(snap.cycleLimitText) (\(snap.cyclePercentageInt)%)"
                    )
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                }

                quotaProgressBar(height: 5)
            }
        }
    }

    // MARK: - Large Home / iPad Desktop Dashboard Widget

    private var largeWidget: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(brandBlue.opacity(0.14))
                        .frame(width: 36, height: 36)
                    WidgetSuperRayMarkShape()
                        .fill(
                            LinearGradient(
                                colors: [brandBlue, brandCyan],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                        )
                        .frame(width: 19, height: 14.6)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 7.5, height: 7.5)
                        Text(snap.effectiveStatusTitle)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                    Text("\(snap.routingModeTitle) · \(snap.serverProtocol)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isConnected {
                    Button(intent: PauseSuperRayVPNIntent()) {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.glass)
                }

                Button(intent: ToggleSuperRayVPNIntent()) {
                    Image(systemName: isConnected ? "stop.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 36, height: 34)
                }
                .buttonStyle(.glass)
            }

            Divider()

            // Active Server & Timer Card
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("当前服务器节点")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(snap.serverName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Spacer()
                if isConnected, let start = snap.connectedAt {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("在线时长")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(start, style: .timer)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color(.systemGreen))
                    }
                }
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )

            // Live Session Speed / Bytes
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("↓ 实时下行")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(isConnected ? snap.downlinkSpeedText : "0 B/s")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("↑ 实时上行")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(isConnected ? snap.uplinkSpeedText : "0 B/s")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                )
            }

            Spacer(minLength: 0)

            // Billing Cycle Traffic Quota Progress Card
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(snap.cyclePlanTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    if !snap.cycleResetSummary.isEmpty {
                        Text(snap.cycleResetSummary)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(snap.cycleUsedText)
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .foregroundStyle(.primary)
                    if snap.cycleIsUnlimited {
                        Text("· 无限流量套餐")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("/ \(snap.cycleLimitText)")
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(snap.cyclePercentageInt)%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(quotaBarTint)
                    }
                }

                quotaProgressBar(height: 6)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
        }
    }

    // MARK: - Lock Screen Accessory Widgets

    private var circularLockWidget: some View {
        ZStack {
            if !snap.cycleIsUnlimited && snap.cycleLimitBytes > 0 {
                Gauge(value: snap.cycleUsageFraction) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryCircularCapacity)
            } else {
                AccessoryWidgetBackground()
            }
            WidgetSuperRayMarkShape()
                .fill(Color.primary)
                .frame(width: 22, height: 17)
                .opacity(isConnected ? 1.0 : 0.72)
                .widgetAccentable()
        }
    }

    private var rectangularLockWidget: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text("SuperRay · \(snap.effectiveStatusTitle)")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .widgetAccentable()
            Text(snap.serverName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(
                snap.cycleIsUnlimited
                    ? "流量 \(snap.cycleUsedText) · ∞"
                    : "流量 \(snap.cycleUsedText) / \(snap.cycleLimitText)"
            )
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    private var inlineLockWidget: some View {
        Text(
            snap.cycleIsUnlimited
                ? "SuperRay \(snap.effectiveStatusTitle) · \(snap.cycleUsedText)"
                : "SuperRay \(snap.effectiveStatusTitle) · \(snap.cyclePercentageInt)%"
        )
    }

    private func quotaProgressBar(height: CGFloat) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                Capsule()
                    .fill(quotaBarTint)
                    .frame(
                        width: snap.cycleIsUnlimited
                            ? (snap.cycleUsedBytes > 0 ? max(12, geo.size.width * 0.32) : 0)
                            : (snap.cycleUsedBytes > 0 ? max(6, geo.size.width * snap.cycleUsageFraction) : 0)
                    )
            }
        }
        .frame(height: height)
    }
}

private struct WidgetSuperRayMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        @inline(__always) func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + nx * rect.width, y: rect.minY + ny * rect.height)
        }
        p.move(to: pt(0.000867, 0.910810))
        p.addLine(to: pt(0.000000, 0.902530))
        p.addCurve(to: pt(0.478691, 0.000000), control1: pt(0.429292, 0.453616), control2: pt(0.486024, 0.350422))
        p.addCurve(to: pt(1.000000, 0.054894), control1: pt(0.616637, 0.220598), control2: pt(0.665523, 0.250856))
        p.addCurve(to: pt(0.711808, 0.841145), control1: pt(0.712636, 0.420802), control2: pt(0.696708, 0.509532))
        p.addCurve(to: pt(0.010408, 1.000000), control1: pt(0.559708, 0.619627), control2: pt(0.479440, 0.640992))
        p.addLine(to: pt(0.010172, 0.997649))
        p.addLine(to: pt(0.696432, 0.329108))
        p.addLine(to: pt(0.000867, 0.910708))
        p.closeSubpath()
        return p
    }
}
