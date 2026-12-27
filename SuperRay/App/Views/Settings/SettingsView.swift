import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var backupExportDoc: SuperRayBackupFileDocument?
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var confirmClearData = false
    @State private var showingGeodataUpdater = false
    @State private var showingICloudSync = false

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            CenteredPageScroll {
                FoldableDualWingSplit(thresholdWidth: 640, creaseGutter: 24, verticalSpacing: 20) {
                    brandIdentityHeaderCard

                    AppStoreLicenseSettingsCard()

                    appearanceLanguageAndIconCard(preferences: $bindableStore.preferences)

                    trafficQuotaAndBillingCard

                    connectionAndPingCard(preferences: $bindableStore.preferences)
                } rightWing: {
                    coreAndDiagnosticsCard(preferences: $bindableStore.preferences)

                    backupAndResetCard

                    officialAboutAndSupportCard

                    complianceAndLegalDisclaimerCard
                }
            }
            .rootPageTitle("设置")
            .inlineNavigationBarIfSupported()
            .onChange(of: store.preferences) { _, _ in
                store.savePersistedState()
            }
            .fileExporter(
                isPresented: $showingExporter,
                document: backupExportDoc,
                contentType: .superRayPackage,
                defaultFilename: "SuperRay-Backup-\(Date().formatted(.iso8601.year().month().day())).superray"
            ) { result in
                switch result {
                case .success:
                    store.showBanner(tr("配置备份已导出"), tone: .success)
                case let .failure(error):
                    store.showBanner("\(tr("导出失败"))：\(error.localizedDescription)", tone: .error)
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.superRayPackage, .json, .data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case let .success(urls):
                    guard let first = urls.first else { return }
                    let secured = first.startAccessingSecurityScopedResource()
                    defer {
                        if secured { first.stopAccessingSecurityScopedResource() }
                    }
                    do {
                        let data = try Data(contentsOf: first)
                        try store.restoreBackup(from: data)
                    } catch {
                        store.showBanner("\(tr("恢复备份失败"))：\(error.localizedDescription)", tone: .error)
                    }
                case let .failure(error):
                    store.showBanner("\(tr("读取文件失败"))：\(error.localizedDescription)", tone: .error)
                }
            }
            .confirmationDialog(
                tr("抹掉所有本地配置？"),
                isPresented: $confirmClearData,
                titleVisibility: .visible
            ) {
                Button(tr("抹掉所有节点、订阅与设置"), role: .destructive) {
                    Task { await store.clearAllData() }
                }
                Button(tr("取消"), role: .cancel) {}
            } message: {
                Text(tr("此操作不可撤销，建议操作前先导出 JSON 备份。"))
            }
            .sheet(isPresented: $showingGeodataUpdater) {
                GeodataUpdateSheet()
            }
            .sheet(isPresented: $showingICloudSync) {
                ICloudSyncSheet()
            }
        }
    }

    // MARK: - Top Brand Identity Card (SuperRay Version & Update Focus)

    private var brandIdentityHeaderCard: some View {
        SurfaceGroup(contentPadding: EdgeInsets(top: 15, leading: 16, bottom: 15, trailing: 16)) {
            HStack(spacing: 12) {
                glassSquircleIconPreview(for: store.preferences.selectedIcon, size: 50)

                VStack(alignment: .leading, spacing: 6) {
                    SuperRayWordmarkView(status: .disconnected, height: 19.5)
                        .fixedSize()

                    HStack(spacing: 6) {
                        Text("v\(SuperRayConstants.appVersion)")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(AppTheme.subtleFill(for: colorScheme))
                            )

                        Text("iPhone · iPad · Mac")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                Button {
                    Task { await store.checkAppVersionUpdate(userInitiated: true) }
                } label: {
                    HStack(spacing: 4.5) {
                        if store.isCheckingAppUpdate {
                            ProgressView()
                                .controlSize(.mini)
                        } else if store.latestDetectedAppRelease != nil {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 5.5, height: 5.5)
                        }
                        Text(
                            store.latestDetectedAppRelease.map { trFormat("新版本 v%@", $0.version) }
                                ?? tr("检查更新")
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(
                        store.latestDetectedAppRelease != nil
                            ? Color.white
                            : SuperRayBrandPalette.themeBlueLight
                    )
                    .padding(.horizontal, 10.5)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(
                            store.latestDetectedAppRelease != nil
                                ? SuperRayBrandPalette.themeBlueLight
                                : SuperRayBrandPalette.themeBlueLight.opacity(0.12)
                        )
                    )
                }
                .buttonStyle(.plain)
                .disabled(store.isCheckingAppUpdate)
            }
        }
    }

    // MARK: - Language, Appearance & Official Auto / Light / Dark / Blue App Icons

    private var appearanceCardFooter: String {
        "「自动」图标随系统浅色/深色模式自动切换；也可固定锁定为浅色、深色或星蓝样式。"
    }

    private func appearanceLanguageAndIconCard(preferences: Binding<AppPreferences>) -> some View {
        SurfaceGroup(
            title: "外观与语言",
            footer: appearanceCardFooter
        ) {
            NavigationLink {
                LanguagePickerSubview()
            } label: {
                HStack(spacing: 12) {
                    AppleRowLabel(
                        title: "界面语言",
                        systemImage: "globe",
                        subtitle: "实时切换应用界面与全部国家/地区显示语言，无需重启。"
                    )
                    Spacer(minLength: 8)
                    HStack(spacing: 7) {
                        if let flagCode = store.preferences.language.flagCode {
                            RegionFlagBadge(code: flagCode, width: 21, height: 14, cornerRadius: 3)
                        }
                        Text(store.preferences.language.nativeDisplayName)
                            .font(AppTheme.secondaryValueFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider()

            HStack(spacing: 12) {
                AppleRowLabel(title: "主题外观", systemImage: "circle.lefthalf.filled")
                Spacer()
                GlassSegmentedBar(
                    items: GlassAppearanceMode.allCases.map { mode in
                        .init(value: mode, title: mode.title)
                    },
                    selection: preferences.appearanceMode,
                    expandsToFillWidth: false,
                    verticalItemPadding: 5.5,
                    fontSize: 12.5
                )
            }
            .padding(.vertical, 10)

            #if os(macOS)
            SurfaceDivider()

            SurfaceToggleRow(
                title: "显示顶部状态栏控制图标",
                systemImage: "menubar.rectangle",
                subtitle: "在 macOS 屏幕顶部菜单栏常驻快捷开关、实时网速与节点切换",
                isOn: preferences.showMenuBarExtra
            )
            #endif

            SurfaceDivider(leadingInset: 0)

            VStack(alignment: .leading, spacing: 12) {
                Text(tr("应用图标"))
                    .font(AppTheme.rowTitleFont)
                    .foregroundStyle(.primary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(SuperRayGlassIconOption.allCases) { option in
                            let isSelected = store.preferences.selectedIcon == option

                            Button {
                                Task {
                                    await store.applyAppIcon(
                                        option,
                                        isDarkAppearance: colorScheme == .dark
                                    )
                                }
                            } label: {
                                VStack(spacing: 7) {
                                    ZStack(alignment: .bottomTrailing) {
                                        glassSquircleIconPreview(for: option, size: 54)
                                            .padding(3)
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                    .strokeBorder(
                                                        isSelected ? SuperRayBrandPalette.themeBlueLight : Color.clear,
                                                        lineWidth: 1.8
                                                    )
                                            }

                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                                .background(
                                                    Circle()
                                                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                                        .padding(1)
                                                )
                                                .offset(x: 3, y: 3)
                                        }
                                    }

                                    Text(option.shortDisplayName)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(isSelected ? .primary : .secondary)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.horizontal, 2)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func glassSquircleIconPreview(for option: SuperRayGlassIconOption, size: CGFloat) -> some View {
        Image(option.previewAssetName(for: colorScheme))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08), radius: 6, x: 0, y: 2)
    }

    // MARK: - Traffic Metering, Quota Pools & Custom Billing Cycles Card

    private var trafficQuotaAndBillingCard: some View {
        let snap = store.activeTrafficSnapshotForCurrentSelection()
        let summaryVal = snap.isUnlimited
            ? "\(TrafficFormatter.formatBytes(snap.usedBytes)) · \(tr("无限"))"
            : "\(TrafficFormatter.formatBytes(snap.usedBytes)) / \(TrafficFormatter.formatBytes(snap.limitBytes))"

        return SurfaceGroup(
            title: "流量统计与套餐计费",
            footer: "支持无限流量或按月/自定义天数定额计费，可按单节点独立统计，也可将订阅包或多个节点合并算总账。"
        ) {
            SurfaceNavigationRow(
                title: "流量额度与计费周期",
                systemImage: "chart.pie.fill",
                subtitle: "\(snap.title) · \(snap.cycleDescription)",
                value: summaryVal
            ) {
                TrafficQuotaManagementSubview()
            }
        }
    }

    // MARK: - Connection & Google 204 / TCP Ping Latency

    private func connectionAndPingCard(preferences: Binding<AppPreferences>) -> some View {
        SurfaceGroup(title: "连接与测速") {
            SurfaceNavigationRow(
                title: "智能网络场景自动连接",
                systemImage: "wifi.router",
                subtitle: "按 Wi-Fi 名称、蜂窝网与有线网络自动切换指定节点、负载均衡或常驻直连",
                value: store.tunnel.automation.isEnabled ? store.tunnel.automation.strategy.localizedShortTitle : nil
            ) {
                SmartNetworkAutomationView()
            }

            SurfaceDivider()

            SurfaceToggleRow(
                title: "自动优选最低延迟节点",
                systemImage: "bolt.badge.clock",
                subtitle: "启动连接时自动切换到最快可用节点",
                isOn: preferences.autoSelectFastest
            )

            SurfaceDivider()

            SurfaceNavigationRow(
                title: "延迟测速参数",
                systemImage: "speedometer",
                subtitle: "真实连接测速或端口握手测速",
                value: store.preferences.pingProbeMode.shortTitle
            ) {
                PingPreferencesSubview()
            }
        }
    }

    // MARK: - GeoIP Database Updater & Diagnostics

    private func coreAndDiagnosticsCard(preferences: Binding<AppPreferences>) -> some View {
        SurfaceGroup(title: "网络与诊断") {
            Button {
                showingGeodataUpdater = true
            } label: {
                HStack(spacing: 12) {
                    AppleRowLabel(
                        title: "更新 GeoIP 分流库",
                        systemImage: "globe.asia.australia",
                        subtitle: "更新全球国家与地区 IP 段规则"
                    )
                    Spacer(minLength: 8)
                    Text(store.installedGeodata == nil ? tr("内置") : tr("已更新"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider()

            #if !os(macOS)
            SurfaceNavigationRow(
                title: "网络诊断工具箱",
                systemImage: "cube",
                subtitle: "分流测试、DNS 检测与端口扫描",
                value: tr("进入")
            ) {
                MobileNetworkToolboxSubpage()
            }

            SurfaceDivider()
            #endif

            SurfaceNavigationRow(
                title: "虚拟网卡与隧道参数",
                systemImage: "shield.lefthalf.filled",
                subtitle: "管理网络扩展权限、DNS 与场景自动化",
                value: store.utunPermissionSnapshot.hasNetworkExtensionEntitlement ? tr("已启用") : tr("查看")
            ) {
                TunnelSettingsView()
            }

            #if os(macOS)
            SurfaceDivider()

            SurfaceNavigationRow(
                title: "Mac 网络高级调优",
                systemImage: "slider.horizontal.2.square.on.square",
                subtitle: "本地监听端口、连接缓冲区与协议参数",
                value: ":\(store.preferences.macPro.preferredSocksPort)"
            ) {
                MacProKernelTuningView()
            }
            #endif

            SurfaceDivider()

            SurfaceNavigationRow(
                title: "运行诊断与日志",
                systemImage: "doc.text.magnifyingglass",
                subtitle: "查看运行配置与连接日志",
                value: ""
            ) {
                DiagnosticsView()
            }

            SurfaceDivider()

            SurfaceToggleRow(
                title: "记录运行日志",
                systemImage: "doc.text",
                isOn: preferences.enableRuntimeLogs
            )

            if store.preferences.enableRuntimeLogs {
                SurfaceDivider()
                HStack {
                    AppleRowLabel(title: "日志详细级别", systemImage: "line.3.horizontal.decrease")
                    Spacer()
                    Picker(tr("日志级别"), selection: preferences.logLevel) {
                        Text("Warning").tag("warning")
                        Text("Info").tag("info")
                        Text("Debug").tag("debug")
                        Text("Error").tag("error")
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)
            }
        }
    }

    // MARK: - Backup & Reset

    private var backupAndResetCard: some View {
        SurfaceGroup(title: "隐私防窥、多端同步与数据备份") {
            HStack(spacing: 12) {
                AppleRowLabel(
                    title: "节点密钥与分享防窥锁",
                    systemImage: BiometricPrivacyService.shared.biometrySymbolName,
                    subtitle: "日常连接与切换节点无感；查看节点密码、展示分享二维码或导出备份时需生物识别验证"
                )
                Spacer(minLength: 8)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { store.preferences.biometricProtectSecrets },
                        set: { wantEnabled in
                            handleBiometricLockToggle(wantEnabled)
                        }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
            }
            .padding(.vertical, 11)

            SurfaceDivider()

            Button {
                Task {
                    guard await store.authorizeSensitiveAction(
                        reason: tr("请验证身份以访问或修改 iCloud 端到端加密同步密钥")
                    ) else { return }
                    showingICloudSync = true
                }
            } label: {
                HStack(spacing: 12) {
                    AppleRowLabel(
                        title: "端到端加密 iCloud 同步",
                        systemImage: "lock.icloud",
                        subtitle: "使用 AES-256-GCM 零知识加密同步 iPhone、iPad 与 Mac 节点及分流规则"
                    )
                    Spacer(minLength: 8)
                    Text(store.icloudSync.isEnabled ? tr("已开启") : tr("未开启"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(store.icloudSync.isEnabled ? SuperRayBrandPalette.themeBlueLight : Color.secondary)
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
                Task {
                    guard await store.authorizeSensitiveAction(
                        reason: tr("请验证身份以导出完整节点与配置备份文件")
                    ) else { return }
                    do {
                        backupExportDoc = try store.makeBackupDocument()
                        showingExporter = true
                    } catch {
                        store.showBanner("\(tr("导出失败"))：\(error.localizedDescription)", tone: .error)
                    }
                }
            } label: {
                HStack {
                    AppleRowLabel(
                        title: "导出配置备份",
                        systemImage: "square.and.arrow.up",
                        subtitle: "保存全部节点、订阅与分流设置为 .superray 专属备份包"
                    )
                    Spacer()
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
                showingImporter = true
            } label: {
                HStack {
                    AppleRowLabel(
                        title: "从备份文件恢复",
                        systemImage: "square.and.arrow.down",
                        subtitle: "支持从 iCloud Drive 或本地文件导入"
                    )
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider()

            Button(role: .destructive) {
                Task {
                    guard await store.authorizeSensitiveAction(
                        reason: tr("请验证身份以抹掉全部本地节点与配置数据"),
                        bypassGraceWindow: true
                    ) else { return }
                    confirmClearData = true
                }
            } label: {
                HStack {
                    AppleRowLabel(
                        title: "抹掉所有本地配置",
                        systemImage: "trash",
                        destructive: true
                    )
                    Spacer()
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func handleBiometricLockToggle(_ wantEnabled: Bool) {
        if wantEnabled {
            guard BiometricPrivacyService.shared.canEvaluateOwnerAuthentication() else {
                store.showBanner(
                    tr("当前设备尚未设置面容 ID、触控 ID 或系统锁屏密码，请先在系统设置中开启"),
                    tone: .info
                )
                return
            }
            Task {
                let verified = await BiometricPrivacyService.shared.authenticate(
                    reason: tr("请验证身份以开启节点密钥与分享防窥锁"),
                    bypassGraceWindow: true
                )
                if verified {
                    store.preferences.biometricProtectSecrets = true
                    store.savePersistedState()
                    store.showBanner(tr("已开启节点密钥与分享防窥锁"), tone: .success)
                }
            }
        } else {
            Task {
                let verified = await BiometricPrivacyService.shared.authenticate(
                    reason: tr("请验证身份以关闭节点密钥与分享防窥锁"),
                    bypassGraceWindow: true
                )
                if verified {
                    store.preferences.biometricProtectSecrets = false
                    BiometricPrivacyService.shared.invalidateGraceSession()
                    store.savePersistedState()
                    store.showBanner(tr("已关闭节点密钥与分享防窥锁"), tone: .info)
                } else {
                    store.showBanner(tr("未通过身份验证，防窥锁保持开启"), tone: .info)
                }
            }
        }
    }

    // MARK: - Official Version, Website, Operating Company & Support Contact

    private var officialAboutAndSupportCard: some View {
        SurfaceGroup(title: "关于 SuperRay") {
            Button {
                Task { await store.checkAppVersionUpdate(userInitiated: true) }
            } label: {
                HStack(spacing: 12) {
                    AppleRowLabel(
                        title: "软件版本与更新",
                        systemImage: "arrow.down.circle",
                        subtitle: store.preferences.neverRemindAppUpdates
                            ? tr("已关闭自动更新提示，点击可手动检查新版本")
                            : trFormat("当前版本 SuperRay %@", SuperRayConstants.appVersion)
                    )
                    Spacer(minLength: 8)
                    if store.isCheckingAppUpdate {
                        ProgressView()
                            .controlSize(.small)
                    } else if let rel = store.latestDetectedAppRelease {
                        Text("v\(rel.version)")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    } else {
                        Text("v\(SuperRayConstants.appVersion)")
                            .font(AppTheme.secondaryValueFont.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if store.preferences.neverRemindAppUpdates || !store.preferences.skippedAppVersion.isEmpty {
                SurfaceDivider()

                Button {
                    store.reenableAutomaticAppUpdatePrompts()
                } label: {
                    HStack(spacing: 12) {
                        AppleRowLabel(
                            title: "开启新版本自动提醒",
                            systemImage: "bell",
                            subtitle: store.preferences.neverRemindAppUpdates
                                ? "当前已设为永不自动提示更新"
                                : trFormat("当前已跳过 v%@ 版本提示", store.preferences.skippedAppVersion)
                        )
                        Spacer(minLength: 8)
                        Text(tr("恢复提醒"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .padding(.vertical, 10.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            SurfaceDivider()

            Link(destination: URL(string: "https://superray.net")!) {
                HStack {
                    AppleRowLabel(
                        title: "官方网站",
                        systemImage: "safari",
                        subtitle: "https://superray.net"
                    )
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider()

            Link(destination: URL(string: "mailto:service@superray.net")!) {
                HStack {
                    AppleRowLabel(
                        title: "用户反馈邮箱",
                        systemImage: "envelope",
                        subtitle: "service@superray.net"
                    )
                    Spacer()
                    Button {
                        PlatformClipboard.setString("service@superray.net")
                        store.showBanner(tr("已复制反馈邮箱地址"), tone: .success)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(6)
                    }
                    .buttonStyle(.plain)

                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            SurfaceDivider()

            HStack {
                AppleRowLabel(
                    title: "技术提供方",
                    systemImage: "building.2"
                )
                Spacer(minLength: 8)
                Text("Dcom Group Limited")
                    .font(AppTheme.secondaryValueFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.vertical, 11)

            SurfaceDivider()

            HStack(spacing: 10) {
                Text(tr("本软件在部分协议实现中使用了开源组件"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Spacer(minLength: 8)

                Button {
                    store.showingOpenSourceComponentsSheet = true
                } label: {
                    Text(tr("开源说明"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 10)
        }
    }

    // MARK: - Mandatory Legal, Local-Only Privacy & Tool Service Fee Compliance Statement

    private var complianceAndLegalDisclaimerCard: some View {
        SurfaceGroup(
            title: "服务说明与使用须知",
            contentPadding: EdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16)
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 14.5))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    Text(tr("客户端定位与数据隐私说明"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Text(tr("本软件仅提供网络连接与协议分流管理能力，不提供任何节点、线路或数据中转服务。连接所需的服务器与传输过程均由您自行配置或向第三方获取，我们不对外部线路与 IP 提供可用性保障。软件在本地运行，不收集、不存储，也绝不买卖或交易任何用户数据。"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    store.showingToolDisclaimerModal = true
                } label: {
                    Text(tr("查看使用须知弹窗"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Live In-App Multi-Language Picker Subpage

private struct LanguagePickerSubview: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        CenteredPageScroll {
            SurfaceGroup(
                title: "语言与地区",
                footer: "实时切换应用界面与全部国家/地区显示语言，无需重启。"
            ) {
                ForEach(Array(AppLanguage.allCases.enumerated()), id: \.element.id) { index, lang in
                    if index > 0 {
                        SurfaceDivider(leadingInset: 44)
                    }
                    let isSelected = store.preferences.language == lang

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            store.setLanguage(lang)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            if let code = lang.flagCode {
                                RegionFlagBadge(code: code, width: 30, height: 20, cornerRadius: 4.5)
                            } else {
                                TonalIconWell(systemImage: "globe", active: isSelected)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(lang.nativeDisplayName)
                                    .font(isSelected ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                                    .foregroundStyle(.primary)

                                if let sub = lang.localizedSubtitleInActiveLanguage {
                                    Text(sub)
                                        .font(AppTheme.metaFont)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer(minLength: 8)

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            }
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .subpageHeader(tr("界面语言"))
    }
}

// MARK: - Google URL Test + TCP Ping Preferences Subpage

private struct PingPreferencesSubview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            SurfaceGroup(title: "测速模式") {
                ForEach(Array(PingProbeMode.allCases.enumerated()), id: \.element.id) { idx, mode in
                    if idx > 0 {
                        SurfaceDivider(leadingInset: 0)
                    }
                    let selected = store.preferences.pingProbeMode == mode
                    Button {
                        store.preferences.pingProbeMode = mode
                        store.savePersistedState()
                    } label: {
                        HStack {
                            Text(mode.title)
                                .font(selected ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                                .foregroundStyle(.primary)
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            }
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            SurfaceGroup(title: "URL 探测地址与参数") {
                SurfaceInputRow(
                    title: "探测 URL",
                    placeholder: LatencyProbeService.defaultGoogleURLTestAddress,
                    text: $bindableStore.preferences.pingURL,
                    monospaced: true,
                    keyboard: .url
                )

                SurfaceDivider(leadingInset: 0)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(LatencyProbeService.urlPresets, id: \.url) { preset in
                            let isCurrent = store.preferences.pingURL == preset.url
                            Button {
                                store.preferences.pingURL = preset.url
                                store.savePersistedState()
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 12, weight: isCurrent ? .semibold : .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(
                                        Capsule().fill(
                                            isCurrent
                                                ? SuperRayBrandPalette.themeBlueLight.opacity(0.15)
                                                : AppTheme.subtleFill(for: colorScheme)
                                        )
                                    )
                                    .foregroundStyle(isCurrent ? SuperRayBrandPalette.themeBlueLight : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 9)
                }

                SurfaceDivider(leadingInset: 0)

                HStack {
                    Text(tr("超时上限"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    AdaptiveStepperRowControl(
                        displayValue: trFormat("%lld 秒", store.preferences.pingTimeoutSeconds),
                        value: $bindableStore.preferences.pingTimeoutSeconds,
                        range: 3...15
                    )
                }
                .padding(.vertical, 9)
            }
        }
        .subpageHeader(tr("延迟测速参数"))
        .onChange(of: store.preferences) { _, _ in
            store.savePersistedState()
        }
    }
}
