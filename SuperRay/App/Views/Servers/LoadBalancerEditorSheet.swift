import SwiftUI

struct LoadBalancerEditorSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var existingNode: ServerNode? = nil

    @State private var name: String
    @State private var strategy: LoadBalancerStrategy
    @State private var selectedMemberIDs: [UUID]
    @State private var probeIntervalSeconds: Int
    @State private var concurrentFanout: Int
    @State private var memberSearchText: String = ""
    @State private var errorMessage: String?
    @State private var showingQRShowcaseOverlay = false
    @State private var qrOverlayMode: NodeShareExportCardView.ShareChannelMode = .superRayExclusive
    @State private var showingInlineCreateNode = false
    @State private var pendingAutoSelectBaselineIDs: Set<UUID>? = nil

    init(existingNode: ServerNode? = nil) {
        self.existingNode = existingNode
        let cfg = existingNode?.balancerConfig
        _name = State(initialValue: existingNode?.name ?? "")
        _strategy = State(initialValue: cfg?.strategy ?? .concurrentRace)
        _selectedMemberIDs = State(initialValue: cfg?.memberNodeIDs ?? [])
        _probeIntervalSeconds = State(initialValue: cfg?.probeIntervalSeconds ?? 30)
        _concurrentFanout = State(initialValue: cfg?.concurrentFanout ?? 3)
    }

    private var eligibleDirectNodes: [ServerNode] {
        store.directOutboundNodes
    }

    private var filteredCandidateNodes: [ServerNode] {
        let candidates = eligibleDirectNodes
        let query = memberSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return candidates }
        return candidates.filter { node in
            node.name.lowercased().contains(query)
                || node.protocolName.lowercased().contains(query)
                || node.address.lowercased().contains(query)
                || node.groupName.lowercased().contains(query)
        }
    }

    private var validSelectedCount: Int {
        let eligibleIDs = Set(eligibleDirectNodes.map(\.id))
        return selectedMemberIDs.filter { eligibleIDs.contains($0) }.count
    }

    var body: some View {
        AdaptiveModalSheet(
            title: existingNode == nil ? tr("创建负载均衡") : tr("编辑负载均衡"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: tr("保存"),
            isConfirmDisabled: validSelectedCount < 2,
            onConfirm: { saveLoadBalancer() }
        ) {
            CenteredPageScroll {
                if let lbNode = existingNode {
                    NodeShareExportCardView(
                        node: lbNode,
                        showsInlineQRPreview: false,
                        externalMode: $qrOverlayMode,
                        onShowLargeQR: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                showingQRShowcaseOverlay = true
                            }
                        }
                    )
                }

                SurfaceGroup(title: "基本信息") {
                    SurfaceInputRow(
                        title: "负载均衡名称",
                        placeholder: "选填，如：多路并发高速组",
                        text: $name
                    )
                }

                // Placed right below Basic Info so candidate nodes are always visible above the fold!
                memberSelectionSection

                strategySelectionSection

                if strategy == .concurrentRace || strategy == .leastPing || strategy == .leastLoad {
                    strategyParametersSection
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(AppTheme.metaFont)
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 6)
                }
            }
        }
        .sheet(isPresented: $showingInlineCreateNode) {
            ServerDetailSheet(existingNode: nil)
                .environment(store)
        }
        .onChange(of: store.directOutboundNodes.map(\.id)) { _, currentIDs in
            guard let baseline = pendingAutoSelectBaselineIDs else { return }
            let added = currentIDs.filter { !baseline.contains($0) }
            guard !added.isEmpty else { return }
            withAnimation(.easeInOut(duration: 0.16)) {
                // If user only had 1 node previously and hadn't checked it yet, select it alongside the new node
                if baseline.count == 1, let soleExisting = baseline.first, !selectedMemberIDs.contains(soleExisting) {
                    selectedMemberIDs.append(soleExisting)
                }
                for id in added where !selectedMemberIDs.contains(id) {
                    selectedMemberIDs.append(id)
                }
            }
            pendingAutoSelectBaselineIDs = nil
        }
        .overlay {
            if showingQRShowcaseOverlay, let lbNode = existingNode {
                QRCodeLargeShowcaseOverlay(
                    node: lbNode,
                    mode: $qrOverlayMode,
                    onClose: {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                            showingQRShowcaseOverlay = false
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .adaptiveSheetFrame(minWidth: 580, idealWidth: 660, minHeight: 580, idealHeight: 700)
    }

    // MARK: - Direct Single-Node Member Picker (Always Displays Existing Nodes; Strictly Non-Nested)

    private var memberSelectionSection: some View {
        let candidates = eligibleDirectNodes
        let displayedNodes = filteredCandidateNodes

        return SurfaceGroup(
            title: "选择组合节点",
            trailingHeaderText: trFormat("已选 %d / %d 个（至少 2 个）", validSelectedCount, candidates.count),
            footer: "点击列表中的节点即可勾选或取消；负载均衡内部仅支持直通节点，不允许嵌套其他负载均衡。"
        ) {
            if candidates.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(.tertiary)

                    VStack(spacing: 4) {
                        Text(tr("当前暂无可选的普通节点"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)

                        Text(tr("请先添加至少 2 个普通节点以组建负载均衡"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    inlineAddNodeActionPills(currentCandidates: candidates)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
            } else {
                if candidates.count == 1 {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .padding(.top, 1)

                            Text(tr("当前已有 1 个可选节点，可先勾选它并继续添加第 2 个普通节点以保存负载均衡。"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        inlineAddNodeActionPills(currentCandidates: candidates)
                    }
                    .padding(.vertical, 11)

                    SurfaceDivider(leadingInset: 0)
                } else {
                    // Quick selection & add helper bar for 2+ nodes
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Button(trFormat("全选 (%lld)", candidates.count)) {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    selectedMemberIDs = candidates.map(\.id)
                                }
                            }
                            .font(.system(size: 12.5, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            .foregroundStyle(.primary)
                            .buttonStyle(.plain)

                            if candidates.count >= 3 {
                                Button(tr("优选最快 3 个")) {
                                    selectFastestTop(3, from: candidates)
                                }
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5.5)
                                .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                .foregroundStyle(.primary)
                                .buttonStyle(.plain)
                            }

                            Button {
                                pendingAutoSelectBaselineIDs = Set(candidates.map(\.id))
                                showingInlineCreateNode = true
                            } label: {
                                Label(tr("手动创建节点"), systemImage: "plus")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            }
                            .buttonStyle(.plain)

                            if !selectedMemberIDs.isEmpty {
                                Button(tr("清空")) {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        selectedMemberIDs.removeAll()
                                    }
                                }
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5.5)
                                .foregroundStyle(Color.red)
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 10)

                    if candidates.count >= 6 {
                        SurfaceDivider(leadingInset: 0)

                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.secondary)

                            TextField(tr("搜索节点名称、协议或地址"), text: $memberSearchText)
                                .textFieldStyle(.plain)
                                .font(AppTheme.rowTitleFont)

                            if !memberSearchText.isEmpty {
                                Button {
                                    memberSearchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 9)
                    }

                    SurfaceDivider(leadingInset: 0)
                }

                if displayedNodes.isEmpty {
                    Text(tr("未找到匹配的候选节点"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                } else {
                    ForEach(Array(displayedNodes.enumerated()), id: \.element.id) { index, node in
                        if index > 0 {
                            SurfaceDivider(leadingInset: 34)
                        }
                        let isSelected = selectedMemberIDs.contains(node.id)
                        Button {
                            toggleMember(node.id)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(
                                        isSelected
                                            ? SuperRayBrandPalette.themeBlueLight
                                            : Color.secondary.opacity(0.38)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.name)
                                        .font(isSelected ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Text(node.conciseMetadata)
                                        .font(AppTheme.metaFont)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 8)

                                LatencyIndicatorView(
                                    node: node,
                                    isPinging: store.pingingNodeIDs.contains(node.id)
                                )
                            }
                            .padding(.vertical, 10.5)
                            .padding(.horizontal, 6)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.14 : 0.08))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func inlineAddNodeActionPills(currentCandidates: [ServerNode]) -> some View {
        HStack(spacing: 10) {
            Button {
                pendingAutoSelectBaselineIDs = Set(currentCandidates.map(\.id))
                showingInlineCreateNode = true
            } label: {
                Label(tr("手动创建节点"), systemImage: "square.and.pencil")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(SuperRayBrandPalette.themeBlueLight)
                    )
            }
            .buttonStyle(.plain)

            Button {
                pendingAutoSelectBaselineIDs = Set(currentCandidates.map(\.id))
                Task {
                    await store.importFromClipboard()
                }
            } label: {
                Label(tr("从剪贴板导入"), systemImage: "doc.on.clipboard")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                            }
                    )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 4 Professional Load Balancing Strategies

    private var strategySelectionSection: some View {
        SurfaceGroup(
            title: "均衡调度策略",
            footer: "创建后将作为一个独立节点出现在节点列表中，可直接一键连接。"
        ) {
            ForEach(Array(LoadBalancerStrategy.allCases.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    SurfaceDivider(leadingInset: 42)
                }
                let isSelected = strategy == item
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        strategy = item
                    }
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        TonalIconWell(systemImage: item.symbolName, active: isSelected)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(isSelected ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                                .foregroundStyle(.primary)

                            Text(item.subtitle)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(
                                isSelected
                                    ? SuperRayBrandPalette.themeBlueLight
                                    : Color.secondary.opacity(0.32)
                            )
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Strategy-Specific Fine Tuning

    private var strategyParametersSection: some View {
        SurfaceGroup(title: "调度参数") {
            if strategy == .concurrentRace {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("同时请求并发节点数"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("同时发起握手竞速并在多流下载时叠加总带宽"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    AdaptiveStepperRowControl(
                        displayValue: trFormat("%lld 路", concurrentFanout),
                        value: $concurrentFanout,
                        range: 2...6
                    )
                }
                .padding(.vertical, 9)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("后台健康探测周期"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("定期评估各成员节点的实时延迟与丢包负载"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(tr("探测周期"), selection: $probeIntervalSeconds) {
                        Text(tr("15 秒")).tag(15)
                        Text(tr("30 秒")).tag(30)
                        Text(tr("60 秒")).tag(60)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)
            }
        }
    }

    // MARK: - Actions

    private func toggleMember(_ id: UUID) {
        withAnimation(.easeInOut(duration: 0.14)) {
            if let idx = selectedMemberIDs.firstIndex(of: id) {
                selectedMemberIDs.remove(at: idx)
            } else {
                selectedMemberIDs.append(id)
            }
        }
    }

    private func selectFastestTop(_ count: Int, from candidates: [ServerNode]) {
        let sorted = candidates.sorted { lhs, rhs in
            switch (lhs.latencyMs, rhs.latencyMs) {
            case let (l?, r?): return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return lhs.name < rhs.name
            }
        }
        withAnimation(.easeInOut(duration: 0.15)) {
            selectedMemberIDs = Array(sorted.prefix(max(2, count)).map(\.id))
        }
    }

    private func saveLoadBalancer() {
        let cfg = LoadBalancerConfig(
            memberNodeIDs: selectedMemberIDs,
            strategy: strategy,
            probeURL: store.preferences.pingURL,
            probeIntervalSeconds: probeIntervalSeconds,
            concurrentFanout: concurrentFanout
        )
        do {
            try store.addOrUpdateLoadBalancerNode(
                existingID: existingNode?.id,
                name: name,
                config: cfg
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
