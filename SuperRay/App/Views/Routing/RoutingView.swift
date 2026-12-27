import SwiftUI

struct RoutingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    private struct RegionPickerPresentation: Identifiable {
        let id = UUID()
        let replacingCode: String?
    }

    @State private var pickerPresentation: RegionPickerPresentation?
    @State private var showingAddRuleSheet = false
    @State private var editingCustomRule: CustomRouteRule?

    private var selectedRegions: [String] {
        store.routing.normalizedRegions
    }

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            CenteredPageScroll {
                if store.hasPendingRoutingChanges {
                    pendingReloadBanner
                }

                FoldableDualWingSplit(thresholdWidth: 640, creaseGutter: 24, verticalSpacing: 20) {
                    modeSegmentedSection

                    if store.routing.mode != .directAll {
                        tunnelWorkModeSection
                    }

                    if store.routing.mode == .smart {
                        regionsSection
                    } else if store.routing.mode == .customRules {
                        InlineCustomRulesSection(
                            routing: $bindableStore.routing,
                            onAdd: { showingAddRuleSheet = true },
                            onEdit: { editingCustomRule = $0 }
                        )
                    }
                } rightWing: {
                    #if os(macOS)
                    MacPerAppRoutingSummaryCard()
                    #endif

                    preferencesAndAdvancedSection(routing: $bindableStore.routing)
                }
            }
            .rootPageTitle("分流")
            .inlineNavigationBarIfSupported()
            .onChange(of: store.routing) { _, _ in
                store.savePersistedState()
            }
            .onChange(of: store.tunnel.workMode) { _, _ in
                store.savePersistedState()
            }
            .task {
                await store.refreshDetectedPublicIP()
            }
            .sheet(item: $pickerPresentation) { presentation in
                RegionMultiPickerSheet(
                    initialCodes: selectedRegions,
                    policy: store.routing.regionPolicy,
                    replacingCode: presentation.replacingCode
                ) { updatedCodes in
                    store.routing.selectedRegionCodes = GeoIPRegionCatalog.normalizeCodes(updatedCodes)
                    store.savePersistedState()
                }
            }
            .sheet(isPresented: $showingAddRuleSheet) {
                CustomRuleEditorSheet { createdRule in
                    store.routing.customRules.insert(createdRule, at: 0)
                    store.savePersistedState()
                }
            }
            .sheet(item: $editingCustomRule) { ruleToEdit in
                CustomRuleEditorSheet(existingRule: ruleToEdit) { updatedRule in
                    if let idx = store.routing.customRules.firstIndex(where: { $0.id == updatedRule.id }) {
                        store.routing.customRules[idx] = updatedRule
                        store.savePersistedState()
                    }
                }
            }
        }
    }

    // MARK: - Live Apply Banner (Only visible when VPN is connected and rules changed)

    private var pendingReloadBanner: some View {
        HStack(spacing: 12) {
            TonalIconWell(systemImage: "arrow.triangle.2.circlepath", active: true)

            VStack(alignment: .leading, spacing: 2) {
                Text(tr("分流规则已更新"))
                    .font(AppTheme.rowTitleMediumFont)
                Text(tr("点击应用即可刷新当前连接"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                Task { await store.reapplyRoutingChanges() }
            } label: {
                Text(tr("应用"))
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.primary))
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.24), lineWidth: 1)
                }
        }
    }

    // MARK: - Section 1: Minimalist Concentric Mode Switcher

    private var modeSegmentedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(RoutingMode.allCases) { mode in
                    let isSelected = store.routing.mode == mode
                    Button {
                        store.routing.mode = mode
                        store.savePersistedState()
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                        }
                                        .shadow(
                                            color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06),
                                            radius: 5,
                                            x: 0,
                                            y: 1.5
                                        )
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            }

            Text(store.routing.mode.subtitle)
                .font(AppTheme.metaFont)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
        }
    }

    // MARK: - VPN Mode vs System Proxy Mode Switcher

    private var tunnelWorkModeFooter: String {
        #if os(macOS)
        if store.tunnel.workMode == .vpnTUN {
            return store.utunPermissionSnapshot.hasNetworkExtensionEntitlement
                ? "通过系统虚拟网卡接管全局 TCP / UDP 与终端命令行网络流量"
                : "当前环境未启用系统虚拟网卡扩展，连接时将自动切换为系统代理模式以保障网络畅通"
        }
        return store.preferences.macConfigureSystemProxy
            ? "自动配置 macOS 系统 HTTP / HTTPS / SOCKS5 代理，浏览器与桌面应用连接后即刻生效，退出或断开时自动恢复"
            : "仅在本地监听 127.0.0.1:10809 (SOCKS5) 与 10810 (HTTP)，不改动系统网络设置，适合终端与开发工具按需调用"
        #else
        return store.tunnel.workMode.localizedSubtitle
        #endif
    }

    private var tunnelWorkModeSection: some View {
        SurfaceGroup(
            title: "运行模式",
            footer: tunnelWorkModeFooter
        ) {
            #if os(macOS)
            HStack(spacing: 4) {
                macProxyModeSegmentButton(
                    title: tr("虚拟网卡 (utun)"),
                    icon: "shield.lefthalf.filled",
                    isSelected: store.tunnel.workMode == .vpnTUN
                ) {
                    store.tunnel.workMode = .vpnTUN
                    store.savePersistedState()
                }

                macProxyModeSegmentButton(
                    title: tr("系统全局代理"),
                    icon: "network",
                    isSelected: store.tunnel.workMode == .systemProxy && store.preferences.macConfigureSystemProxy
                ) {
                    store.tunnel.workMode = .systemProxy
                    store.setMacSystemProxyEnabled(true)
                    store.savePersistedState()
                }

                macProxyModeSegmentButton(
                    title: tr("仅本地端口"),
                    icon: "terminal",
                    isSelected: store.tunnel.workMode == .systemProxy && !store.preferences.macConfigureSystemProxy
                ) {
                    store.tunnel.workMode = .systemProxy
                    store.setMacSystemProxyEnabled(false)
                    store.savePersistedState()
                }
            }
            .padding(3.5)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            }
            .padding(.vertical, 8)

            if store.tunnel.workMode == .vpnTUN {
                SurfaceDivider(leadingInset: 0)
                SurfaceNavigationRow(
                    title: "虚拟网卡扩展状态与设置",
                    systemImage: "shield.lefthalf.filled.badge.checkmark",
                    value: store.utunPermissionSnapshot.hasNetworkExtensionEntitlement ? "已启用" : "查看状态"
                ) {
                    TunnelSettingsView()
                }
            }
            #else
            HStack(spacing: 4) {
                ForEach(TunnelWorkMode.allCases) { workMode in
                    let isSelected = store.tunnel.workMode == workMode
                    Button {
                        store.tunnel.workMode = workMode
                        store.savePersistedState()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: workMode == .vpnTUN ? "shield.lefthalf.filled" : "network")
                                .font(.system(size: 13, weight: .medium))
                            Text(workMode.localizedTitle)
                                .font(.system(size: 13.5, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                    }
                                    .shadow(
                                        color: Color.black.opacity(colorScheme == .dark ? 0.26 : 0.05),
                                        radius: 4,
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
            .padding(3.5)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            }
            .padding(.vertical, 8)
            #endif
        }
    }

    #if os(macOS)
    private func macProxyModeSegmentButton(
        title: String,
        icon: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8.5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                        }
                        .shadow(
                            color: Color.black.opacity(colorScheme == .dark ? 0.26 : 0.05),
                            radius: 4,
                            x: 0,
                            y: 1
                        )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    #endif

    // MARK: - Section 2: Clean Country & Region IP Routing Card

    private var regionsSection: some View {
        SurfaceGroup(
            title: "分流国家与地区",
            trailingHeaderText: selectedRegions.isEmpty ? nil : trFormat("已选 %d 个", selectedRegions.count),
            footer: store.routing.regionPolicy.detail
        ) {
            // Simple 2-option direction switcher inside card top
            policyPillBar
                .padding(.top, 10)
                .padding(.bottom, 8)

            // Automatic Current IP Recommendation (shown when detected country isn't added yet, or while detecting)
            if shouldShowDetectedIPBanner {
                SurfaceDivider(leadingInset: 0)
                detectedIPRecommendationRow
            }

            // Clean Vertical List of Selected Countries with Crisp 3:2 Flags + Modify & Delete
            if !selectedRegions.isEmpty {
                ForEach(selectedRegions, id: \.self) { code in
                    SurfaceDivider(leadingInset: 42)
                    selectedCountryRow(code)
                }
            }

            SurfaceDivider(leadingInset: 0)

            // Primary Action Row to Add Countries
            Button {
                pickerPresentation = RegionPickerPresentation(replacingCode: nil)
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(
                        systemImage: selectedRegions.isEmpty ? "globe" : "plus",
                        active: selectedRegions.isEmpty
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedRegions.isEmpty ? tr("选择国家与地区") : tr("添加更多国家与地区"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)

                        if selectedRegions.isEmpty {
                            Text(tr("支持同时选择多个国家或地区，不强制预设固定地区"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 11.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var policyPillBar: some View {
        HStack(spacing: 4) {
            ForEach(RegionIPRoutePolicy.allCases) { policy in
                let isSelected = store.routing.regionPolicy == policy
                Button {
                    store.routing.regionPolicy = policy
                    store.savePersistedState()
                } label: {
                    Text(policy.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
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
    }

    private var shouldShowDetectedIPBanner: Bool {
        if let info = store.detectedPublicIP {
            return !selectedRegions.contains(info.countryCode.uppercased())
        }
        return store.isDetectingPublicIP && selectedRegions.isEmpty
    }

    @ViewBuilder
    private var detectedIPRecommendationRow: some View {
        if let info = store.detectedPublicIP,
           let region = GeoIPRegionCatalog.item(for: info.countryCode) {
            HStack(spacing: 12) {
                RegionFlagBadge(code: region.code, width: 30, height: 20, cornerRadius: 4.5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(trFormat("建议选择：%@", region.localizedName))
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(.primary)

                    Text(info.city.map { trFormat("当前网络位于%@ (%@)", $0, info.ip) } ?? trFormat("当前 IP: %@", info.ip))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button {
                    addRegion(region.code)
                } label: {
                    Text(selectedRegions.isEmpty ? tr("采用建议") : tr("添加"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 10.5)
        } else if store.isDetectingPublicIP {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text(tr("正在识别当前网络所在国家…"))
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.vertical, 10.5)
        }
    }

    private func selectedCountryRow(_ code: String) -> some View {
        let region = GeoIPRegionCatalog.item(for: code)
        let isCurrentIPCountry = store.detectedPublicIP?.countryCode.uppercased() == code.uppercased()

        return HStack(spacing: 12) {
            RegionFlagBadge(code: code, width: 30, height: 20, cornerRadius: 4.5)

            Text(region?.localizedName ?? code)
                .font(AppTheme.rowTitleFont)
                .foregroundStyle(.primary)

            if isCurrentIPCountry {
                Text(tr("当前所在地"))
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                pickerPresentation = RegionPickerPresentation(replacingCode: code)
            } label: {
                Text(tr("修改"))
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            Button(role: .destructive) {
                removeRegion(code)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.85))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10.5)
    }

    // MARK: - Section 3: Simple Preferences & Clean Advanced Navigation

    private func preferencesAndAdvancedSection(routing: Binding<RoutingSettings>) -> some View {
        let activeRuleCount = store.routing.customRules.filter(\.isEnabled).count
        let activeExternalSetCount = store.routing.externalRuleSets.filter(\.isEnabled).count

        return SurfaceGroup(title: "规则与网络") {
            if store.routing.mode != .directAll {
                SurfaceToggleRow(
                    title: "局域网设备互通",
                    systemImage: "wifi",
                    subtitle: "保持本地网络、路由器与隔空投送直接连接",
                    isOn: routing.bypassLAN
                )

                SurfaceDivider()
            }

            if store.routing.mode == .smart {
                SurfaceToggleRow(
                    title: "广告与追踪拦截",
                    systemImage: "shield.lefthalf.filled",
                    isOn: routing.blockAds
                )

                SurfaceDivider()

                SurfaceNavigationRow(
                    title: "自定义 IP 规则",
                    systemImage: "list.bullet",
                    value: activeRuleCount > 0 ? trFormat("%d 条", activeRuleCount) : nil
                ) {
                    CustomRulesManagementSubview()
                }

                SurfaceDivider()
            }

            if store.routing.mode == .smart || store.routing.mode == .customRules {
                SurfaceNavigationRow(
                    title: "第三方分流规则与链接",
                    systemImage: "arrow.triangle.branch",
                    subtitle: "支持导入 Xray、Clash 与通用 .list 分流文件或订阅链接",
                    value: activeExternalSetCount > 0 ? trFormat("%d 个", activeExternalSetCount) : nil
                ) {
                    ThirdPartyRoutingManagementSubview()
                }

                SurfaceDivider()
            }

            SurfaceNavigationRow(
                title: "智能网络场景自动连接",
                systemImage: "wifi.router",
                subtitle: "按 Wi-Fi 名称、蜂窝网与有线网络自动切换专属节点或常驻直连",
                value: store.tunnel.automation.isEnabled ? store.tunnel.automation.strategy.localizedShortTitle : nil
            ) {
                SmartNetworkAutomationView()
            }

            SurfaceDivider()

            SurfaceNavigationRow(
                title: "高级网络设置",
                systemImage: "slider.horizontal.3",
                subtitle: "DNS、协议嗅探、局域网共享与虚拟网卡"
            ) {
                AdvancedRoutingSettingsSubview()
            }

            #if !os(macOS)
            SurfaceDivider()

            SurfaceNavigationRow(
                title: "网络诊断工具箱",
                systemImage: "cube",
                subtitle: "分流命中沙盒、多源 DNS 污染对比、TCP 抖动与链路吞吐基准"
            ) {
                MobileNetworkToolboxSubpage()
            }
            #endif
        }
    }

    // MARK: - Helpers

    private func addRegion(_ code: String) {
        let upper = code.uppercased()
        guard !selectedRegions.contains(upper) else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            var next = selectedRegions
            next.append(upper)
            store.routing.selectedRegionCodes = next
            store.savePersistedState()
        }
    }

    private func removeRegion(_ code: String) {
        let upper = code.uppercased()
        withAnimation(.easeInOut(duration: 0.18)) {
            store.routing.selectedRegionCodes.removeAll { $0.uppercased() == upper }
            store.savePersistedState()
        }
    }
}

// MARK: - Reusable Custom Rules Card & Subpage

private struct InlineCustomRulesSection: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Binding var routing: RoutingSettings
    var onAdd: () -> Void
    var onEdit: (CustomRouteRule) -> Void

    var body: some View {
        SurfaceGroup(
            title: "自定义 IP 与分流规则",
            footer: "按从上到下的顺序依次匹配，未命中规则的流量默认走代理。"
        ) {
            ForEach(Array($routing.customRules.enumerated()), id: \.element.id) { index, $rule in
                if index > 0 {
                    SurfaceDivider(leadingInset: 0)
                }
                HStack(spacing: 10) {
                    Button {
                        onEdit(rule)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(rule.name)
                                    .font(AppTheme.rowTitleMediumFont)
                                    .foregroundStyle(rule.isEnabled ? .primary : .tertiary)
                                    .lineLimit(1)

                                Text(rule.action.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule().fill(ruleBadgeColor(rule.action).opacity(0.14))
                                    )
                                    .foregroundStyle(ruleBadgeColor(rule.action))
                            }

                            HStack(spacing: 6) {
                                if rule.matchField == .geoip {
                                    let ruleCodes = GeoIPRegionCatalog.extractCodes(from: rule.value)
                                    if !ruleCodes.isEmpty {
                                        HStack(spacing: 3.5) {
                                            ForEach(Array(ruleCodes.prefix(4)), id: \.self) { code in
                                                RegionFlagBadge(code: code, width: 18, height: 12, cornerRadius: 2.5)
                                            }
                                        }
                                    }
                                }
                                Text("\(rule.matchField.title) · \(rule.value)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Toggle("", isOn: $rule.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        #if os(macOS)
                        .controlSize(.small)
                        #endif

                    Button(role: .destructive) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.routing.customRules.removeAll { $0.id == rule.id }
                            store.savePersistedState()
                        }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(Color.red.opacity(0.82))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 10)
            }

            if !routing.customRules.isEmpty {
                SurfaceDivider(leadingInset: 0)
            }

            HStack(spacing: 12) {
                Button(action: onAdd) {
                    HStack(spacing: 10) {
                        TonalIconWell(systemImage: "plus")
                        Text(tr("添加规则"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                    }
                    .padding(.vertical, 10.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                #if os(macOS)
                MacNativeMenuButton {
                    [
                        .item(tr("Telegram 官方 IP 网段 → 代理"), systemImage: "paperplane") {
                            appendPreset(
                                name: tr("Telegram 网段"),
                                field: .ipCIDR,
                                value: "91.108.4.0/22, 91.108.8.0/22, 91.108.12.0/22, 91.108.16.0/22, 91.108.56.0/22, 149.154.160.0/20",
                                action: .proxy
                            )
                        },
                        .item(tr("Cloudflare (1.1.1.1) → 代理"), systemImage: "cloud") {
                            appendPreset(
                                name: "Cloudflare DNS",
                                field: .ipCIDR,
                                value: "1.1.1.1/32, 1.0.0.1/32",
                                action: .proxy
                            )
                        },
                        .item(tr("企业内网 (10.0.0.0/8) → 直连"), systemImage: "building.2") {
                            appendPreset(
                                name: tr("企业内网"),
                                field: .ipCIDR,
                                value: "10.0.0.0/8",
                                action: .direct
                            )
                        }
                    ]
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .medium))
                        Text(tr("常用模板"))
                            .font(.system(size: 12.5, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                            }
                    )
                    .contentShape(Capsule())
                }
                #else
                Menu {
                    Button(tr("Telegram 官方 IP 网段 → 代理")) {
                        appendPreset(
                            name: tr("Telegram 网段"),
                            field: .ipCIDR,
                            value: "91.108.4.0/22, 91.108.8.0/22, 91.108.12.0/22, 91.108.16.0/22, 91.108.56.0/22, 149.154.160.0/20",
                            action: .proxy
                        )
                    }
                    Button(tr("Cloudflare (1.1.1.1) → 代理")) {
                        appendPreset(
                            name: "Cloudflare DNS",
                            field: .ipCIDR,
                            value: "1.1.1.1/32, 1.0.0.1/32",
                            action: .proxy
                        )
                    }
                    Button(tr("企业内网 (10.0.0.0/8) → 直连")) {
                        appendPreset(
                            name: tr("企业内网"),
                            field: .ipCIDR,
                            value: "10.0.0.0/8",
                            action: .direct
                        )
                    }
                } label: {
                    Text(tr("常用模板"))
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                        .foregroundStyle(.secondary)
                }
                .cleanBorderlessMenu()
                #endif
            }
        }
    }

    private func appendPreset(name: String, field: RouteMatchField, value: String, action: RouteAction) {
        withAnimation(.easeInOut(duration: 0.18)) {
            store.routing.customRules.insert(
                CustomRouteRule(name: name, matchField: field, value: value, action: action),
                at: 0
            )
            store.routing.includeCustomRulesInSmartMode = true
            store.savePersistedState()
        }
    }

    private func ruleBadgeColor(_ action: RouteAction) -> Color {
        switch action {
        case .proxy: return Color.blue
        case .direct: return Color.green
        case .block: return Color.red
        }
    }
}

private struct CustomRulesManagementSubview: View {
    @Environment(AppStore.self) private var store
    @State private var showingAddRuleSheet = false
    @State private var editingCustomRule: CustomRouteRule?

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            if !store.routing.customRules.isEmpty {
                SurfaceGroup {
                    SurfaceToggleRow(
                        title: "在区域分流中启用补充规则",
                        systemImage: "checklist",
                        subtitle: "优先级高于所选国家与地区",
                        isOn: $bindableStore.routing.includeCustomRulesInSmartMode
                    )
                }
            }

            InlineCustomRulesSection(
                routing: $bindableStore.routing,
                onAdd: { showingAddRuleSheet = true },
                onEdit: { editingCustomRule = $0 }
            )
        }
        .subpageHeader(tr("自定义 IP 规则"))
        .onChange(of: store.routing) { _, _ in
            store.savePersistedState()
        }
        .sheet(isPresented: $showingAddRuleSheet) {
            CustomRuleEditorSheet { createdRule in
                store.routing.customRules.insert(createdRule, at: 0)
                store.savePersistedState()
            }
        }
        .sheet(item: $editingCustomRule) { ruleToEdit in
            CustomRuleEditorSheet(existingRule: ruleToEdit) { updatedRule in
                if let idx = store.routing.customRules.firstIndex(where: { $0.id == updatedRule.id }) {
                    store.routing.customRules[idx] = updatedRule
                    store.savePersistedState()
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 500, idealWidth: 560, minHeight: 440, idealHeight: 520)
    }
}

// MARK: - Clean Consolidated Advanced Network Settings Subpage

private struct AdvancedRoutingSettingsSubview: View {
    @Environment(AppStore.self) private var store
    @State private var confirmResetRouting = false

    var body: some View {
        CenteredPageScroll {
            SurfaceGroup(title: "网络与协议栈") {
                SurfaceNavigationRow(
                    title: "DNS 与 IP 解析",
                    systemImage: "globe",
                    value: store.routing.domainStrategy
                ) {
                    RoutingDNSSubview()
                }

                SurfaceDivider()

                SurfaceNavigationRow(
                    title: "协议嗅探与 TLS 分片",
                    systemImage: "waveform",
                    value: sniffingSummary
                ) {
                    RoutingSniffingFragmentSubview()
                }

                SurfaceDivider()

                SurfaceNavigationRow(
                    title: "局域网代理共享",
                    systemImage: "wifi",
                    value: store.routing.enableLanShare ? ":\(store.routing.lanSharePort)" : "关闭"
                ) {
                    RoutingLanShareSubview()
                }

                SurfaceDivider()

                SurfaceNavigationRow(
                    title: "系统虚拟网卡 (TUN)",
                    systemImage: "network",
                    value: store.tunnel.onDemandEnabled ? "按需连接" : "手动"
                ) {
                    TunnelSettingsView()
                }
            }

            SurfaceGroup {
                Button(role: .destructive) {
                    confirmResetRouting = true
                } label: {
                    HStack {
                        AppleRowLabel(
                            title: "恢复默认分流设置",
                            systemImage: "arrow.counterclockwise",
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
        .subpageHeader(tr("高级网络设置"))
        .confirmationDialog(
            tr("恢复默认分流设置？"),
            isPresented: $confirmResetRouting,
            titleVisibility: .visible
        ) {
            Button(tr("恢复默认"), role: .destructive) {
                store.routing = RoutingSettings()
                store.savePersistedState()
                store.showBanner(tr("已恢复默认分流设置"), tone: .info)
            }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("将清空已选国家/地区与自定义分流规则，不会影响已导入的服务器节点。"))
        }
    }

    private var sniffingSummary: String {
        if store.routing.enableFragment {
            return "分片已开"
        }
        return store.routing.enableSniffing ? "已开启" : "未开启"
    }
}

private struct RoutingDNSSubview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    private let strategies: [(id: String, title: String, desc: String)] = [
        ("IPOnDemand", "按需解析目标 IP（推荐）", "自动解析域名对应的目标服务器 IP，确保按国家/地区 IP 精准分流"),
        ("IPIfNonMatch", "未命中时解析 IP", "先匹配域名规则，未命中时再解析目标 IP"),
        ("AsIs", "仅原始地址匹配", "不主动解析域名 IP"),
    ]

    private let dnsPresets: [(label: String, value: String)] = [
        ("Cloudflare", "tcp://1.1.1.1"),
        ("Google", "tcp://8.8.8.8"),
        ("Quad9", "tcp://9.9.9.9"),
        ("阿里 DNS", "tcp://223.5.5.5"),
        ("腾讯 DNS", "tcp://119.29.29.29"),
    ]

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            SurfaceGroup(title: "DNS 服务器") {
                SurfaceInputRow(
                    title: "代理 DNS",
                    placeholder: "tcp://1.1.1.1",
                    text: $bindableStore.routing.proxyDNS,
                    monospaced: true
                )
                SurfaceDivider(leadingInset: 0)
                SurfaceInputRow(
                    title: "直连 DNS",
                    placeholder: "tcp://8.8.8.8",
                    text: $bindableStore.routing.directDNS,
                    monospaced: true
                )
                SurfaceDivider(leadingInset: 0)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(dnsPresets, id: \.value) { preset in
                            Button {
                                store.routing.directDNS = preset.value
                                store.savePersistedState()
                            } label: {
                                Text(tr(preset.label))
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                    .foregroundStyle(.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 10)
                }
            }

            SurfaceGroup(title: "IP 解析时机") {
                ForEach(Array(strategies.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        SurfaceDivider(leadingInset: 0)
                    }
                    Button {
                        store.routing.domainStrategy = item.id
                        store.savePersistedState()
                    } label: {
                        HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr(item.title))
                                .font(AppTheme.rowTitleMediumFont)
                                .foregroundStyle(.primary)
                            Text(tr(item.desc))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        }
                            Spacer()
                            if store.routing.domainStrategy == item.id {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                            }
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .subpageHeader(tr("DNS 与 IP 解析"))
        .onChange(of: store.routing) { _, _ in
            store.savePersistedState()
        }
    }
}

private struct RoutingSniffingFragmentSubview: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            SurfaceGroup(title: "流量协议嗅探") {
                SurfaceToggleRow(
                    title: "启用流量嗅探",
                    systemImage: "waveform",
                    subtitle: "识别 HTTP、TLS 与 QUIC 协议信息",
                    isOn: $bindableStore.routing.enableSniffing
                )

                if store.routing.enableSniffing {
                    SurfaceDivider()
                    SurfaceToggleRow(
                        title: "嗅探仅用于路由",
                        systemImage: "arrow.triangle.branch",
                        isOn: $bindableStore.routing.sniffingRouteOnly
                    )
                    SurfaceDivider()
                    SurfaceToggleRow(
                        title: "启用 FakeDNS",
                        systemImage: "bolt.horizontal",
                        isOn: $bindableStore.routing.enableFakeDNS
                    )
                }
            }

            SurfaceGroup(title: "TLS 握手分片") {
                SurfaceToggleRow(
                    title: "启用 TLS 分片",
                    systemImage: "scissors",
                    isOn: $bindableStore.routing.enableFragment
                )

                if store.routing.enableFragment {
                    SurfaceDivider(leadingInset: 0)
                    SurfaceInputRow(
                        title: "分片长度",
                        placeholder: "100-200",
                        text: $bindableStore.routing.fragmentLength,
                        monospaced: true
                    )
                    SurfaceDivider(leadingInset: 0)
                    SurfaceInputRow(
                        title: "发送间隔 (ms)",
                        placeholder: "10-20",
                        text: $bindableStore.routing.fragmentInterval,
                        monospaced: true
                    )
                }
            }
        }
        .subpageHeader(tr("协议嗅探与分片"))
        .onChange(of: store.routing) { _, _ in
            store.savePersistedState()
        }
    }
}

private struct RoutingLanShareSubview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            SurfaceGroup(
                title: "局域网共享",
                footer: "允许同一 Wi-Fi 下的其他设备通过 SOCKS5 端口共享当前代理连接。"
            ) {
                SurfaceToggleRow(
                    title: "开启局域网代理共享",
                    systemImage: "wifi",
                    isOn: $bindableStore.routing.enableLanShare
                )

                if store.routing.enableLanShare {
                    SurfaceDivider(leadingInset: 0)
                    HStack {
                        Text(tr("监听端口"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        #if os(macOS)
                        TextField("10808", value: $bindableStore.routing.lanSharePort, format: .number)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.trailing)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(width: 112)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                    }
                            )
                        #else
                        TextField("10808", value: $bindableStore.routing.lanSharePort, format: .number)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .multilineTextAlignment(.trailing)
                            .applyKeyboardKind(.number)
                            .frame(maxWidth: 120)
                        #endif
                    }
                    .padding(.vertical, 10)
                }
            }
        }
        .subpageHeader(tr("局域网代理共享"))
        .onChange(of: store.routing) { _, _ in
            store.savePersistedState()
        }
    }
}

private struct CustomRuleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    var existingRule: CustomRouteRule? = nil
    var onSave: (CustomRouteRule) -> Void

    @State private var name: String
    @State private var matchField: RouteMatchField
    @State private var value: String
    @State private var action: RouteAction
    @State private var showingGeoIPQuickPicker = false

    init(
        existingRule: CustomRouteRule? = nil,
        onSave: @escaping (CustomRouteRule) -> Void
    ) {
        self.existingRule = existingRule
        self.onSave = onSave
        _name = State(initialValue: existingRule?.name ?? "")
        _matchField = State(initialValue: existingRule?.matchField ?? .ipCIDR)
        _value = State(initialValue: existingRule?.value ?? "")
        _action = State(initialValue: existingRule?.action ?? .proxy)
    }

    var body: some View {
        AdaptiveModalSheet(
            title: existingRule == nil ? tr("添加规则") : tr("编辑规则"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: tr("保存"),
            isConfirmDisabled: value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            onConfirm: {
                let cleanValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? cleanValue
                    : name.trimmingCharacters(in: .whitespacesAndNewlines)
                let saved = CustomRouteRule(
                    id: existingRule?.id ?? UUID(),
                    name: cleanName,
                    matchField: matchField,
                    value: cleanValue,
                    action: action,
                    isEnabled: existingRule?.isEnabled ?? true
                )
                onSave(saved)
                dismiss()
            }
        ) {
            CenteredPageScroll {
                SurfaceGroup(title: "匹配条件") {
                    SurfaceInputRow(title: "备注名称", placeholder: "选填，如：办公网段", text: $name)
                    SurfaceDivider(leadingInset: 0)
                    HStack {
                        Text(tr("匹配类型"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        Picker(tr("匹配类型"), selection: $matchField) {
                            Text(RouteMatchField.ipCIDR.title).tag(RouteMatchField.ipCIDR)
                            Text(RouteMatchField.geoip.title).tag(RouteMatchField.geoip)
                            Text(RouteMatchField.domainSuffix.title).tag(RouteMatchField.domainSuffix)
                            Text(RouteMatchField.domainKeyword.title).tag(RouteMatchField.domainKeyword)
                            Text(RouteMatchField.domainFull.title).tag(RouteMatchField.domainFull)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    .padding(.vertical, 9)

                    SurfaceDivider(leadingInset: 0)

                    SurfaceInputRow(
                        title: "匹配内容",
                        placeholder: matchField.placeholder,
                        text: $value,
                        monospaced: true
                    )

                    if matchField == .geoip {
                        let previewCodes = GeoIPRegionCatalog.extractCodes(from: value)
                        if !previewCodes.isEmpty {
                            SurfaceDivider(leadingInset: 0)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(previewCodes, id: \.self) { code in
                                        HStack(spacing: 5) {
                                            RegionFlagBadge(code: code, width: 21, height: 14, cornerRadius: 3)
                                            Text(GeoIPRegionCatalog.displayName(for: code))
                                                .font(.system(size: 12, weight: .medium))
                                                .foregroundStyle(.primary)
                                        }
                                        .padding(.horizontal, 8.5)
                                        .padding(.vertical, 4.5)
                                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                                    }
                                }
                                .padding(.vertical, 8)
                            }
                        }

                        SurfaceDivider(leadingInset: 0)
                        Button {
                            showingGeoIPQuickPicker = true
                        } label: {
                            HStack(spacing: 10) {
                                TonalIconWell(systemImage: "globe")
                                Text(tr("从国家与地区列表中多选"))
                                    .font(AppTheme.secondaryValueFont)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                SurfaceGroup(title: "执行动作") {
                    GlassSegmentedBar(
                        items: RouteAction.allCases.map { act in
                            .init(value: act, title: act.title)
                        },
                        selection: $action,
                        expandsToFillWidth: true,
                        verticalItemPadding: 7.5,
                        fontSize: 13
                    )
                    .padding(.vertical, 8)
                }
            }
            .sheet(isPresented: $showingGeoIPQuickPicker) {
                let parsedExisting = value
                    .components(separatedBy: CharacterSet(charactersIn: ",，;\n\t "))
                    .filter { !$0.isEmpty }
                RegionMultiPickerSheet(
                    initialCodes: parsedExisting,
                    policy: action == .direct ? .directSelected : .proxySelected
                ) { codes in
                    value = codes.map { $0.lowercased() }.joined(separator: ", ")
                    if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !codes.isEmpty {
                        name = GeoIPRegionCatalog.formatSummary(for: codes, maxNames: 3)
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, idealWidth: 580, minHeight: 470, idealHeight: 550)
    }
}
