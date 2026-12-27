import SwiftUI

struct ShortcutConnectionIssueSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let issue: SuperRayShortcutConnectionIssue
    var onNavigateToServers: () -> Void

    private var accentColor: Color {
        switch issue.kind {
        case .noNodeConfigured:
            return Color.orange
        case .nodeUnreachable, .tunnelStartFailed:
            return SuperRayBrandPalette.failureCrimson
        case .licenseRequired:
            return SuperRayBrandPalette.themeBlueLight
        }
    }

    private var iconSystemName: String {
        switch issue.kind {
        case .noNodeConfigured:
            return "server.rack"
        case .nodeUnreachable:
            return "wifi.exclamationmark"
        case .tunnelStartFailed:
            return "exclamationmark.shield.fill"
        case .licenseRequired:
            return "lock.shield.fill"
        }
    }

    private var preferredDetentHeight: CGFloat {
        switch issue.kind {
        case .noNodeConfigured:
            return 435
        case .nodeUnreachable:
            var h: CGFloat = 395
            if store.nodes.count > 1 { h += 48 }
            if let fid = issue.failedNodeID, store.nodes.contains(where: { $0.id == fid }) { h += 34 }
            return h
        case .tunnelStartFailed, .licenseRequired:
            return 435
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top bar with subtle drag indicator + close button
            HStack {
                Text(tr("快捷连接诊断"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 8)

            VStack(spacing: 16) {
                // Glowing Glass Diagnostic Emblem
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13))
                        .frame(width: 66, height: 66)
                        .overlay {
                            Circle()
                                .strokeBorder(accentColor.opacity(0.35), lineWidth: 1)
                        }

                    Image(systemName: iconSystemName)
                        .font(.system(size: 27, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
                .padding(.top, 6)

                VStack(spacing: 8) {
                    Text(issue.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    if let nodeName = issue.failedNodeName, !nodeName.isEmpty {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(accentColor)
                                .frame(width: 6.5, height: 6.5)
                            Text(nodeName)
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }

                    Text(issue.message)
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }

                // Tailored 1-Tap Resolution Actions
                VStack(spacing: 10) {
                    switch issue.kind {
                    case .noNodeConfigured:
                        primaryActionButton(
                            title: tr("从剪贴板导入节点并连接"),
                            systemImage: "doc.on.clipboard.fill"
                        ) {
                            dismiss()
                            Task {
                                await store.importFromClipboard()
                                if !store.nodes.isEmpty {
                                    await store.connect()
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            secondaryActionButton(
                                title: tr("手动创建节点"),
                                systemImage: "square.and.pencil"
                            ) {
                                dismiss()
                                onNavigateToServers()
                                #if os(macOS)
                                store.triggerMacCreateManualNode()
                                #else
                                store.pendingIOSModalAction = .createManualNode
                                #endif
                            }

                            secondaryActionButton(
                                title: tr("扫码添加"),
                                systemImage: "qrcode.viewfinder"
                            ) {
                                dismiss()
                                #if os(macOS)
                                Task { await store.triggerMacScanScreenQRCode() }
                                #else
                                store.pendingIOSModalAction = .qrScanner
                                #endif
                            }
                        }

                    case .nodeUnreachable:
                        primaryActionButton(
                            title: tr("切换其他可用节点"),
                            systemImage: "arrow.left.arrow.right.circle.fill"
                        ) {
                            dismiss()
                            onNavigateToServers()
                        }

                        if store.nodes.count > 1 {
                            secondaryActionButton(
                                title: tr("批量测速全部节点"),
                                systemImage: "bolt.badge.clock"
                            ) {
                                dismiss()
                                onNavigateToServers()
                                store.pingNodes(store.sortedNodes())
                            }
                        }

                        if let failedID = issue.failedNodeID,
                           let targetNode = store.nodes.first(where: { $0.id == failedID }) {
                            Button {
                                dismiss()
                                Task { await store.connect(explicitNode: targetNode) }
                            } label: {
                                Text(tr("忽略预检，强制尝试连接此节点"))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }

                    case .tunnelStartFailed, .licenseRequired:
                        primaryActionButton(
                            title: tr("在应用内立即重试连接"),
                            systemImage: "bolt.horizontal.fill"
                        ) {
                            dismiss()
                            Task { await store.connect() }
                        }

                        secondaryActionButton(
                            title: tr("前往节点列表检查配置"),
                            systemImage: "list.bullet.rectangle"
                        ) {
                            dismiss()
                            onNavigateToServers()
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
        #if os(macOS)
        .frame(width: 440)
        #else
        .presentationDetents([.height(preferredDetentHeight), .medium])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        #endif
    }

    private func primaryActionButton(
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 13.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(SuperRayBrandPalette.themeBlueLight)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func secondaryActionButton(
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .medium))
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Mandatory First-Launch Service & Privacy Confirmation Modal

struct FirstLaunchToolDisclaimerOverlay: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var isMandatoryGate: Bool = true
    @State private var didDeclineOnIOS: Bool = false

    private var accentIconTint: Color {
        colorScheme == .dark ? SuperRayBrandPalette.themeBlueDark : SuperRayBrandPalette.themeBlueLight
    }

    var body: some View {
        let _ = store.preferences.language
        let _ = store.systemLocaleRevision

        ZStack {
            backdropView

            GeometryReader { geo in
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        if didDeclineOnIOS && isMandatoryGate {
                            declinedLockedCard
                                .transition(.scale(scale: 0.96).combined(with: .opacity))
                        } else {
                            statementModalCard
                                .transition(.scale(scale: 0.98).combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var backdropView: some View {
        if isMandatoryGate {
            ZStack {
                (colorScheme == .dark
                    ? Color(red: 0.043, green: 0.049, blue: 0.072)
                    : Color(red: 0.955, green: 0.965, blue: 0.984))
                    .ignoresSafeArea()

                GeometryReader { geo in
                    ZStack {
                        Circle()
                            .fill(
                                SuperRayBrandPalette.themeBlueLight
                                    .opacity(colorScheme == .dark ? 0.14 : 0.085)
                            )
                            .frame(width: 340, height: 340)
                            .blur(radius: 84)
                            .position(x: geo.size.width * 0.34, y: geo.size.height * 0.28)

                        Circle()
                            .fill(
                                SuperRayBrandPalette.geminiIndigo
                                    .opacity(colorScheme == .dark ? 0.11 : 0.065)
                            )
                            .frame(width: 300, height: 300)
                            .blur(radius: 82)
                            .position(x: geo.size.width * 0.70, y: geo.size.height * 0.72)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        } else {
            Color.black.opacity(colorScheme == .dark ? 0.58 : 0.32)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.18)) {
                        store.showingToolDisclaimerModal = false
                    }
                }
        }
    }

    private var statementModalCard: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 20) {
                // Top Brand Logo & Clean Editorial Title (Official vector logo, zero plain "SuperRay" text)
                VStack(spacing: 13) {
                    SuperRayWordmarkView(status: .disconnected, height: 29)
                        .padding(.top, 2)

                    VStack(spacing: 4.5) {
                        Text(tr("服务说明与使用须知"))
                            .font(.system(size: 19.5, weight: .bold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(
                            isMandatoryGate
                                ? tr("首次使用前，请阅读并确认以下事项")
                                : tr("客户端定位与数据隐私说明")
                        )
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)

                // Concise, Human-Written 3-Point Statement Well
                VStack(spacing: 0) {
                    statementItemRow(
                        icon: "bolt.horizontal.fill",
                        title: tr("客户端连接工具"),
                        detail: tr("提供本地网络连接与协议分流管理能力，本身不提供任何节点、线路或数据中转服务。")
                    )

                    insetRowDivider

                    statementItemRow(
                        icon: "network",
                        title: tr("传输来源与责任"),
                        detail: tr("连接所需的服务器及传输过程均由您自行配置或向第三方获取。我们不对外部线路与 IP 提供可用性保障，相关网络行为由您自行负责。")
                    )

                    insetRowDivider

                    statementItemRow(
                        icon: "lock.shield",
                        title: tr("本地运行与数据隐私"),
                        detail: tr("软件在设备本地运行，不介入您的传输内容，不收集、不存储，也绝不买卖或交易任何用户数据。")
                    )
                }
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.042)
                                : Color(red: 0.940, green: 0.953, blue: 0.980).opacity(0.72)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark
                                        ? Color.white.opacity(0.075)
                                        : Color.black.opacity(0.045),
                                    lineWidth: 0.65
                                )
                        }
                )

                // Bottom Mandatory Choice Bar or Review Close Button
                if isMandatoryGate {
                    HStack(spacing: 11) {
                        Button {
                            #if os(macOS)
                            NSApplication.shared.terminate(nil)
                            #else
                            HapticsManager.playLightTap()
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                                didDeclineOnIOS = true
                            }
                            #endif
                        } label: {
                            Text(declineButtonTitle)
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.80))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(
                                            colorScheme == .dark
                                                ? Color.white.opacity(0.075)
                                                : Color(red: 0.934, green: 0.945, blue: 0.968)
                                        )
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(
                                                    colorScheme == .dark
                                                        ? Color.white.opacity(0.10)
                                                        : Color.black.opacity(0.055),
                                                    lineWidth: 0.7
                                                )
                                        }
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.88)) {
                                store.confirmFirstLaunchDisclaimer()
                            }
                        } label: {
                            Text(tr("同意并进入"))
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(primaryBlueButtonBackground)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            store.showingToolDisclaimerModal = false
                        }
                    } label: {
                        Text(tr("我知道了"))
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 45)
                            .background(primaryBlueButtonBackground)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 22)

            if !isMandatoryGate {
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        store.showingToolDisclaimerModal = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 29, height: 29)
                        .background(
                            Circle()
                                .fill(
                                    colorScheme == .dark
                                        ? Color.white.opacity(0.08)
                                        : Color.black.opacity(0.05)
                                )
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.top, 16)
                .padding(.trailing, 16)
            }
        }
        .frame(maxWidth: 424)
        .background(glassModalCardSurface)
        .padding(.horizontal, 20)
        #if os(macOS)
        .padding(.top, isMandatoryGate ? 18 : 0)
        #endif
    }

    private var declinedLockedCard: some View {
        VStack(spacing: 18) {
            SuperRayWordmarkView(status: .disconnected, height: 28)
                .padding(.top, 2)

            VStack(spacing: 7) {
                Text(tr("需确认后方可使用"))
                    .font(.system(size: 18.5, weight: .bold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)

                Text(tr("请先阅读并同意服务说明与使用须知，确认后即可进入应用。如暂不同意，您可随时关闭本应用。"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }

            Button {
                HapticsManager.playLightTap()
                withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                    didDeclineOnIOS = false
                }
            } label: {
                Text(tr("返回查看须知"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 45)
                    .background(primaryBlueButtonBackground)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .padding(.bottom, 22)
        .frame(maxWidth: 386)
        .background(glassModalCardSurface)
        .padding(.horizontal, 22)
    }

    private var declineButtonTitle: String {
        #if os(macOS)
        return tr("不同意并退出")
        #else
        return tr("不同意")
        #endif
    }

    private var insetRowDivider: some View {
        Rectangle()
            .fill(
                colorScheme == .dark
                    ? Color.white.opacity(0.075)
                    : Color.black.opacity(0.055)
            )
            .frame(height: 0.55)
            .padding(.leading, 58)
    }

    private func statementItemRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accentIconTint.opacity(colorScheme == .dark ? 0.15 : 0.10))
                    .frame(width: 32, height: 32)

                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(accentIconTint)
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2.6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13.5)
    }

    private var primaryBlueButtonBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.08, green: 0.49, blue: 0.98),
                        SuperRayBrandPalette.themeBlueLight,
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.26), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            }
            .shadow(
                color: SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.28 : 0.20),
                radius: 10,
                x: 0,
                y: 4
            )
    }

    private var glassModalCardSurface: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [
                            Color(red: 0.118, green: 0.128, blue: 0.164).opacity(0.96),
                            Color(red: 0.084, green: 0.091, blue: 0.118).opacity(0.98),
                        ]
                        : [
                            Color.white.opacity(0.97),
                            Color(red: 0.968, green: 0.977, blue: 0.994).opacity(0.99),
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [
                                accentIconTint.opacity(colorScheme == .dark ? 0.085 : 0.055),
                                Color.clear,
                            ],
                            center: .top,
                            startRadius: 8,
                            endRadius: 220
                        )
                    )
                    .allowsHitTesting(false)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.20 : 0.98),
                                Color.primary.opacity(0.065),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.48 : 0.11),
                radius: 32,
                x: 0,
                y: 14
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.04),
                radius: 6,
                x: 0,
                y: 2
            )
    }
}

