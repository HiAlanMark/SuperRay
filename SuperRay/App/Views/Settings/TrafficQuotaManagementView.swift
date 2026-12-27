import SwiftUI

// MARK: - Modal Wrapper for Presenting Traffic Quota Management Anywhere (Menu Bar / Servers / Dashboard)

struct TrafficQuotaManagementSheet: View {
    @Environment(\.dismiss) private var dismiss
    var preselectedNodeID: UUID? = nil

    var body: some View {
        AdaptiveModalSheet(
            title: tr("流量统计与套餐计费"),
            cancelTitle: tr("完成"),
            onCancel: { dismiss() }
        ) {
            TrafficQuotaManagementContent(preselectedNodeID: preselectedNodeID)
        }
        .adaptiveSheetFrame(minWidth: 600, idealWidth: 680, minHeight: 580, idealHeight: 700)
    }
}

// MARK: - Navigation Subpage Wrapper (From SettingsView)

struct TrafficQuotaManagementSubview: View {
    var body: some View {
        TrafficQuotaManagementContent(preselectedNodeID: nil)
            .subpageHeader(tr("流量统计与套餐计费"))
    }
}

// MARK: - Unified Cross-Platform Traffic Metering & Multi-Node Quota Pool Manager

struct TrafficQuotaManagementContent: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var preselectedNodeID: UUID? = nil

    private struct EditorTarget: Identifiable {
        let id = UUID()
        let existingPlan: TrafficQuotaPlan?
        let isGlobal: Bool
        let initialNodeIDs: [UUID]
        let initialSubscriptionID: UUID?
    }

    @State private var editorTarget: EditorTarget?
    @State private var planIDToReset: UUID?
    @State private var didHandleInitialPreselect = false

    var body: some View {
        @Bindable var bindableStore = store
        let globalSnap = store.globalTrafficSnapshot()

        CenteredPageScroll(topPadding: 24, sectionSpacing: 22, bottomPadding: 38) {
            globalHeroOverviewCard(snapshot: globalSnap)

            accountingPreferenceCard(metering: $bindableStore.trafficMetering)

            customPoolsSection

            if !store.nodes.isEmpty {
                perNodeUsageRankingCard
            }
        }
        .onAppear {
            guard !didHandleInitialPreselect, let targetNodeID = preselectedNodeID else { return }
            didHandleInitialPreselect = true
            if let existing = store.trafficMetering.customPlans.first(where: {
                $0.scopeKind == .customNodes && $0.memberNodeIDs.contains(targetNodeID)
            }) {
                editorTarget = EditorTarget(
                    existingPlan: existing,
                    isGlobal: false,
                    initialNodeIDs: existing.memberNodeIDs,
                    initialSubscriptionID: nil
                )
            } else {
                editorTarget = EditorTarget(
                    existingPlan: nil,
                    isGlobal: false,
                    initialNodeIDs: [targetNodeID],
                    initialSubscriptionID: nil
                )
            }
        }
        .sheet(item: $editorTarget) { target in
            TrafficPlanEditorSheet(
                existingPlan: target.existingPlan,
                isGlobalPlan: target.isGlobal,
                initialNodeIDs: target.initialNodeIDs,
                initialSubscriptionID: target.initialSubscriptionID
            ) { savedPlan in
                store.upsertTrafficPlan(savedPlan)
            }
            .environment(store)
        }
        .confirmationDialog(
            tr("确认清零当前计费周期的累计已用流量？"),
            isPresented: Binding(
                get: { planIDToReset != nil },
                set: { if !$0 { planIDToReset = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(tr("清零本周期已用流量"), role: .destructive) {
                if let id = planIDToReset {
                    store.resetTrafficPlanCurrentCycle(id)
                }
                planIDToReset = nil
            }
            Button(tr("取消"), role: .cancel) {
                planIDToReset = nil
            }
        }
    }

    // MARK: - 1. Hero Global Billing Cycle Overview Card

    private func heroBarTint(for snapshot: ResolvedTrafficPlanSnapshot) -> Color {
        if snapshot.isUnlimited { return SuperRayBrandPalette.themeBlueLight }
        if snapshot.usageFraction >= 0.90 { return SuperRayBrandPalette.failureCrimson }
        if snapshot.usageFraction >= 0.75 { return .orange }
        return SuperRayBrandPalette.themeBlueLight
    }

    private func cycleMetaSummary(for snapshot: ResolvedTrafficPlanSnapshot) -> String {
        if let days = snapshot.daysUntilReset {
            return "\(snapshot.cycleDescription) · \(trFormat("剩 %d 天", days))"
        }
        return snapshot.cycleDescription
    }

    private func globalHeroOverviewCard(snapshot: ResolvedTrafficPlanSnapshot) -> some View {
        let tint = heroBarTint(for: snapshot)

        return SurfaceGroup(
            title: "全局总流量与默认周期",
            footer: "记录所有连接消耗的总流量；可设为「无限流量」仅作月度记录，也可设为「有限月度定额」监控总账单。",
            contentPadding: EdgeInsets(top: 18, leading: 20, bottom: 18, trailing: 20)
        ) {
            VStack(alignment: .leading, spacing: 16) {
                // Header Row: Icon Badge + Title/Cycle Subtitle + Quota Mode Pill
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(tint.opacity(colorScheme == .dark ? 0.20 : 0.12))
                            .frame(width: 38, height: 38)
                        Image(systemName: "chart.pie.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                    }

                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(snapshot.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(cycleMetaSummary(for: snapshot))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if snapshot.isUnlimited {
                        Text(tr("无限流量"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.18 : 0.11))
                            )
                    } else {
                        Text("\(snapshot.percentageInt)%")
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(tint.opacity(0.13)))
                    }
                }

                // Hero Usage Metric + Progress Bar + Uplink/Downlink Tiles
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(TrafficFormatter.formatBytes(snapshot.usedBytes))
                            .font(.system(size: 26, weight: .bold, design: .monospaced))
                            .foregroundStyle(.primary)

                        if snapshot.isUnlimited {
                            Text(tr("本周期已消耗"))
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("/ \(TrafficFormatter.formatBytes(snapshot.limitBytes))")
                                .font(.system(size: 14.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 6)

                        if !snapshot.isUnlimited {
                            Text("\(tr("剩余")) \(TrafficFormatter.formatBytes(snapshot.remainingBytes))")
                                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Smooth Capsule Progress Gauge
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.subtleFill(for: colorScheme))

                            if snapshot.isUnlimited {
                                let totalStream = max(1, snapshot.uplinkBytes + snapshot.downlinkBytes)
                                let downShare = snapshot.usedBytes > 0
                                    ? CGFloat(snapshot.downlinkBytes) / CGFloat(totalStream)
                                    : 0
                                if snapshot.usedBytes > 0 {
                                    HStack(spacing: 2) {
                                        Capsule()
                                            .fill(SuperRayBrandPalette.themeBlueLight)
                                            .frame(width: max(10, geo.size.width * max(0.14, downShare * 0.85)))
                                        Capsule()
                                            .fill(Color.teal.opacity(0.85))
                                            .frame(width: max(8, geo.size.width * max(0.08, (1 - downShare) * 0.85)))
                                    }
                                }
                            } else {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [tint, tint.opacity(0.78)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: snapshot.usedBytes > 0 ? max(10, geo.size.width * snapshot.usageFraction) : 0)
                            }
                        }
                    }
                    .frame(height: 8)

                    // Two Symmetric Mini Stat Boxes (Downlink vs Uplink)
                    HStack(spacing: 10) {
                        streamStatPill(
                            icon: "arrow.down",
                            label: tr("累计下行"),
                            bytesText: TrafficFormatter.formatBytes(snapshot.downlinkBytes),
                            iconTint: SuperRayBrandPalette.themeBlueLight
                        )

                        streamStatPill(
                            icon: "arrow.up",
                            label: tr("累计上行"),
                            bytesText: TrafficFormatter.formatBytes(snapshot.uplinkBytes),
                            iconTint: Color.teal
                        )
                    }
                    .padding(.top, 2)
                }

                SurfaceDivider(leadingInset: 0)

                // Clean Action Footer
                HStack(spacing: 10) {
                    Button {
                        editorTarget = EditorTarget(
                            existingPlan: store.trafficMetering.globalPlan,
                            isGlobal: true,
                            initialNodeIDs: [],
                            initialSubscriptionID: nil
                        )
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(tr("设置额度与结算周期"))
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 15)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(SuperRayBrandPalette.themeBlueLight)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .adaptivePointerHover()

                    Button {
                        planIDToReset = store.trafficMetering.globalPlan.id
                    } label: {
                        HStack(spacing: 5.5) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 12, weight: .medium))
                            Text(tr("清零本周期"))
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(.primary.opacity(0.82))
                        .padding(.horizontal, 13)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                }
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .adaptivePointerHover()

                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func streamStatPill(
        icon: String,
        label: String,
        bytesText: String,
        iconTint: Color
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(iconTint)

            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Text(bytesText)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        )
    }

    // MARK: - 1B. Standalone Accounting Rule Card

    private func accountingPreferenceCard(metering: Binding<TrafficMeteringConfiguration>) -> some View {
        SurfaceGroup(contentPadding: EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18)) {
            SurfaceToggleRow(
                title: "仅统计代理出站流量",
                systemImage: "bolt.shield",
                subtitle: "直连分流与局域网互通流量不计入节点套餐额度",
                isOn: metering.countProxyTrafficOnly
            )
            .onChange(of: store.trafficMetering.countProxyTrafficOnly) { _, _ in
                store.savePersistedState()
            }
        }
    }

    // MARK: - 2. Custom Per-Node, Subscription & Multi-Node Shared Quota Pools

    private var customPoolsSection: some View {
        let plans = store.trafficMetering.customPlans

        return SurfaceGroup(
            title: "分节点独立计费与多节点共享流量池",
            trailingHeaderText: plans.isEmpty ? nil : "\(plans.count)",
            footer: "支持为单个节点单独设限，也支持将同一订阅包或多个共享上游额度的节点合并为一个共享总账池，自定义结算日与循环周期。",
            contentPadding: EdgeInsets(top: 8, leading: 18, bottom: 8, trailing: 18)
        ) {
            if plans.isEmpty {
                HStack(alignment: .top, spacing: 13) {
                    TonalIconWell(systemImage: "square.stack.3d.up")
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("尚未创建独立节点或多节点合算套餐"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(tr("若您的多个节点共享同一个上游流量包，或需要按单节点独立统计月度限额，可点击下方创建自定义计费池。"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                    }
                }
                .padding(.vertical, 14)
            } else {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    if index > 0 {
                        SurfaceDivider(leadingInset: 0)
                    }
                    let snap = store.resolveTrafficPlanSnapshot(for: plan)
                    VStack(alignment: .leading, spacing: 13) {
                        TrafficPlanProgressTile(snapshot: snap)

                        HStack(spacing: 8) {
                            Button {
                                editorTarget = EditorTarget(
                                    existingPlan: plan,
                                    isGlobal: false,
                                    initialNodeIDs: plan.memberNodeIDs,
                                    initialSubscriptionID: plan.subscriptionID
                                )
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 11.5, weight: .medium))
                                    Text(tr("编辑套餐与节点"))
                                        .font(.system(size: 12.5, weight: .medium))
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                                        }
                                )
                                .foregroundStyle(.primary)
                            }
                            .buttonStyle(.plain)
                            .adaptivePointerHover()

                            Button {
                                planIDToReset = plan.id
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.system(size: 11.5, weight: .medium))
                                    Text(tr("重置本周期"))
                                        .font(.system(size: 12.5, weight: .medium))
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                )
                                .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .adaptivePointerHover()

                            Spacer()

                            Button(role: .destructive) {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    store.deleteTrafficPlan(plan.id)
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(SuperRayBrandPalette.failureCrimson)
                                    .frame(width: 30, height: 30)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                            .fill(SuperRayBrandPalette.failureCrimson.opacity(0.10))
                                    )
                            }
                            .buttonStyle(.plain)
                            .adaptivePointerHover()
                        }
                    }
                    .padding(.vertical, 13)
                }
            }

            SurfaceDivider(leadingInset: 0)

            Button {
                editorTarget = EditorTarget(
                    existingPlan: nil,
                    isGlobal: false,
                    initialNodeIDs: store.selectedNode.map { [$0.id] } ?? [],
                    initialSubscriptionID: store.subscriptions.first?.id
                )
            } label: {
                HStack(spacing: 13) {
                    TonalIconWell(systemImage: "plus", active: true)
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(tr("新建单节点或多节点合算流量套餐"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(tr("自由选择按单节点、多节点组合或整个订阅包合算周期流量"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 12.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .adaptivePointerHover()
        }
    }

    // MARK: - 3. Per-Node Traffic Consumption Breakdown

    private var perNodeUsageRankingCard: some View {
        let rankedNodes = store.nodes.sorted { lhs, rhs in
            let lb = store.recordedCycleBytes(for: lhs.id)
            let rb = store.recordedCycleBytes(for: rhs.id)
            if lb != rb { return lb > rb }
            return lhs.name < rhs.name
        }

        return SurfaceGroup(
            title: "本周期各节点流量明细",
            trailingHeaderText: "\(rankedNodes.count)",
            contentPadding: EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18)
        ) {
            ForEach(Array(rankedNodes.prefix(20).enumerated()), id: \.element.id) { index, node in
                if index > 0 {
                    SurfaceDivider(leadingInset: 42)
                }
                let entry = store.trafficMetering.perNodeCycleUsage[node.id.uuidString] ?? NodeTrafficUsageEntry()
                let existingCustomPlan = store.trafficMetering.customPlans.first(where: {
                    $0.scopeKind == .customNodes && $0.memberNodeIDs.contains(node.id)
                })

                HStack(spacing: 12) {
                    TonalIconWell(
                        systemImage: node.kind == .loadBalancer
                            ? "point.3.connected.trianglepath.dotted"
                            : "server.rack"
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(node.name)
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text("↓ \(TrafficFormatter.formatBytes(entry.downlinkBytes))   ↑ \(TrafficFormatter.formatBytes(entry.uplinkBytes))")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 10)

                    Text(TrafficFormatter.formatBytes(entry.totalBytes))
                        .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(entry.totalBytes > 0 ? .primary : .tertiary)

                    Button {
                        editorTarget = EditorTarget(
                            existingPlan: existingCustomPlan,
                            isGlobal: false,
                            initialNodeIDs: [node.id],
                            initialSubscriptionID: nil
                        )
                    } label: {
                        Text(tr("设套餐"))
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(
                                Capsule().fill(
                                    existingCustomPlan != nil
                                        ? SuperRayBrandPalette.themeBlueLight.opacity(0.14)
                                        : AppTheme.subtleFill(for: colorScheme)
                                )
                            )
                            .foregroundStyle(existingCustomPlan != nil ? SuperRayBrandPalette.themeBlueLight : .primary)
                    }
                    .buttonStyle(.plain)
                    .adaptivePointerHover()
                }
                .padding(.vertical, 11)
            }
        }
    }
}

// MARK: - Reusable Concentric Traffic Progress Tile

struct TrafficPlanProgressTile: View {
    let snapshot: ResolvedTrafficPlanSnapshot
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var barTint: Color {
        if snapshot.isUnlimited {
            return SuperRayBrandPalette.themeBlueLight
        }
        let r = snapshot.usageFraction
        if r >= 0.90 { return SuperRayBrandPalette.failureCrimson }
        if r >= 0.75 { return .orange }
        return SuperRayBrandPalette.themeBlueLight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 7.5 : 10.5) {
            HStack(alignment: .center, spacing: 8) {
                Text(snapshot.title)
                    .font(.system(size: compact ? 12.5 : 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(snapshot.scopeLabel)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))

                Spacer(minLength: 4)

                if snapshot.isUnlimited {
                    Text(tr("无限流量"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))
                } else {
                    Text("\(snapshot.percentageInt)%")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(barTint)
                }
            }

            // Main Figures Row
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(TrafficFormatter.formatBytes(snapshot.usedBytes))
                    .font(.system(size: compact ? 16 : 21, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)

                if snapshot.isUnlimited {
                    Text("· \(tr("本周期已消耗"))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    Text("/ \(TrafficFormatter.formatBytes(snapshot.limitBytes))")
                        .font(.system(size: compact ? 12.5 : 13.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                if !snapshot.isUnlimited {
                    Text("\(tr("剩余")) \(TrafficFormatter.formatBytes(snapshot.remainingBytes))")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            // Liquid Glass Progress / Uplink-Downlink Stream Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AppTheme.subtleFill(for: colorScheme))

                    if snapshot.isUnlimited {
                        let totalStream = max(1, snapshot.uplinkBytes + snapshot.downlinkBytes)
                        let downShare = snapshot.usedBytes > 0
                            ? CGFloat(snapshot.downlinkBytes) / CGFloat(totalStream)
                            : 0
                        if snapshot.usedBytes > 0 {
                            HStack(spacing: 1.5) {
                                Capsule()
                                    .fill(SuperRayBrandPalette.themeBlueLight)
                                    .frame(width: max(8, geo.size.width * max(0.12, downShare * 0.85)))
                                Capsule()
                                    .fill(Color.teal.opacity(0.85))
                                    .frame(width: max(6, geo.size.width * max(0.06, (1 - downShare) * 0.85)))
                            }
                        }
                    } else {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [barTint, barTint.opacity(0.78)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: snapshot.usedBytes > 0 ? max(8, geo.size.width * snapshot.usageFraction) : 0)
                    }
                }
            }
            .frame(height: compact ? 5.5 : 7.5)

            // Bottom Meta: Download/Upload Breakdown & Cycle Reset Countdown
            HStack(spacing: 10) {
                Text("↓ \(TrafficFormatter.formatBytes(snapshot.downlinkBytes))   ↑ \(TrafficFormatter.formatBytes(snapshot.uplinkBytes))")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.tertiary)

                Spacer(minLength: 4)

                if let days = snapshot.daysUntilReset {
                    Text("\(snapshot.cycleDescription) · \(trFormat("剩 %d 天", days))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                } else {
                    Text(snapshot.cycleDescription)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Full Visual Traffic Plan & Multi-Node Billing Pool Editor Sheet

struct TrafficPlanEditorSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let existingPlan: TrafficQuotaPlan?
    let isGlobalPlan: Bool
    var onSave: (TrafficQuotaPlan) -> Void

    @State private var name: String
    @State private var scopeKind: TrafficQuotaScopeKind
    @State private var selectedSubscriptionID: UUID?
    @State private var selectedNodeIDs: Set<UUID>
    @State private var isUnlimited: Bool
    @State private var quotaAmountText: String
    @State private var quotaUnit: TrafficQuotaUnit
    @State private var calibratedUsedGBText: String
    @State private var syncUpstreamSubscriptionUsage: Bool
    @State private var cycleType: TrafficBillingCycleType
    @State private var billingDayOfMonth: Int
    @State private var rollingCycleDays: Int
    @State private var cycleAnchorDate: Date
    @State private var autoPauseOnExhaustion: Bool
    @State private var nodeSearchText: String = ""

    init(
        existingPlan: TrafficQuotaPlan?,
        isGlobalPlan: Bool,
        initialNodeIDs: [UUID] = [],
        initialSubscriptionID: UUID? = nil,
        onSave: @escaping (TrafficQuotaPlan) -> Void
    ) {
        self.existingPlan = existingPlan
        self.isGlobalPlan = isGlobalPlan
        self.onSave = onSave

        let defaultScope: TrafficQuotaScopeKind = isGlobalPlan ? .allNodes : (existingPlan?.scopeKind ?? .customNodes)
        let limitBytes = existingPlan?.quotaLimitBytes ?? (200 * 1024 * 1024 * 1024)
        let defaultUnit: TrafficQuotaUnit = (limitBytes >= 1024 * 1024 * 1024 * 1024 && limitBytes % (1024 * 1024 * 1024 * 1024) == 0) ? .tb : .gb

        _name = State(initialValue: existingPlan?.name ?? "")
        _scopeKind = State(initialValue: defaultScope)
        _selectedSubscriptionID = State(initialValue: existingPlan?.subscriptionID ?? initialSubscriptionID)
        _selectedNodeIDs = State(initialValue: Set(existingPlan?.memberNodeIDs ?? initialNodeIDs))
        _isUnlimited = State(initialValue: existingPlan?.isUnlimited ?? (isGlobalPlan ? true : false))
        _quotaUnit = State(initialValue: defaultUnit)
        _quotaAmountText = State(initialValue: TrafficFormatter.formatGigabytesInput(limitBytes, unit: defaultUnit))

        let existingOffset = existingPlan?.manualUsedOffsetBytes ?? 0
        _calibratedUsedGBText = State(
            initialValue: existingOffset > 0
                ? TrafficFormatter.formatGigabytesInput(existingOffset, unit: .gb)
                : ""
        )
        _syncUpstreamSubscriptionUsage = State(initialValue: existingPlan?.syncUpstreamSubscriptionUsage ?? true)
        _cycleType = State(initialValue: existingPlan?.cycleType ?? .monthlyDay)
        _billingDayOfMonth = State(initialValue: existingPlan?.billingDayOfMonth ?? 1)
        _rollingCycleDays = State(initialValue: existingPlan?.rollingCycleDays ?? 30)
        _cycleAnchorDate = State(initialValue: existingPlan?.cycleAnchorDate ?? Date())
        _autoPauseOnExhaustion = State(initialValue: existingPlan?.autoPauseOnExhaustion ?? false)
    }

    private var canSave: Bool {
        if !isGlobalPlan {
            if scopeKind == .customNodes && selectedNodeIDs.isEmpty { return false }
            if scopeKind == .subscription && selectedSubscriptionID == nil { return false }
        }
        if !isUnlimited {
            guard let val = Double(quotaAmountText.trimmingCharacters(in: .whitespaces)), val > 0 else {
                return false
            }
        }
        return true
    }

    var body: some View {
        AdaptiveModalSheet(
            title: isGlobalPlan
                ? tr("设置全局流量与结算周期")
                : (existingPlan == nil ? tr("新建流量计费套餐") : tr("编辑流量计费套餐")),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: tr("保存"),
            isConfirmDisabled: !canSave,
            onConfirm: saveAndDismiss
        ) {
            CenteredPageScroll(topPadding: 24, sectionSpacing: 22, bottomPadding: 36) {
                if !isGlobalPlan {
                    scopeAndTargetSelectionSection
                }

                quotaModeAndLimitSection

                billingCycleSection

                calibrationSection
            }
        }
        .adaptiveSheetFrame(minWidth: 560, idealWidth: 640, minHeight: 560, idealHeight: 690)
    }

    // MARK: - Scope & Multi-Node / Subscription Selection

    private var scopeAndTargetSelectionSection: some View {
        SurfaceGroup(
            title: "计费范围与归属节点",
            footer: scopeKind == .customNodes
                ? "只勾选 1 个节点即为「单节点独立计费」；勾选多个节点即代表这些节点共享同一个上游流量包、合并算总账。"
                : "该订阅下的全部节点（含后续更新新增的节点）将自动归入同一个共享流量池。",
            contentPadding: EdgeInsets(top: 8, leading: 18, bottom: 10, trailing: 18)
        ) {
            SurfaceInputRow(
                title: "套餐名称",
                placeholder: suggestedPlanName,
                text: $name
            )

            SurfaceDivider(leadingInset: 0)

            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(tr("计费归属方式"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    Picker(tr("计费归属方式"), selection: $scopeKind) {
                        Text(TrafficQuotaScopeKind.customNodes.title).tag(TrafficQuotaScopeKind.customNodes)
                        if !store.subscriptions.isEmpty {
                            Text(TrafficQuotaScopeKind.subscription.title).tag(TrafficQuotaScopeKind.subscription)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("计费归属方式"))
                        .font(AppTheme.rowTitleFont)
                    Picker(tr("计费归属方式"), selection: $scopeKind) {
                        Text(TrafficQuotaScopeKind.customNodes.title).tag(TrafficQuotaScopeKind.customNodes)
                        if !store.subscriptions.isEmpty {
                            Text(TrafficQuotaScopeKind.subscription.title).tag(TrafficQuotaScopeKind.subscription)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }
            .padding(.vertical, 11)

            SurfaceDivider(leadingInset: 0)

            if scopeKind == .subscription {
                HStack {
                    Text(tr("绑定订阅包"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    Picker(tr("绑定订阅包"), selection: $selectedSubscriptionID) {
                        ForEach(store.subscriptions) { sub in
                            Text(sub.name).tag(Optional(sub.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.vertical, 11)

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "自动结合订阅上游已用流量",
                    systemImage: "arrow.triangle.2.circlepath",
                    subtitle: "读取订阅接口返回的已用流量并实时叠加本地连接增量",
                    isOn: $syncUpstreamSubscriptionUsage
                )
            } else {
                nodeMultiSelectChecklist
            }
        }
    }

    private var filteredCandidateNodes: [ServerNode] {
        let q = nodeSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.nodes }
        return store.nodes.filter {
            $0.name.lowercased().contains(q)
                || $0.protocolName.lowercased().contains(q)
                || $0.address.lowercased().contains(q)
        }
    }

    private var nodeMultiSelectChecklist: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(
                    selectedNodeIDs.count <= 1
                        ? trFormat("已选 %d 个节点（单节点独立计费）", selectedNodeIDs.count)
                        : trFormat("已选 %d 个节点（多节点合并算总账）", selectedNodeIDs.count)
                )
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)

                Spacer()

                if !store.nodes.isEmpty {
                    Button(selectedNodeIDs.count == store.nodes.count ? tr("清空") : tr("全选")) {
                        if selectedNodeIDs.count == store.nodes.count {
                            selectedNodeIDs.removeAll()
                        } else {
                            selectedNodeIDs = Set(store.nodes.map(\.id))
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 10)

            if store.nodes.count >= 6 {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    TextField(tr("搜索要加入流量池的节点"), text: $nodeSearchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7.5)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )
            }

            if store.nodes.isEmpty {
                Text(tr("当前尚未导入任何服务器节点，请先在节点页新增或导入节点。"))
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredCandidateNodes) { node in
                            let checked = selectedNodeIDs.contains(node.id)
                            Button {
                                if checked {
                                    selectedNodeIDs.remove(node.id)
                                } else {
                                    selectedNodeIDs.insert(node.id)
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 18))
                                        .foregroundStyle(checked ? SuperRayBrandPalette.themeBlueLight : .secondary.opacity(0.35))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(node.name)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(node.protocolName) · \(node.address)")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                        .fill(checked ? SuperRayBrandPalette.themeBlueLight.opacity(0.11) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
                .frame(minHeight: 120, maxHeight: 210)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme).opacity(0.75))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                        }
                )
            }
        }
        .padding(.bottom, 6)
    }

    // MARK: - Unlimited vs Limited Monthly/Periodic Quota

    private var quotaModeAndLimitSection: some View {
        SurfaceGroup(
            title: "流量额度设置",
            footer: isUnlimited
                ? "无限流量模式下不设上限，系统会持续精准统计当前计费周期内的累计上传、下载与总消耗流量。"
                : "设置当前计费周期的可用总流量上限，实时计算剩余流量与使用百分比。",
            contentPadding: EdgeInsets(top: 12, leading: 18, bottom: 12, trailing: 18)
        ) {
            // Custom Concentric Segmented Pill Bar (Consistent across iOS, iPadOS & macOS, Zero Text Drift!)
            HStack(spacing: 4) {
                quotaTypeSegmentButton(title: tr("无限流量"), icon: "infinity", selected: isUnlimited) {
                    isUnlimited = true
                }
                quotaTypeSegmentButton(title: tr("有限定额套餐"), icon: "chart.pie.fill", selected: !isUnlimited) {
                    isUnlimited = false
                }
            }
            .padding(3.5)
            .background(
                RoundedRectangle(cornerRadius: 12.5, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            )
            .padding(.vertical, 4)

            if !isUnlimited {
                SurfaceDivider(leadingInset: 0)
                    .padding(.top, 10)

                // Input Row + Quick Preset Chips Grouped Cleanly
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Text(tr("周期总流量上限"))
                            .font(AppTheme.rowTitleFont)

                        Spacer(minLength: 10)

                        TextField("200", text: $quotaAmountText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .multilineTextAlignment(.trailing)
                            .applyKeyboardKind(.number)
                            .padding(.horizontal, 12)
                            .frame(width: 102, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            )

                        // Matching 34pt Concentric GB / TB Unit Switcher
                        HStack(spacing: 2.5) {
                            ForEach(TrafficQuotaUnit.allCases) { unit in
                                let activeUnit = quotaUnit == unit
                                Button {
                                    quotaUnit = unit
                                } label: {
                                    Text(unit.rawValue)
                                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(activeUnit ? .primary : .secondary)
                                        .frame(width: 38, height: 28)
                                        .background {
                                            if activeUnit {
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                                    .overlay {
                                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                                    }
                                            }
                                        }
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(
                            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([("50", TrafficQuotaUnit.gb), ("100", .gb), ("200", .gb), ("500", .gb), ("1", .tb), ("2", .tb)], id: \.0) { amount, unit in
                                let active = quotaAmountText == amount && quotaUnit == unit
                                Button {
                                    quotaAmountText = amount
                                    quotaUnit = unit
                                } label: {
                                    Text("\(amount) \(unit.rawValue)")
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .padding(.horizontal, 12)
                                        .frame(height: 29)
                                        .background(
                                            Capsule().fill(
                                                active
                                                    ? SuperRayBrandPalette.themeBlueLight
                                                    : AppTheme.subtleFill(for: colorScheme)
                                            )
                                        )
                                        .foregroundStyle(active ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.vertical, 12)

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "流量耗尽时自动暂停连接",
                    systemImage: "pause.circle",
                    subtitle: "已用流量达到 100% 时自动暂停代理，避免超额扣费",
                    isOn: $autoPauseOnExhaustion
                )
                .padding(.top, 2)
            }
        }
    }

    private func quotaTypeSegmentButton(
        title: String,
        icon: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .medium))
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 33)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                        }
                        .shadow(
                            color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.05),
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

    // MARK: - Custom Billing Cycle Rule

    private var billingCycleSection: some View {
        SurfaceGroup(
            title: "计算周期与自动重置规则",
            footer: cycleType == .monthlyDay
                ? "每到指定结算日零点自动开启新周期并清零上一周期累计值（如设 31 日，遇小月自动在月末最后一天结算）。"
                : (cycleType == .rollingDays ? "从起始计费日起每满指定天数自动滚动进入下一计费周期。" : "不按时间自动清零，适合一次性买断的长期流量包。"),
            contentPadding: EdgeInsets(top: 8, leading: 18, bottom: 8, trailing: 18)
        ) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(tr("计费周期类型"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    Picker(tr("计费周期类型"), selection: $cycleType) {
                        ForEach(TrafficBillingCycleType.allCases) { ct in
                            Text(ct.title).tag(ct)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("计费周期类型"))
                        .font(AppTheme.rowTitleFont)
                    Picker(tr("计费周期类型"), selection: $cycleType) {
                        ForEach(TrafficBillingCycleType.allCases) { ct in
                            Text(ct.title).tag(ct)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }
            .padding(.vertical, 11)

            if cycleType == .monthlyDay {
                SurfaceDivider(leadingInset: 0)
                HStack {
                    Text(tr("每月结算重置日"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    Picker(tr("每月结算重置日"), selection: $billingDayOfMonth) {
                        ForEach(1...31, id: \.self) { day in
                            Text(trFormat("每月 %d 日", day)).tag(day)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 11)
            } else if cycleType == .rollingDays {
                SurfaceDivider(leadingInset: 0)

                VStack(alignment: .leading, spacing: 11) {
                    HStack {
                        Text(tr("循环天数"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        AdaptiveStepperRowControl(
                            displayValue: trFormat("每 %d 天", rollingCycleDays),
                            value: $rollingCycleDays,
                            range: 1...365
                        )
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([7, 15, 30, 60, 90, 365], id: \.self) { d in
                                let active = rollingCycleDays == d
                                Button {
                                    rollingCycleDays = d
                                } label: {
                                    Text(trFormat("%d 天", d))
                                        .font(.system(size: 12, weight: .medium))
                                        .padding(.horizontal, 12)
                                        .frame(height: 28)
                                        .background(
                                            Capsule().fill(active ? SuperRayBrandPalette.themeBlueLight : AppTheme.subtleFill(for: colorScheme))
                                        )
                                        .foregroundStyle(active ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.vertical, 11)

                SurfaceDivider(leadingInset: 0)

                DatePicker(
                    tr("周期起始日期"),
                    selection: $cycleAnchorDate,
                    displayedComponents: [.date]
                )
                .font(AppTheme.rowTitleFont)
                .padding(.vertical, 11)
            }
        }
    }

    // MARK: - Initial / Calibrated Used Traffic

    private var calibrationSection: some View {
        SurfaceGroup(
            title: "本周期已用流量校准（选填）",
            footer: "若本周期内在其他客户端或上游账单已产生流量消耗，可填入校准基数（GB），系统将在此基础上继续累加实时消耗。",
            contentPadding: EdgeInsets(top: 8, leading: 18, bottom: 8, trailing: 18)
        ) {
            HStack(spacing: 10) {
                Text(tr("初始已用流量基数"))
                    .font(AppTheme.rowTitleFont)

                Spacer(minLength: 10)

                TextField("0", text: $calibratedUsedGBText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14.5, weight: .medium, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    .applyKeyboardKind(.number)
                    .padding(.horizontal, 12)
                    .frame(width: 106, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )

                Text("GB")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 9)
        }
    }

    private var suggestedPlanName: String {
        if isGlobalPlan {
            return tr("全局周期总流量")
        }
        if scopeKind == .subscription,
           let subID = selectedSubscriptionID,
           let sub = store.subscriptions.first(where: { $0.id == subID }) {
            return "\(sub.name) \(tr("流量池"))"
        }
        let chosenNodes = store.nodes.filter { selectedNodeIDs.contains($0.id) }
        if chosenNodes.count == 1, let first = chosenNodes.first {
            return first.name
        } else if chosenNodes.count > 1, let first = chosenNodes.first {
            return trFormat("%@ 等 %d 节点合算池", first.name, chosenNodes.count)
        }
        return tr("自定义流量套餐")
    }

    private func saveAndDismiss() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? suggestedPlanName
            : name.trimmingCharacters(in: .whitespacesAndNewlines)

        let parsedQuota = Double(quotaAmountText.trimmingCharacters(in: .whitespaces)) ?? 200
        let limitBytes = isUnlimited
            ? (existingPlan?.quotaLimitBytes ?? 200 * 1024 * 1024 * 1024)
            : Int64((parsedQuota * Double(quotaUnit.bytesMultiplier)).rounded())

        let parsedOffsetGB = Double(calibratedUsedGBText.trimmingCharacters(in: .whitespaces)) ?? 0
        let offsetBytes = max(0, Int64((parsedOffsetGB * Double(TrafficQuotaUnit.gb.bytesMultiplier)).rounded()))

        let window = TrafficQuotaPlan.computeWindow(
            now: Date(),
            cycleType: cycleType,
            billingDay: billingDayOfMonth,
            rollingDays: rollingCycleDays,
            anchorDate: cycleAnchorDate
        )

        let plan = TrafficQuotaPlan(
            id: existingPlan?.id ?? UUID(),
            name: isGlobalPlan ? "全局月度流量" : cleanName,
            scopeKind: isGlobalPlan ? .allNodes : scopeKind,
            subscriptionID: scopeKind == .subscription ? selectedSubscriptionID : nil,
            memberNodeIDs: scopeKind == .customNodes ? Array(selectedNodeIDs) : [],
            isUnlimited: isUnlimited,
            quotaLimitBytes: max(0, limitBytes),
            manualUsedOffsetBytes: offsetBytes,
            syncUpstreamSubscriptionUsage: syncUpstreamSubscriptionUsage,
            cycleType: cycleType,
            billingDayOfMonth: billingDayOfMonth,
            rollingCycleDays: rollingCycleDays,
            cycleAnchorDate: cycleAnchorDate,
            trackedPeriodStart: window.start,
            recordedUplinkBytes: existingPlan?.recordedUplinkBytes ?? 0,
            recordedDownlinkBytes: existingPlan?.recordedDownlinkBytes ?? 0,
            autoPauseOnExhaustion: autoPauseOnExhaustion
        )
        onSave(plan)
        dismiss()
    }
}
