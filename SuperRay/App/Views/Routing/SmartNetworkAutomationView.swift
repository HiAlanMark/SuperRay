import SwiftUI

struct SmartNetworkAutomationSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SmartNetworkAutomationView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                        }
                    }
                }
        }
        .environment(\.isInsideModalOrSubpage, true)
        #if os(macOS)
        .frame(minWidth: 700, idealWidth: 760, minHeight: 600, idealHeight: 680)
        #endif
    }
}

struct SmartNetworkAutomationView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showingAddSSIDRule = false
    @State private var editingSSIDRule: WiFiSSIDSceneRule?
    @State private var pickingNodeForInterface: InterfacePolicySlot?
    @State private var isReadingLiveSSID = false

    private enum InterfacePolicySlot: String, Identifiable {
        case cellular
        case defaultWiFi
        case ethernet

        var id: String { rawValue }

        var title: String {
            switch self {
            case .cellular: return tr("蜂窝移动网络专属节点")
            case .defaultWiFi: return tr("通用 Wi-Fi 专属节点")
            case .ethernet: return tr("有线以太网专属节点")
            }
        }
    }

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            FoldableDualWingSplit(thresholdWidth: 700, creaseGutter: 24, verticalSpacing: 20) {
                liveNetworkAndMasterSwitchCard(automation: $bindableStore.tunnel.automation)

                executionStrategyCard(automation: $bindableStore.tunnel.automation)

                #if !os(macOS)
                controlCenterBrandShortcutCard
                #endif
            } rightWing: {
                interfacePoliciesCard(automation: $bindableStore.tunnel.automation)

                perSSIDRulesCard(automation: $bindableStore.tunnel.automation)
            }
        }
        .environment(\.isInsideModalOrSubpage, true)
        .navigationTitle(tr("智能网络场景自动连接"))
        .inlineNavigationBarIfSupported()
        .task {
            await store.refreshPhysicalNetworkNow(triggerAutomation: false)
        }
        .sheet(isPresented: $showingAddSSIDRule) {
            WiFiSSIDRuleEditorSheet(existingRule: nil) { created in
                store.tunnel.automation.ssidRules.append(created)
                if !store.tunnel.automation.isEnabled {
                    store.tunnel.automation.isEnabled = true
                }
                Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
            }
            .environment(store)
        }
        .sheet(item: $editingSSIDRule) { targetRule in
            WiFiSSIDRuleEditorSheet(existingRule: targetRule) { updated in
                if let idx = store.tunnel.automation.ssidRules.firstIndex(where: { $0.id == updated.id }) {
                    store.tunnel.automation.ssidRules[idx] = updated
                    Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
                }
            }
            .environment(store)
        }
        .sheet(item: $pickingNodeForInterface) { slot in
            SceneTargetNodePickerSheet(
                title: slot.title,
                selectedNodeID: currentPolicy(for: slot).specificNodeID
            ) { pickedNode in
                var updated = currentPolicy(for: slot)
                updated.action = .connectSpecificNode
                updated.specificNodeID = pickedNode.id
                setPolicy(updated, for: slot)
                Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
            }
            .environment(store)
        }
    }

    // MARK: - 1. Live Physical Network Probe & Master Switch Card

    private func liveNetworkAndMasterSwitchCard(
        automation: Binding<SmartNetworkAutomationConfig>
    ) -> some View {
        let obs = store.currentPhysicalNetwork
        let preview = store.currentSceneDecisionPreview

        return SurfaceGroup(
            title: "当前网络环境与总开关",
            footer: "开启后，SuperRay 将在后台实时监测 Wi-Fi 名称 (SSID)、蜂窝移动网及有线以太网变化，自动切换至对应的单节点、负载均衡组或直连状态。"
        ) {
            // Live Detected Network Banner
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.22 : 0.12))
                            .frame(width: 36, height: 36)
                        Image(systemName: obs.interfaceKind.symbolName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }

                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(tr("当前物理网络"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(store.currentPhysicalNetworkDisplayTitle)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if obs.interfaceKind == .wiFi && obs.wifiSSID == nil {
                        Button {
                            guard !isReadingLiveSSID else { return }
                            isReadingLiveSSID = true
                            Task {
                                let ssid = await store.readAndAuthorizeCurrentWiFiSSID()
                                isReadingLiveSSID = false
                                if ssid == nil {
                                    store.showBanner(tr("可在系统「隐私与安全性 → 定位服务」中授权 SuperRay 以自动识别 Wi-Fi 名称，或直接手动输入 SSID"), tone: .info)
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if isReadingLiveSSID {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                Text(tr("识别 SSID"))
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.13)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            Task { await store.refreshPhysicalNetworkNow(triggerAutomation: false) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if store.tunnel.automation.isEnabled {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.isInDirectStandbyMode ? Color.orange : Color.green)
                            .frame(width: 6.5, height: 6.5)

                        Text("\(tr("命中规则"))：\(tr(preview.matchedRuleLabel)) → \(store.policyTargetSummary(for: preview.policy))")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)

                        Spacer(minLength: 6)

                        Button {
                            Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
                        } label: {
                            Text(tr("立即套用"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4.5)
                                .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                    )
                }
            }
            .padding(.vertical, 10)

            SurfaceDivider(leadingInset: 0)

            SurfaceToggleRow(
                title: "启用智能网络场景自动连接",
                systemImage: "sparkles",
                subtitle: "根据当前连接或断开的网络条件自动执行专属连接策略",
                isOn: Binding(
                    get: { automation.wrappedValue.isEnabled },
                    set: { newVal in
                        automation.wrappedValue.isEnabled = newVal
                        Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
                    }
                )
            )
        }
    }

    // MARK: - 2. Optimal Background Execution Strategy Card

    private func executionStrategyCard(
        automation: Binding<SmartNetworkAutomationConfig>
    ) -> some View {
        let currentStrategy = automation.wrappedValue.strategy

        return SurfaceGroup(
            title: "后台检测与稳态守护方案",
            footer: currentStrategy.localizedSubtitle
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(NetworkAutomationExecutionStrategy.allCases) { item in
                        let selected = currentStrategy == item
                        Button {
                            guard automation.wrappedValue.strategy != item else { return }
                            automation.wrappedValue.strategy = item
                            Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item == .alwaysOnSmartKeeper ? "bolt.shield.fill" : "power.circle")
                                    .font(.system(size: 12.5, weight: .medium))
                                Text(item.localizedTitle)
                                    .font(.system(size: 13, weight: .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? .primary : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8.5)
                            .background {
                                if selected {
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
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )

                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: currentStrategy == .alwaysOnSmartKeeper ? "checkmark.seal.fill" : "info.circle.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(currentStrategy == .alwaysOnSmartKeeper ? Color.green : SuperRayBrandPalette.themeBlueLight)
                        .padding(.top, 1)

                    Text(
                        currentStrategy == .alwaysOnSmartKeeper
                            ? tr("最优推荐：常开底层守护连接，命中「直连」网络时内部零损耗纯直连透传（0% 待机 CPU 占用），Wi-Fi 断开或切换瞬间毫秒级热切至目标代理/负载均衡，彻底避免频繁重建虚拟网卡导致的断流与握手延迟。")
                            : tr("传统按需：进入「直连」网络时彻底断开并卸载系统 VPN 状态栏图标，进入代理网络时由系统内核重新唤醒隧道。")
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )
            }
            .padding(.vertical, 8)
        }
    }

    // MARK: - 3. Base Interface Rules (Cellular / General Wi-Fi / Wired Ethernet)

    private func interfacePoliciesCard(
        automation: Binding<SmartNetworkAutomationConfig>
    ) -> some View {
        SurfaceGroup(
            title: "按网络类型自动连接",
            footer: "每个网络场景均可自由指定「默认已选节点」、任意「单独节点」或「负载均衡节点」，也可设为「不连接代理（直连）」。"
        ) {
            interfacePolicyRow(
                title: tr("蜂窝移动网络"),
                subtitle: tr("当 Wi-Fi 断开、外出使用 4G / 5G 移动数据时执行"),
                systemImage: "antenna.radiowaves.left.and.right",
                slot: .cellular,
                policy: automation.cellularPolicy
            )

            SurfaceDivider(leadingInset: 0)

            interfacePolicyRow(
                title: tr("通用 Wi-Fi 无线网络"),
                subtitle: tr("连上未在下方单独指定 SSID 的任意 Wi-Fi 时执行"),
                systemImage: "wifi",
                slot: .defaultWiFi,
                policy: automation.defaultWiFiPolicy
            )

            SurfaceDivider(leadingInset: 0)

            interfacePolicyRow(
                title: tr("有线以太网"),
                subtitle: tr("Mac 插上网线或 iPad 连接扩展坞有线网时执行（如办公内网免连代理）"),
                systemImage: "cable.connector.horizontal",
                slot: .ethernet,
                policy: automation.ethernetPolicy
            )
        }
    }

    private func interfacePolicyRow(
        title: String,
        subtitle: String,
        systemImage: String,
        slot: InterfacePolicySlot,
        policy: Binding<NetworkScenePolicy>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AppleRowLabel(
                    title: title,
                    systemImage: systemImage,
                    subtitle: subtitle
                )

                Spacer(minLength: 8)

                Menu {
                    ForEach(NetworkSceneActionKind.allCases) { kind in
                        Button {
                            if kind == .connectSpecificNode {
                                if policy.wrappedValue.specificNodeID == nil {
                                    policy.wrappedValue.specificNodeID = store.selectedNode?.id ?? store.nodes.first?.id
                                }
                                policy.wrappedValue.action = .connectSpecificNode
                                pickingNodeForInterface = slot
                            } else {
                                policy.wrappedValue.action = kind
                            }
                            Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
                        } label: {
                            HStack {
                                Text(kind.localizedTitle)
                                if policy.wrappedValue.action == kind {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(policy.wrappedValue.action.localizedShortBadgeTitle)
                            .font(.system(size: 12.5, weight: .medium))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(actionBadgeTint(policy.wrappedValue.action))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(actionBadgeTint(policy.wrappedValue.action).opacity(0.13))
                    )
                }
                .buttonStyle(.plain)
            }

            if policy.wrappedValue.action == .connectSpecificNode {
                let targetNode = policy.wrappedValue.specificNodeID.flatMap { id in
                    store.nodes.first(where: { $0.id == id })
                }
                Button {
                    pickingNodeForInterface = slot
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: targetNode?.kind == .loadBalancer ? "point.3.connected.trianglepath.dotted" : "server.rack")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)

                        Text(targetNode?.name ?? tr("点击选择指定节点或负载均衡组…"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if let targetNode {
                            Text(targetNode.kind == .loadBalancer ? tr("负载均衡") : targetNode.protocolName.uppercased())
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(AppTheme.elevatedCardFill(for: colorScheme)))
                        }

                        Spacer()

                        Text(tr("更换"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7.5)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                    )
                }
                .buttonStyle(.plain)
                .padding(.leading, 40)
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: - 4. Per-SSID Custom Wi-Fi Rules Card

    private func perSSIDRulesCard(
        automation: Binding<SmartNetworkAutomationConfig>
    ) -> some View {
        let count = automation.wrappedValue.ssidRules.count

        return SurfaceGroup(
            title: "特定 Wi-Fi 名称 (SSID) 专属规则",
            trailingHeaderText: count > 0 ? trFormat("%d 条", count) : nil,
            footer: "优先于「通用 Wi-Fi」匹配。支持为不同无线名称 (SSID) 分别绑定不同的专属单节点、不同的负载均衡组，或设为回家/回公司自动直连不代理。"
        ) {
            if !automation.wrappedValue.ssidRules.isEmpty {
                ForEach(Array(automation.ssidRules.enumerated()), id: \.element.id) { index, $rule in
                    if index > 0 {
                        SurfaceDivider(leadingInset: 0)
                    }
                    ssidRuleRow(rule: $rule)
                }

                SurfaceDivider(leadingInset: 0)
            }

            Button {
                showingAddSSIDRule = true
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(systemImage: "plus", active: automation.wrappedValue.ssidRules.isEmpty)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("添加特定 Wi-Fi (SSID) 专属规则"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(tr("支持一键填入当前 Wi-Fi、多 SSID 逗号分隔与 * 通配符"))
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
    }

    private func ssidRuleRow(rule: Binding<WiFiSSIDSceneRule>) -> some View {
        let item = rule.wrappedValue
        let tint = actionBadgeTint(item.policy.action)

        return HStack(spacing: 10) {
            Button {
                editingSSIDRule = item
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "wifi")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(item.isEnabled ? SuperRayBrandPalette.themeBlueLight : .secondary)

                        Text(item.ssidPattern)
                            .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(item.isEnabled ? .primary : .tertiary)
                            .lineLimit(1)

                        if !item.remark.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(item.remark)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(store.policyTargetSummary(for: item.policy))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(tint.opacity(0.13)))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Toggle(
                "",
                isOn: Binding(
                    get: { rule.wrappedValue.isEnabled },
                    set: { enabled in
                        rule.wrappedValue.isEnabled = enabled
                        Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)

            Button(role: .destructive) {
                let targetID = item.id
                store.tunnel.automation.ssidRules.removeAll { $0.id == targetID }
                Task { await store.applyUpdatedNetworkAutomation(evaluateImmediately: true) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.84))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 9.5)
    }

    // MARK: - 5. Control Center Official SuperRay Logo Shortcut Guide Card (iPhone & iPad)

    #if !os(macOS)
    private var controlCenterBrandShortcutCard: some View {
        SurfaceGroup(
            title: "右上角下滑「控制中心」专属快捷键",
            footer: "支持在后台直接静默开启或关闭默认节点连接（无需跳转打开应用界面）；仅当尚未设置节点或当前节点不可用/连接不通时，才会自动唤起 SuperRay 提示您切换或添加节点。"
        ) {
            HStack(spacing: 13) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    SuperRayBrandPalette.themeBlueLight,
                                    Color(red: 0.0, green: 0.80, blue: 0.94)
                                ],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                        )
                        .frame(width: 42, height: 42)
                        .shadow(color: SuperRayBrandPalette.themeBlueLight.opacity(0.28), radius: 8, x: 0, y: 3)

                    Image("SuperRayControlMark")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("SuperRay 控制中心快捷开关"))
                        .font(AppTheme.rowTitleMediumFont)
                        .foregroundStyle(.primary)
                    Text(tr("从右上角下滑打开控制中心 → 长按空白处点击「添加控制」→ 选择带有 SuperRay 专属品牌图标的开关即可。"))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 10)
        }
    }
    #endif

    // MARK: - Helpers

    private func currentPolicy(for slot: InterfacePolicySlot) -> NetworkScenePolicy {
        switch slot {
        case .cellular: return store.tunnel.automation.cellularPolicy
        case .defaultWiFi: return store.tunnel.automation.defaultWiFiPolicy
        case .ethernet: return store.tunnel.automation.ethernetPolicy
        }
    }

    private func setPolicy(_ policy: NetworkScenePolicy, for slot: InterfacePolicySlot) {
        switch slot {
        case .cellular: store.tunnel.automation.cellularPolicy = policy
        case .defaultWiFi: store.tunnel.automation.defaultWiFiPolicy = policy
        case .ethernet: store.tunnel.automation.ethernetPolicy = policy
        }
    }

    private func actionBadgeTint(_ action: NetworkSceneActionKind) -> Color {
        switch action {
        case .connectDefaultNode:
            return SuperRayBrandPalette.themeBlueLight
        case .connectSpecificNode:
            return Color.indigo
        case .directBypass:
            return Color.green
        case .keepCurrent:
            return Color.secondary
        }
    }
}

// MARK: - Per-SSID Wi-Fi Scene Rule Editor Sheet

private struct WiFiSSIDRuleEditorSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let existingRule: WiFiSSIDSceneRule?
    let onSave: (WiFiSSIDSceneRule) -> Void

    @State private var ssidPattern: String = ""
    @State private var remark: String = ""
    @State private var action: NetworkSceneActionKind = .connectDefaultNode
    @State private var specificNodeID: UUID? = nil
    @State private var isEnabled: Bool = true
    @State private var searchQuery: String = ""
    @State private var isFetchingCurrentSSID: Bool = false

    private var cleanSSID: String {
        ssidPattern.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        guard !cleanSSID.isEmpty else { return false }
        if action == .connectSpecificNode {
            return specificNodeID != nil
        }
        return true
    }

    private var filteredNodes: [ServerNode] {
        let all = store.sortedNodes()
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.name.lowercased().contains(q)
                || $0.protocolName.lowercased().contains(q)
                || $0.groupName.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            CenteredPageScroll {
                SurfaceGroup(
                    title: "无线网络名称 (SSID)",
                    footer: "可填写单个 Wi-Fi 名称（如 Home-5G）、用逗号分隔多个名称（如 Home-5G, Home-2.4G），或使用 * 通配符（如 Office-*）。"
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            TextField(tr("输入 Wi-Fi 名称 (SSID)，如 Home-5G"), text: $ssidPattern)
                                .textFieldStyle(.plain)
                                .font(.system(size: 14, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                        }
                                )
                                .disableAutocapitalizationIfSupported()
                                .autocorrectionDisabled()

                            Button {
                                fetchAndFillCurrentSSID()
                            } label: {
                                HStack(spacing: 4) {
                                    if isFetchingCurrentSSID {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "wifi")
                                            .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    Text(tr("填入当前 Wi-Fi"))
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .padding(.horizontal, 11)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.13))
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        SurfaceDivider(leadingInset: 0)

                        SurfaceInputRow(
                            title: "场景备注（可选）",
                            placeholder: "如：家庭网络 / 公司办公网 / 咖啡厅热点",
                            text: $remark
                        )
                    }
                    .padding(.vertical, 8)
                }

                SurfaceGroup(title: "连接上该 Wi-Fi 时执行动作") {
                    ForEach(Array(NetworkSceneActionKind.allCases.enumerated()), id: \.element.id) { idx, kind in
                        if idx > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        Button {
                            action = kind
                            if kind == .connectSpecificNode && specificNodeID == nil {
                                specificNodeID = store.selectedNode?.id ?? store.nodes.first?.id
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: action == kind ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(action == kind ? SuperRayBrandPalette.themeBlueLight : .secondary.opacity(0.5))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kind.localizedTitle)
                                        .font(AppTheme.rowTitleMediumFont)
                                        .foregroundStyle(.primary)
                                    Text(actionDetailDescription(kind))
                                        .font(AppTheme.metaFont)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if action == .connectSpecificNode {
                    SurfaceGroup(
                        title: "选择绑定的单节点或负载均衡节点",
                        trailingHeaderText: trFormat("共 %d 个", store.nodes.count)
                    ) {
                        if store.nodes.isEmpty {
                            Text(tr("当前尚未导入任何节点，请先在「节点」页添加单节点或创建负载均衡组。"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 12)
                        } else {
                            if store.nodes.count > 5 {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                    TextField(tr("搜索节点或负载均衡名称…"), text: $searchQuery)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                )
                                .padding(.top, 8)
                                .padding(.bottom, 4)
                            }

                            ForEach(Array(filteredNodes.enumerated()), id: \.element.id) { idx, node in
                                if idx > 0 {
                                    SurfaceDivider(leadingInset: 0)
                                }
                                let isChosen = specificNodeID == node.id
                                Button {
                                    specificNodeID = node.id
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(isChosen ? SuperRayBrandPalette.themeBlueLight : .secondary.opacity(0.45))

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(node.name)
                                                    .font(AppTheme.rowTitleMediumFont)
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)

                                                Text(node.kind == .loadBalancer ? tr("负载均衡") : node.protocolName.uppercased())
                                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                    .foregroundStyle(node.kind == .loadBalancer ? SuperRayBrandPalette.themeBlueLight : .secondary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 1.5)
                                                    .background(
                                                        Capsule().fill(
                                                            node.kind == .loadBalancer
                                                                ? SuperRayBrandPalette.themeBlueLight.opacity(0.14)
                                                                : AppTheme.subtleFill(for: colorScheme)
                                                        )
                                                    )
                                            }

                                            Text(node.address)
                                                .font(.system(size: 11.5, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        if let ms = node.latencyMs {
                                            Text("\(ms) ms")
                                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                                .foregroundStyle(ms < 150 ? Color.green : (ms < 350 ? Color.orange : Color.red))
                                        }
                                    }
                                    .padding(.vertical, 9.5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .environment(\.isInsideModalOrSubpage, true)
            .navigationTitle(existingRule == nil ? tr("添加 Wi-Fi 专属规则") : tr("编辑 Wi-Fi 专属规则"))
            .inlineNavigationBarIfSupported()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        let saved = WiFiSSIDSceneRule(
                            id: existingRule?.id ?? UUID(),
                            isEnabled: isEnabled,
                            remark: remark.trimmingCharacters(in: .whitespacesAndNewlines),
                            ssidPattern: cleanSSID,
                            policy: NetworkScenePolicy(
                                action: action,
                                specificNodeID: action == .connectSpecificNode ? specificNodeID : nil
                            )
                        )
                        onSave(saved)
                        dismiss()
                    } label: {
                        Text(tr("保存"))
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if let existingRule {
                    ssidPattern = existingRule.ssidPattern
                    remark = existingRule.remark
                    action = existingRule.policy.action
                    specificNodeID = existingRule.policy.specificNodeID
                    isEnabled = existingRule.isEnabled
                } else if let liveSSID = store.currentPhysicalNetwork.wifiSSID, ssidPattern.isEmpty {
                    ssidPattern = liveSSID
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 600, minHeight: 520, idealHeight: 580)
        #endif
    }

    private func fetchAndFillCurrentSSID() {
        guard !isFetchingCurrentSSID else { return }
        isFetchingCurrentSSID = true
        Task {
            if let ssid = await store.readAndAuthorizeCurrentWiFiSSID() {
                if ssidPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ssidPattern = ssid
                } else if !ssidPattern.contains(ssid) {
                    ssidPattern += ", \(ssid)"
                }
            } else {
                store.showBanner(tr("暂未读取到当前 Wi-Fi 名称，请确认已连接 Wi-Fi 并在系统定位权限中允许 SuperRay，或直接手动输入 SSID"), tone: .info)
            }
            isFetchingCurrentSSID = false
        }
    }

    private func actionDetailDescription(_ kind: NetworkSceneActionKind) -> String {
        switch kind {
        case .connectDefaultNode:
            return tr("自动使用首页当前选中的默认节点建立代理连接")
        case .connectSpecificNode:
            return tr("自动连接下方专门指定的单独节点或负载均衡组")
        case .directBypass:
            return store.tunnel.automation.strategy == .alwaysOnSmartKeeper
                ? tr("常驻智能守护下自动切为 100% 流量纯直连待命（不消耗代理流量）")
                : tr("连上该 Wi-Fi 时自动断开 VPN 隧道直接访问网络")
        case .keepCurrent:
            return tr("不触发自动切换，维持连接或断开现状")
        }
    }
}

// MARK: - Scene Target Node / Load-Balancer Picker Sheet

private struct SceneTargetNodePickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let title: String
    let selectedNodeID: UUID?
    let onSelect: (ServerNode) -> Void

    @State private var searchQuery: String = ""

    private var filteredNodes: [ServerNode] {
        let all = store.sortedNodes()
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.name.lowercased().contains(q)
                || $0.protocolName.lowercased().contains(q)
                || $0.groupName.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            CenteredPageScroll {
                SurfaceGroup(
                    title: "可选择的单独节点与负载均衡组",
                    footer: "支持选择任意直连出站单节点或由多节点组成的专业负载均衡节点。"
                ) {
                    if store.nodes.isEmpty {
                        Text(tr("暂无可用节点，请先前往「节点」页添加节点或创建负载均衡。"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 14)
                    } else {
                        if store.nodes.count > 5 {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                TextField(tr("搜索节点或负载均衡名称…"), text: $searchQuery)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                            .padding(.top, 8)
                            .padding(.bottom, 4)
                        }

                        ForEach(Array(filteredNodes.enumerated()), id: \.element.id) { idx, node in
                            if idx > 0 {
                                SurfaceDivider(leadingInset: 0)
                            }
                            let isCurrent = selectedNodeID == node.id
                            Button {
                                onSelect(node)
                                dismiss()
                            } label: {
                                HStack(spacing: 11) {
                                    Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(isCurrent ? SuperRayBrandPalette.themeBlueLight : .secondary.opacity(0.45))

                                    VStack(alignment: .leading, spacing: 2.5) {
                                        HStack(spacing: 6) {
                                            Text(node.name)
                                                .font(AppTheme.rowTitleMediumFont)
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)

                                            Text(node.kind == .loadBalancer ? tr("负载均衡") : node.protocolName.uppercased())
                                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(node.kind == .loadBalancer ? SuperRayBrandPalette.themeBlueLight : .secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(
                                                    Capsule().fill(
                                                        node.kind == .loadBalancer
                                                            ? SuperRayBrandPalette.themeBlueLight.opacity(0.14)
                                                            : AppTheme.subtleFill(for: colorScheme)
                                                    )
                                                )
                                        }

                                        Text(node.address)
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    if let ms = node.latencyMs {
                                        Text("\(ms) ms")
                                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(ms < 150 ? Color.green : (ms < 350 ? Color.orange : Color.red))
                                    }
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .environment(\.isInsideModalOrSubpage, true)
            .navigationTitle(title)
            .inlineNavigationBarIfSupported()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, idealWidth: 540, minHeight: 440, idealHeight: 500)
        #endif
    }
}