// MARK: - Pinpoint Connection & Request Failure Diagnostic Sheet

struct ConnectionFaultDiagnosisSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let report: ConnectionFaultReport
    var onNavigateToServers: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("连接故障诊断"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 15) {
                    ZStack {
                        Circle()
                            .fill(SuperRayBrandPalette.failureCrimson.opacity(colorScheme == .dark ? 0.22 : 0.12))
                            .frame(width: 58, height: 58)
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.failureCrimson)
                    }
                    .padding(.top, 4)

                    VStack(spacing: 6) {
                        Text(report.title)
                            .font(.system(size: 18.5, weight: .bold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)

                        Text("\(report.nodeName) · \(report.endpointText)")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    }

                    if !report.stages.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(report.stages.enumerated()), id: \.element.id) { idx, stage in
                                if idx > 0 {
                                    SurfaceDivider(leadingInset: 28)
                                }
                                HStack(spacing: 9) {
                                    Image(systemName: stageIcon(for: stage.state))
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(stageColor(for: stage.state))
                                        .frame(width: 18)

                                    Text(stage.label)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.primary)

                                    Spacer(minLength: 6)

                                    Text(stage.detail)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(stage.state == .failed ? SuperRayBrandPalette.failureCrimson : .secondary)
                                        .lineLimit(1)
                                }
                                .padding(.vertical, 9)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                }
                        )
                    }

                    Text(report.detailMessage)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineSpacing(2.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)

                    VStack(spacing: 9) {
                        if let nid = report.nodeID, store.nodes.contains(where: { $0.id == nid }) {
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                    store.openEditorForNodeID(nid)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "square.and.pencil")
                                        .font(.system(size: 13.5, weight: .semibold))
                                    Text(tr("检查并修改该节点参数"))
                                        .font(.system(size: 14.5, weight: .semibold))
                                }
                                .foregroundStyle(Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 9) {
                            Button {
                                dismiss()
                                onNavigateToServers()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .font(.system(size: 12.5, weight: .medium))
                                    Text(tr("切换其他节点"))
                                        .font(.system(size: 13.5, weight: .medium))
                                }
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                )
                            }
                            .buttonStyle(.plain)

                            if let nid = report.nodeID, let node = store.nodes.first(where: { $0.id == nid }) {
                                Button {
                                    dismiss()
                                    store.pingNodes([node], announceSingleResult: true)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 12.5, weight: .medium))
                                        Text(tr("重新检测"))
                                            .font(.system(size: 13.5, weight: .medium))
                                    }
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(AppTheme.subtleFill(for: colorScheme))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
        #if os(macOS)
        .frame(width: 450, height: 500)
        #else
        .presentationDetents([.height(515), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        #endif
    }

    private func stageIcon(for state: ConnectionFaultReport.CheckStageState) -> String {
        switch state {
        case .passed: return "checkmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        case .skipped: return "minus.circle"
        }
    }

    private func stageColor(for state: ConnectionFaultReport.CheckStageState) -> Color {
        switch state {
        case .passed: return Color.green
        case .failed: return SuperRayBrandPalette.failureCrimson
        case .skipped: return Color.secondary.opacity(0.45)
        }
    }
}
