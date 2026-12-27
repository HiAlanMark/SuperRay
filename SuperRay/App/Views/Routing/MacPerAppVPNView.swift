#if os(macOS)
import AppKit
import SwiftUI

// MARK: - Inline Summary Card on macOS Routing Tab

struct MacPerAppRoutingSummaryCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store
        let cfg = store.routing.macPerAppVPN
        let activeApps = cfg.activeApps

        SurfaceGroup(
            title: "指定应用全局 VPN",
            trailingHeaderText: activeApps.isEmpty ? nil : trFormat("已启用 %d 个应用", activeApps.count),
            footer: cfg.policy.detail
        ) {
            SurfaceToggleRow(
                title: "为指定应用单独开启全局 VPN",
                systemImage: "app.badge.checkmark",
                subtitle: "开启后无需切换整机模式，可专门指定若干 Mac 应用独享全局 VPN 连接",
                isOn: $bindableStore.routing.macPerAppVPN.isEnabled
            )

            if cfg.isEnabled || !cfg.selectedApps.isEmpty {
                SurfaceDivider(leadingInset: 0)

                HStack(spacing: 4) {
                    ForEach(MacPerAppVPNPolicy.allCases) { pol in
                        let isSelected = cfg.policy == pol
                        Button {
                            store.routing.macPerAppVPN.policy = pol
                            store.savePersistedState()
                        } label: {
                            Text(pol.title)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                            }
                                            .shadow(
                                                color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.05),
                                                radius: 3,
                                                x: 0,
                                                y: 1
                                            )
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                }
                .padding(.vertical, 9)
            }

            if !cfg.selectedApps.isEmpty {
                SurfaceDivider(leadingInset: 0)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(cfg.selectedApps) { app in
                            HStack(spacing: 6) {
                                Image(nsImage: MacApplicationCatalogService.shared.appIcon(for: app.bundlePath))
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 20, height: 20)

                                Text(app.displayName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(app.isEnabled ? .primary : .tertiary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .opacity(app.isEnabled ? 1.0 : 0.55)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }

            SurfaceDivider(leadingInset: 0)

            SurfaceNavigationRow(
                title: cfg.selectedApps.isEmpty ? "选择需要开启全局 VPN 的应用" : "管理已选应用列表",
                systemImage: "square.grid.2x2",
                subtitle: "支持从本机已安装或正在运行的 Mac 软件中多选添加",
                value: cfg.selectedApps.isEmpty ? tr("选择应用") : trFormat("%d 个", cfg.selectedApps.count)
            ) {
                MacPerAppVPNManagementSubview()
            }
        }
    }
}

// MARK: - Full Management Subpage for macOS Per-App Global VPN

struct MacPerAppVPNManagementSubview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showingAppPickerSheet = false
    private let telemetry = MacPerAppRuntimeTelemetry.shared

    var body: some View {
        @Bindable var bindableStore = store
        let cfg = store.routing.macPerAppVPN

        CenteredPageScroll {
            SurfaceGroup(
                title: "应用级全局 VPN 策略",
                footer: cfg.policy.detail
            ) {
                SurfaceToggleRow(
                    title: "启用指定应用全局 VPN",
                    systemImage: "app.badge.checkmark",
                    subtitle: telemetry.isRouterRunning && cfg.isEffectivelyActive
                        ? tr("进程级应用分流已激活生效")
                        : tr("自动识别各应用及子进程的网络连接并独立分流"),
                    isOn: $bindableStore.routing.macPerAppVPN.isEnabled
                )

                SurfaceDivider(leadingInset: 0)

                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("应用分流方式"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)

                    GlassSegmentedBar(
                        items: MacPerAppVPNPolicy.allCases.map { p in
                            .init(value: p, title: p.title)
                        },
                        selection: $bindableStore.routing.macPerAppVPN.policy,
                        expandsToFillWidth: true,
                        verticalItemPadding: 7,
                        fontSize: 13
                    )
                }
                .padding(.vertical, 10)
            }

            SurfaceGroup(title: "添加 Mac 应用程序") {
                Button {
                    showingAppPickerSheet = true
                } label: {
                    HStack(spacing: 12) {
                        TonalIconWell(systemImage: "plus.app", active: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("从本机应用列表中多选添加"))
                                .font(AppTheme.rowTitleMediumFont)
                                .foregroundStyle(.primary)
                            Text(tr("自动扫描正在运行与应用程序文件夹中的所有软件"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                SurfaceDivider()

                Button {
                    if let picked = MacApplicationCatalogService.shared.pickAppWithOpenPanel() {
                        upsertTargetApp(picked)
                    }
                } label: {
                    HStack(spacing: 12) {
                        TonalIconWell(systemImage: "folder")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("从访达手动浏览选择 (.app)…"))
                                .font(AppTheme.rowTitleMediumFont)
                                .foregroundStyle(.primary)
                            Text(tr("适用于安装在自定义目录或外置磁盘的应用程序"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if !cfg.selectedApps.isEmpty {
                SurfaceGroup(
                    title: "已配置的应用",
                    trailingHeaderText: trFormat("启用 %d / %d", cfg.activeApps.count, cfg.selectedApps.count),
                    footer: "自动包含所选软件内置的网络扩展与辅助子进程（如浏览器渲染/网络进程），无需逐一手动添加辅助程序。"
                ) {
                    ForEach(Array($bindableStore.routing.macPerAppVPN.selectedApps.enumerated()), id: \.element.id) { idx, $app in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 50)
                        }
                        configuredAppRow(app: $app)
                    }
                }
            }
        }
        .subpageHeader(tr("指定应用全局 VPN")) {
            Button {
                showingAppPickerSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                    Text(tr("添加应用"))
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight))
            }
            .buttonStyle(.plain)
        }
        .onChange(of: store.routing.macPerAppVPN) { _, _ in
            store.savePersistedState()
        }
        .sheet(isPresented: $showingAppPickerSheet) {
            MacApplicationMultiPickerSheet(
                existingApps: store.routing.macPerAppVPN.selectedApps
            ) { updatedApps in
                store.routing.macPerAppVPN.selectedApps = updatedApps
                if !updatedApps.isEmpty && !store.routing.macPerAppVPN.isEnabled {
                    store.routing.macPerAppVPN.isEnabled = true
                }
                store.savePersistedState()
            }
        }
    }

    private func configuredAppRow(app: Binding<MacTargetAppItem>) -> some View {
        let item = app.wrappedValue
        let isRunning = MacApplicationCatalogService.shared.isAppCurrentlyRunning(item)
        let stat = telemetry.perAppStats[item.id]

        return HStack(spacing: 12) {
            Image(nsImage: MacApplicationCatalogService.shared.appIcon(for: item.bundlePath))
                .resizable()
                .interpolation(.high)
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(item.displayName)
                        .font(AppTheme.rowTitleMediumFont)
                        .foregroundStyle(item.isEnabled ? .primary : .tertiary)
                        .lineLimit(1)

                    if isRunning {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 5.5, height: 5.5)
                            Text(tr("运行中"))
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    }
                }

                if let stat, stat.totalConnections > 0 {
                    let modeTag = store.routing.macPerAppVPN.policy == .onlySelectedAppsGlobalVPN
                        ? tr("全局 VPN")
                        : tr("本地直连")
                    Text(
                        trFormat(
                            "%@ · %d 次连接 · %@",
                            modeTag,
                            stat.totalConnections,
                            TrafficFormatter.formatBytes(stat.transferredBytes)
                        )
                    )
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    .lineLimit(1)
                } else {
                    Text(item.bundleIdentifier.isEmpty ? item.bundlePath : item.bundleIdentifier)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if !isRunning && FileManager.default.fileExists(atPath: item.bundlePath) {
                Button {
                    MacApplicationCatalogService.shared.launchApp(item)
                } label: {
                    Text(tr("启动"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }

            Toggle("", isOn: app.isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)

            Button(role: .destructive) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    store.routing.macPerAppVPN.selectedApps.removeAll { $0.id == item.id }
                    store.savePersistedState()
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.85))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
    }

    private func upsertTargetApp(_ item: MacTargetAppItem) {
        if !store.routing.macPerAppVPN.selectedApps.contains(where: { $0.id == item.id }) {
            store.routing.macPerAppVPN.selectedApps.insert(item, at: 0)
        }
        if !store.routing.macPerAppVPN.isEnabled {
            store.routing.macPerAppVPN.isEnabled = true
        }
        store.savePersistedState()
    }
}

// MARK: - Multi-Select macOS Application Picker Sheet

struct MacApplicationMultiPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let existingApps: [MacTargetAppItem]
    let onSave: ([MacTargetAppItem]) -> Void

    private enum AppFilterScope: String, CaseIterable, Identifiable {
        case all
        case runningOnly

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return tr("全部应用")
            case .runningOnly: return tr("正在运行")
            }
        }
    }

    @State private var discoveredApps: [MacInstalledAppDescriptor] = []
    @State private var isLoading = true
    @State private var searchText = ""
    @State private var filterScope: AppFilterScope = .all
    @State private var selectedMap: [String: MacTargetAppItem] = [:]

    init(
        existingApps: [MacTargetAppItem],
        onSave: @escaping ([MacTargetAppItem]) -> Void
    ) {
        self.existingApps = existingApps
        self.onSave = onSave
        var initial: [String: MacTargetAppItem] = [:]
        for item in existingApps {
            initial[item.id] = item
        }
        _selectedMap = State(initialValue: initial)
    }

    private var filteredApps: [MacInstalledAppDescriptor] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return discoveredApps.filter { app in
            if filterScope == .runningOnly && !app.isRunning && selectedMap[app.id] == nil {
                return false
            }
            guard !q.isEmpty else { return true }
            return app.displayName.lowercased().contains(q)
                || app.bundleIdentifier.lowercased().contains(q)
                || app.bundlePath.lowercased().contains(q)
        }
    }

    var body: some View {
        AdaptiveModalSheet(
            title: tr("选择 Mac 应用程序"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: trFormat("确认 (%d)", selectedMap.count),
            onConfirm: {
                // Preserve existing ordering & enabled flags, appending newly selected apps cleanly
                var ordered: [MacTargetAppItem] = []
                for old in existingApps {
                    if let kept = selectedMap[old.id] {
                        ordered.append(kept)
                    }
                }
                for (_, item) in selectedMap where !ordered.contains(where: { $0.id == item.id }) {
                    ordered.append(item)
                }
                onSave(ordered)
                dismiss()
            }
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField(tr("搜索应用名称或 Bundle ID"), text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5))
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )

                    GlassSegmentedBar(
                        items: AppFilterScope.allCases.map { s in
                            .init(value: s, title: s.title)
                        },
                        selection: $filterScope,
                        expandsToFillWidth: false,
                        verticalItemPadding: 6,
                        fontSize: 12
                    )

                    Button {
                        if let manual = MacApplicationCatalogService.shared.pickAppWithOpenPanel() {
                            selectedMap[manual.id] = manual
                            if !discoveredApps.contains(where: { $0.id == manual.id }) {
                                discoveredApps.insert(
                                    MacInstalledAppDescriptor(
                                        id: manual.id,
                                        displayName: manual.displayName,
                                        bundleIdentifier: manual.bundleIdentifier,
                                        bundlePath: manual.bundlePath,
                                        isRunning: MacApplicationCatalogService.shared.isAppCurrentlyRunning(manual)
                                    ),
                                    at: 0
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 12, weight: .medium))
                            Text(tr("浏览…"))
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                if isLoading {
                    Spacer()
                    ProgressView(tr("正在扫描本机已安装应用…"))
                        .font(.system(size: 13))
                    Spacer()
                } else {
                    CenteredPageScroll(topPadding: 4, bottomPadding: 20) {
                        SurfaceGroup(
                            title: filterScope == .runningOnly ? "正在运行的应用" : "本机应用程序",
                            trailingHeaderText: trFormat("共 %d 个", filteredApps.count)
                        ) {
                            if filteredApps.isEmpty {
                                Text(tr("未找到匹配的应用程序"))
                                    .font(AppTheme.secondaryValueFont)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 24)
                            } else {
                                ForEach(Array(filteredApps.enumerated()), id: \.element.id) { index, app in
                                    if index > 0 {
                                        SurfaceDivider(leadingInset: 50)
                                    }
                                    let isChecked = selectedMap[app.id] != nil
                                    Button {
                                        if isChecked {
                                            selectedMap.removeValue(forKey: app.id)
                                        } else {
                                            selectedMap[app.id] = app.toTargetItem(isEnabled: true)
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(nsImage: MacApplicationCatalogService.shared.appIcon(for: app.bundlePath))
                                                .resizable()
                                                .interpolation(.high)
                                                .frame(width: 32, height: 32)

                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(app.displayName)
                                                        .font(isChecked ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)

                                                    if app.isRunning {
                                                        Circle()
                                                            .fill(Color.green)
                                                            .frame(width: 6, height: 6)
                                                    }
                                                }

                                                Text(app.bundleIdentifier.isEmpty ? app.bundlePath : app.bundleIdentifier)
                                                    .font(.system(size: 11.5, design: .monospaced))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }

                                            Spacer(minLength: 8)

                                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 19))
                                                .foregroundStyle(
                                                    isChecked
                                                        ? SuperRayBrandPalette.themeBlueLight
                                                        : Color.secondary.opacity(0.32)
                                                )
                                        }
                                        .padding(.vertical, 9)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 580, idealWidth: 650, minHeight: 520, idealHeight: 640)
        .task {
            discoveredApps = await MacApplicationCatalogService.shared.discoverInstalledAndRunningApps()
            isLoading = false
        }
    }
}
#endif
