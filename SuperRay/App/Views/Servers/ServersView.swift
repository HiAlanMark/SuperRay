import SwiftUI
import UniformTypeIdentifiers

struct ServersView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var searchText = ""
    @State private var favoritesOnly = false
    @State private var balancersOnly = false
    @State private var selectedSubscriptionFilter: UUID?

    @State private var editingNode: ServerNode?
    @State private var sharingNode: ServerNode?
    @State private var creatingManualNode = false
    @State private var editingLoadBalancerNode: ServerNode?
    @State private var creatingLoadBalancer = false
    @State private var editingSubscription: SubscriptionSource?
    @State private var creatingSubscription = false
    @State private var showingQRScanner = false
    @State private var macQRScanFallbackState: QRScannerSheet.MacScreenQRScanOutcomeState?
    @State private var showingPasteDialog = false
    @State private var showingFileImporter = false
    @State private var manualShareInput = ""
    @State private var nodesContainerWidth: CGFloat = 393
    @State private var trafficPlanTargetNodeID: UUID?
    @State private var showingTrafficPlanSheet = false

    var body: some View {
        NavigationStack {
            let visibleNodes = store.sortedNodes(
                searchText: searchText,
                favoritesOnly: favoritesOnly,
                subscriptionFilter: selectedSubscriptionFilter
            ).filter { !balancersOnly || $0.kind == .loadBalancer }

            Group {
                if store.nodes.isEmpty && store.subscriptions.isEmpty {
                    bespokeEmptyWorkspace
                } else {
                    CenteredPageScroll {
                        #if os(macOS)
                        macServersOverviewHeader(visibleNodes: visibleNodes)
                        #endif

                        filterPillStrip

                        if !store.subscriptions.isEmpty && searchText.isEmpty && !favoritesOnly {
                            subscriptionsCard
                        }

                        nodesCard(visibleNodes: visibleNodes)
                    }
                }
            }
            .rootPageTitle("节点")
            .inlineNavigationBarIfSupported()
            #if os(iOS)
            .searchable(text: $searchText, prompt: Text(tr("搜索节点、域名或协议")))
            .toolbar {
                ToolbarItem(placement: AppToolbarPlacement.leading) {
                    Button {
                        HapticsManager.playLightTap()
                        if store.isPinging {
                            store.cancelPing()
                        } else {
                            store.pingNodes(visibleNodes)
                        }
                    } label: {
                        SpeedTestIconView(
                            size: 20,
                            isTesting: store.isPinging,
                            isDisabled: visibleNodes.isEmpty && !store.isPinging
                        )
                    }
                    .disabled(visibleNodes.isEmpty && !store.isPinging)
                    .accessibilityLabel(store.isPinging ? tr("停止测速") : tr("批量测速"))
                }

                ToolbarItemGroup(placement: AppToolbarPlacement.trailing) {
                    if !store.nodes.isEmpty {
                        sortMenuButton
                    }

                    addResourceMenu
                }
            }
            #endif
            .sheet(item: $editingNode) { node in
                ServerDetailSheet(existingNode: node)
            }
            .sheet(item: $sharingNode) { node in
                NodeShareExportSheet(node: node)
            }
            .sheet(isPresented: $creatingManualNode) {
                ServerDetailSheet(existingNode: nil)
            }
            .sheet(isPresented: $creatingLoadBalancer) {
                LoadBalancerEditorSheet(existingNode: nil)
                    .environment(store)
            }
            .sheet(item: $editingLoadBalancerNode) { lbNode in
                LoadBalancerEditorSheet(existingNode: lbNode)
                    .environment(store)
            }
            .sheet(item: $editingSubscription) { sub in
                SubscriptionSheet(existingSource: sub)
            }
            .sheet(isPresented: $creatingSubscription) {
                SubscriptionSheet(existingSource: nil)
            }
            .sheet(isPresented: $showingQRScanner) {
                QRScannerSheet(
                    autoScanMacScreenOnAppear: macQRScanFallbackState == nil,
                    initialMacOutcome: macQRScanFallbackState
                ) { scannedText in
                    Task {
                        await store.importScannedQRText(scannedText)
                    }
                }
            }
            .sheet(isPresented: $showingPasteDialog) {
                pasteImportSheet
            }
            .sheet(isPresented: $showingTrafficPlanSheet) {
                TrafficQuotaManagementSheet(preselectedNodeID: trafficPlanTargetNodeID)
                    .environment(store)
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.superRayPackage, .json, .plainText, .data],
                allowsMultipleSelection: false
            ) { result in
                if case let .success(urls) = result, let first = urls.first {
                    Task {
                        await store.importFromLocalFileURL(first)
                    }
                }
            }
            .dropDestination(for: String.self) { droppedStrings, _ in
                let combined = droppedStrings
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")
                guard !combined.isEmpty else { return false }
                Task {
                    if !combined.contains("\n"),
                       (combined.lowercased().hasPrefix("https://") || combined.lowercased().hasPrefix("http://")) {
                        let host = URL(string: combined)?.host ?? tr("订阅源")
                        await store.addOrUpdateSubscription(SubscriptionSource(name: host, url: combined), refreshNow: true)
                    } else {
                        await store.importShareText(combined)
                    }
                }
                return true
            }
        }
    }

    // MARK: - Bespoke ChatGPT-Caliber Onboarding Workspace

    #if os(macOS)
    private func macServersOverviewHeader(visibleNodes: [ServerNode]) -> some View {
        let reachableCount = store.nodes.filter { $0.latencyMs != nil }.count
        let bestLatency = store.nodes.compactMap(\.latencyMs).min()
        let lbCount = store.nodes.filter { $0.kind == .loadBalancer }.count

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                // Standalone Top-Left Batch Speed Test Control
                Button {
                    if store.isPinging {
                        store.cancelPing()
                    } else {
                        store.pingNodes(visibleNodes)
                    }
                } label: {
                    HStack(spacing: 6) {
                        SpeedTestIconView(
                            size: 18,
                            isTesting: store.isPinging,
                            isDisabled: visibleNodes.isEmpty && !store.isPinging
                        )
                        Text(store.isPinging ? tr("停止测速") : tr("批量测速"))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(visibleNodes.isEmpty && !store.isPinging ? .tertiary : .primary)
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(AppTheme.elevatedCardFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )
                }
                .buttonStyle(.plain)
                .disabled(visibleNodes.isEmpty && !store.isPinging)

                Spacer(minLength: 16)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField(tr("搜索节点、域名或协议"), text: $searchText)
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
                .padding(.horizontal, 12)
                .frame(height: 36)
                .frame(minWidth: 210, maxWidth: 290)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                        }
                )

                sortMenuControl
                addResourceControl
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    macSummaryTile(title: tr("节点总数"), value: "\(store.nodes.count)").frame(minWidth: 145)
                    macSummaryTile(title: tr("已测速可达"), value: "\(reachableCount)").frame(minWidth: 145)
                    macSummaryTile(title: tr("最佳响应"), value: bestLatency.map { "\($0) ms" } ?? "—").frame(minWidth: 145)
                    macSummaryTile(title: tr("负载均衡 / 订阅"), value: "\(lbCount) / \(store.subscriptions.count)").frame(minWidth: 145)
                }

                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        macSummaryTile(title: tr("节点总数"), value: "\(store.nodes.count)")
                        macSummaryTile(title: tr("已测速可达"), value: "\(reachableCount)")
                    }
                    HStack(spacing: 12) {
                        macSummaryTile(title: tr("最佳响应"), value: bestLatency.map { "\($0) ms" } ?? "—")
                        macSummaryTile(title: tr("负载均衡 / 订阅"), value: "\(lbCount) / \(store.subscriptions.count)")
                    }
                }
            }
        }
    }

    private func macSummaryTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                }
        }
    }
    #endif

    private var bespokeEmptyWorkspace: some View {
        let isCompactH = verticalSizeClass == .compact
        return CenteredPageScroll {
            VStack(spacing: isCompactH ? 10 : 16) {
                ZStack {
                    Circle()
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .frame(width: isCompactH ? 68 : 88, height: isCompactH ? 68 : 88)

                    Image(systemName: "server.rack")
                        .font(.system(size: isCompactH ? 22 : 28, weight: .light))
                        .foregroundStyle(.primary)
                        .frame(width: isCompactH ? 50 : 64, height: isCompactH ? 50 : 64)
                        .glassEffect(.regular, in: .circle)
                }
                .padding(.top, isCompactH ? 6 : 28)

                VStack(spacing: 6) {
                    Text(tr("添加或创建你的第一个节点"))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text(tr("支持全协议手动填写参数，或一键导入 VLESS、Reality、VMess、Trojan、Hysteria2、WireGuard、Shadowsocks 链接与订阅"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8)

            SurfaceGroup(title: "创建与导入节点") {
                onboardingActionRow(
                    title: "手动创建节点",
                    subtitle: "按协议手动填写基础或高级参数，内置每项参数说明指引",
                    icon: "square.and.pencil"
                ) {
                    creatingManualNode = true
                }

                SurfaceDivider()

                onboardingActionRow(
                    title: "从剪贴板一键解析",
                    subtitle: "自动识别已复制的分享链接、订阅 URL 或 JSON",
                    icon: "doc.on.clipboard"
                ) {
                    Task { await store.importFromClipboard() }
                }

                SurfaceDivider()

                onboardingActionRow(
                    title: "添加订阅源链接",
                    subtitle: "支持流量配额展示、定时同步与 Age 私钥解密",
                    icon: "dot.radiowaves.left.and.right"
                ) {
                    creatingSubscription = true
                }

                SurfaceDivider()

                #if os(macOS)
                onboardingActionRow(
                    title: "扫描屏幕二维码",
                    subtitle: "自动识别当前电脑屏幕任意网页或窗口中的二维码",
                    icon: "qrcode.viewfinder"
                ) {
                    triggerQRScanAction()
                }
                #else
                onboardingActionRow(
                    title: "扫描或从相册识别二维码",
                    subtitle: "调用摄像头实时扫码，或从相册选取二维码截图",
                    icon: "qrcode.viewfinder"
                ) {
                    triggerQRScanAction()
                }
                #endif

                SurfaceDivider()

                onboardingActionRow(
                    title: "从本地文件导入配置",
                    subtitle: "支持导入 .txt 节点列表、JSON 配置或备份归档",
                    icon: "folder.badge.plus"
                ) {
                    showingFileImporter = true
                }
            }
        }
    }

    private func onboardingActionRow(
        title: String,
        subtitle: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                AppleRowLabel(title: title, systemImage: icon, subtitle: subtitle)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - ChatGPT-Style Monochrome Category Filter Pills

    private var filterPillStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(
                    title: trFormat("全部 %d", store.nodes.count),
                    isSelected: !favoritesOnly && !balancersOnly && selectedSubscriptionFilter == nil
                ) {
                    favoritesOnly = false
                    balancersOnly = false
                    selectedSubscriptionFilter = nil
                }

                let lbCount = store.nodes.filter { $0.kind == .loadBalancer }.count
                if lbCount > 0 {
                    categoryChip(
                        title: trFormat("负载均衡 %d", lbCount),
                        icon: "point.3.connected.trianglepath.dotted",
                        isSelected: balancersOnly
                    ) {
                        balancersOnly.toggle()
                        if balancersOnly {
                            selectedSubscriptionFilter = nil
                        }
                    }
                }

                categoryChip(
                    title: tr("收藏"),
                    icon: "star.fill",
                    isSelected: favoritesOnly
                ) {
                    favoritesOnly.toggle()
                }

                ForEach(store.subscriptions) { sub in
                    categoryChip(
                        title: sub.name,
                        isSelected: selectedSubscriptionFilter == sub.id
                    ) {
                        balancersOnly = false
                        selectedSubscriptionFilter = (selectedSubscriptionFilter == sub.id) ? nil : sub.id
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func categoryChip(
        title: String,
        icon: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(
                isSelected
                    ? (colorScheme == .dark ? Color.black : Color.white)
                    : Color.primary
            )
            .background {
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? Color.primary
                            : AppTheme.elevatedCardFill(for: colorScheme)
                    )
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.clear : AppTheme.hairlineColor(for: colorScheme),
                                lineWidth: 0.75
                            )
                    }
            }
        }
        .buttonStyle(.plain)
        .adaptivePointerHover()
    }

    private func runProtectedSecretAction(
        reason: String,
        action: @escaping @MainActor () -> Void
    ) {
        if !store.preferences.biometricProtectSecrets {
            action()
            return
        }
        Task {
            guard await store.authorizeSensitiveAction(reason: reason) else { return }
            action()
        }
    }

    // MARK: - Subscriptions Surface Group

    private var subscriptionsCard: some View {
        SurfaceGroup(
            title: "订阅源",
            trailingHeaderText: trFormat("%d 个来源", store.subscriptions.count)
        ) {
            if store.subscriptions.count >= 2 {
                HStack {
                    Text(tr("启用自动更新的订阅源将按设定周期在后台静默同步"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Button {
                        Task { await store.refreshAllSubscriptions() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11, weight: .semibold))
                            Text(tr("全部同步"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.refreshingSubscriptionIDs.isEmpty)
                }
                .padding(.vertical, 8)
                SurfaceDivider(leadingInset: 0)
            }

            ForEach(Array(store.subscriptions.enumerated()), id: \.element.id) { index, sub in
                if index > 0 {
                    SurfaceDivider()
                }
                subscriptionRow(sub)
            }
        }
    }

    private func subscriptionRow(_ sub: SubscriptionSource) -> some View {
        let count = store.nodes.filter { $0.subscriptionID == sub.id }.count
        let isRefreshing = store.refreshingSubscriptionIDs.contains(sub.id)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                TonalIconWell(systemImage: "dot.radiowaves.left.and.right")

                Button {
                    editingSubscription = sub
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(sub.name)
                                .font(AppTheme.rowTitleMediumFont)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Text("\(count)")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule().fill(AppTheme.subtleFill(for: colorScheme))
                                )
                        }

                        Text(subscriptionMetaLine(sub))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(sub.lastError == nil ? Color.secondary : Color.red)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await store.refreshSubscription(sub.id) }
                } label: {
                    ZStack {
                        Circle()
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .frame(width: 30, height: 30)
                        if isRefreshing {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)

                #if os(macOS)
                MacNativeMenuButton {
                    [
                        .item(tr("立即同步节点"), systemImage: "arrow.clockwise") {
                            Task { await store.refreshSubscription(sub.id) }
                        },
                        .item(tr("编辑订阅设置"), systemImage: "slider.horizontal.3") {
                            editingSubscription = sub
                        },
                        .divider,
                        .item(tr("删除订阅及节点"), systemImage: "trash", isDestructive: true) {
                            if selectedSubscriptionFilter == sub.id {
                                selectedSubscriptionFilter = nil
                            }
                            store.deleteSubscription(sub.id, removeNodes: true)
                        }
                    ]
                } label: {
                    ZStack {
                        Circle()
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .frame(width: 30, height: 30)
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Circle())
                }
                #else
                Menu {
                    Button {
                        Task { await store.refreshSubscription(sub.id) }
                    } label: {
                        Label(tr("立即同步节点"), systemImage: "arrow.clockwise")
                    }

                    Button {
                        editingSubscription = sub
                    } label: {
                        Label(tr("编辑订阅设置"), systemImage: "slider.horizontal.3")
                    }

                    Divider()

                    Button(role: .destructive) {
                        if selectedSubscriptionFilter == sub.id {
                            selectedSubscriptionFilter = nil
                        }
                        store.deleteSubscription(sub.id, removeNodes: true)
                    } label: {
                        Label(tr("删除订阅及节点"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .frame(width: 28, height: 30)
                        .contentShape(Rectangle())
                }
                .cleanBorderlessMenu()
                #endif
            }

            if let used = sub.usedTrafficBytes, let total = sub.totalTrafficBytes, total > 0 {
                let progress = min(1.0, max(0.0, Double(used) / Double(total)))
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.subtleFill(for: colorScheme))
                            Capsule()
                                .fill(progress > 0.85 ? Color.orange : Color.primary.opacity(0.75))
                                .frame(width: max(6, geo.size.width * progress))
                        }
                    }
                    .frame(height: 4)

                    HStack {
                        Text(trFormat("已用 %@ / %@", TrafficFormatter.formatBytes(used), TrafficFormatter.formatBytes(total)))
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let expire = sub.expireDate {
                            Text(trFormat("至 %@", expire.formatted(date: .numeric, time: .omitted)))
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .padding(.leading, 42)
            }
        }
        .padding(.vertical, 11)
        .contextMenu {
            Button {
                Task { await store.refreshSubscription(sub.id) }
            } label: {
                Label(tr("立即同步节点"), systemImage: "arrow.clockwise")
            }

            Button {
                editingSubscription = sub
            } label: {
                Label(tr("编辑订阅设置"), systemImage: "slider.horizontal.3")
            }

            Button {
                PlatformClipboard.setString(sub.url)
                store.showBanner(tr("已复制订阅链接"), tone: .success)
            } label: {
                Label(tr("复制订阅链接"), systemImage: "doc.on.doc")
            }

            Divider()

            Button(role: .destructive) {
                if selectedSubscriptionFilter == sub.id {
                    selectedSubscriptionFilter = nil
                }
                store.deleteSubscription(sub.id, removeNodes: true)
            } label: {
                Label(tr("删除订阅及节点"), systemImage: "trash")
            }
        }
    }

    private func subscriptionMetaLine(_ sub: SubscriptionSource) -> String {
        if let err = sub.lastError, !err.isEmpty {
            return err
        }
        if let updated = sub.lastUpdatedAt {
            return trFormat("同步于 %@", updated.formatted(date: .abbreviated, time: .shortened))
        }
        return sub.url
    }

    // MARK: - Nodes Surface Group (Concentric Inner Selection Highlight)

    private func nodesCard(visibleNodes: [ServerNode]) -> some View {
        SurfaceGroup(
            title: nodesHeaderTitle,
            trailingHeaderText: store.sortOrder.title,
            contentPadding: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        ) {
            if visibleNodes.isEmpty {
                VStack(spacing: 8) {
                    Text(tr("没有符合当前筛选的节点"))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.secondary)
                    if !searchText.isEmpty || favoritesOnly || balancersOnly || selectedSubscriptionFilter != nil {
                        Button {
                            searchText = ""
                            favoritesOnly = false
                            balancersOnly = false
                            selectedSubscriptionFilter = nil
                        } label: {
                            Text(tr("清除筛选条件"))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                #if os(macOS)
                ForEach(Array(visibleNodes.enumerated()), id: \.element.id) { index, node in
                    let isSelected = store.selectedNode?.id == node.id
                    if index > 0 && !isSelected && store.selectedNode?.id != visibleNodes[index - 1].id {
                        SurfaceDivider(leadingInset: 46)
                    }
                    concentricNodeRow(node, isSelected: isSelected)
                }
                #else
                // iPhone Duo Unfolded (>=600pt) & iPad Landscape (>=840pt): Crease-safe 2-column symmetric grid;
                // iPad Portrait (~680pt) uses full-width single column so node names & metadata never cramp.
                let minTwoColumnGridWidth: CGFloat = DeviceLayoutMetrics.isPadIdiom ? 840 : 600
                if nodesContainerWidth >= minTwoColumnGridWidth && visibleNodes.count >= 2 {
                    let columns = [
                        GridItem(.flexible(), spacing: 18),
                        GridItem(.flexible(), spacing: 18),
                    ]
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(visibleNodes) { node in
                            let isSelected = store.selectedNode?.id == node.id
                            concentricNodeRow(node, isSelected: isSelected)
                                .background {
                                    if !isSelected {
                                        RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                                            .fill(AppTheme.subtleFill(for: colorScheme).opacity(0.65))
                                    }
                                }
                        }
                    }
                    .padding(2)
                } else {
                    ForEach(Array(visibleNodes.enumerated()), id: \.element.id) { index, node in
                        let isSelected = store.selectedNode?.id == node.id
                        if index > 0 && !isSelected && store.selectedNode?.id != visibleNodes[index - 1].id {
                            SurfaceDivider(leadingInset: 46)
                        }
                        concentricNodeRow(node, isSelected: isSelected)
                    }
                }
                #endif
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if abs(nodesContainerWidth - newWidth) > 1 {
                nodesContainerWidth = newWidth
            }
        }
    }

    private var nodesHeaderTitle: String {
        if let subID = selectedSubscriptionFilter,
           let sub = store.subscriptions.first(where: { $0.id == subID }) {
            return sub.name
        }
        return favoritesOnly ? "已收藏节点" : "服务器节点"
    }

    private func concentricNodeRow(_ node: ServerNode, isSelected: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                Task { await store.selectNode(node) }
            } label: {
                HStack(spacing: 12) {
                    // Crisp tactile selection ring / filled check
                    ZStack {
                        if isSelected {
                            Circle()
                                .fill(Color.primary)
                                .frame(width: 22, height: 22)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        } else {
                            Circle()
                                .strokeBorder(Color.secondary.opacity(0.32), lineWidth: 1.4)
                                .frame(width: 22, height: 22)
                        }
                    }
                    .frame(width: 24)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            if node.kind == .loadBalancer {
                                Image(systemName: node.balancerConfig?.strategy.symbolName ?? "point.3.connected.trianglepath.dotted")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }

                            Text(node.name)
                                .font(AppTheme.rowTitleMediumFont)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if node.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.orange)
                            }
                        }

                        let usedNodeBytes = store.recordedCycleBytes(for: node.id)
                        Text(
                            usedNodeBytes > 0
                                ? "\(node.conciseMetadata) · \(tr("已用")) \(TrafficFormatter.formatBytes(usedNodeBytes))"
                                : node.conciseMetadata
                        )
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    LatencyIndicatorView(
                        node: node,
                        isPinging: store.pingingNodeIDs.contains(node.id)
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.pingNodes([node], announceSingleResult: true)
            } label: {
                SpeedTestIconView(
                    size: 18,
                    isTesting: store.pingingNodeIDs.contains(node.id)
                )
                .frame(width: 30, height: 30)
                #if os(macOS)
                .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                #endif
            }
            .buttonStyle(.plain)

            #if os(macOS)
            MacNativeMenuButton {
                var items: [MacPopupMenuEntry] = [
                    .item(tr("设为当前连接节点"), systemImage: "checkmark.circle") {
                        Task { await store.selectNode(node) }
                    }
                ]
                if node.kind == .outbound || node.kind == .loadBalancer || node.kind == .rawFullConfig {
                    items.append(
                        .item(
                            node.kind == .loadBalancer ? tr("测速成员节点") : tr("测试节点延迟"),
                            systemImage: "speedometer"
                        ) {
                            store.pingNodes([node], announceSingleResult: true)
                        }
                    )
                }
                items.append(
                    .item(
                        node.isFavorite ? tr("取消收藏") : tr("收藏节点"),
                        systemImage: node.isFavorite ? "star.slash" : "star"
                    ) {
                        store.toggleFavorite(node.id)
                    }
                )
                if node.kind == .loadBalancer {
                    items.append(
                        .item(tr("编辑负载均衡策略与节点"), systemImage: "slider.horizontal.3") {
                            runProtectedSecretAction(reason: tr("请验证身份以查看或编辑负载均衡节点配置")) {
                                editingLoadBalancerNode = node
                            }
                        }
                    )
                } else {
                    items.append(
                        .item(tr("编辑节点参数"), systemImage: "slider.horizontal.3") {
                            runProtectedSecretAction(reason: tr("请验证身份以查看或编辑节点密钥与参数")) {
                                editingNode = node
                            }
                        }
                    )
                }
                items.append(
                    .item(tr("流量套餐与合算设置…"), systemImage: "chart.pie") {
                        trafficPlanTargetNodeID = node.id
                        showingTrafficPlanSheet = true
                    }
                )
                items.append(
                    .item(tr("分享与二维码"), systemImage: "qrcode") {
                        runProtectedSecretAction(reason: tr("请验证身份以展示节点分享二维码与链接")) {
                            sharingNode = node
                        }
                    }
                )
                items.append(
                    .item(tr("克隆节点副本"), systemImage: "plus.square.on.square") {
                        store.duplicateNode(node.id)
                    }
                )
                if let exclusiveURL = SuperRayShareCodec.makeExclusiveNodeURL(for: node, allNodes: store.nodes) {
                    items.append(
                        .item(tr("复制 SuperRay 专属链接"), systemImage: "link") {
                            runProtectedSecretAction(reason: tr("请验证身份以复制节点专属分享链接")) {
                                PlatformClipboard.setString(exclusiveURL.absoluteString)
                                store.showBanner(tr("已复制 SuperRay 专属分享链接"), tone: .success)
                            }
                        }
                    )
                }
                if let link = node.shareLink, !link.isEmpty {
                    items.append(
                        .item(tr("复制通用分享链接"), systemImage: "doc.on.doc") {
                            runProtectedSecretAction(reason: tr("请验证身份以复制节点通用协议链接")) {
                                PlatformClipboard.setString(link)
                                store.showBanner(tr("已复制通用协议分享链接"), tone: .success)
                            }
                        }
                    )
                }
                items.append(
                    .item(tr("复制 JSON 配置"), systemImage: "curlybraces") {
                        runProtectedSecretAction(reason: tr("请验证身份以复制节点明文 JSON 配置")) {
                            PlatformClipboard.setString(node.jsonText)
                            store.showBanner(tr("已复制 JSON"), tone: .success)
                        }
                    }
                )
                items.append(.divider)
                items.append(
                    .item(tr("删除节点"), systemImage: "trash", isDestructive: true) {
                        store.deleteNode(node.id)
                    }
                )
                return items
            } label: {
                ZStack {
                    Circle()
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .frame(width: 30, height: 30)
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Circle())
            }
            #else
            Menu {
                Button {
                    Task { await store.selectNode(node) }
                } label: {
                    Label(tr("设为当前连接节点"), systemImage: "checkmark.circle")
                }

                if node.kind == .outbound || node.kind == .loadBalancer || node.kind == .rawFullConfig {
                    Button {
                        store.pingNodes([node], announceSingleResult: true)
                    } label: {
                        Label(node.kind == .loadBalancer ? tr("测速成员节点") : tr("测试节点延迟"), systemImage: "speedometer")
                    }
                }

                Button {
                    store.toggleFavorite(node.id)
                } label: {
                    Label(node.isFavorite ? tr("取消收藏") : tr("收藏节点"),
                          systemImage: node.isFavorite ? "star.slash" : "star")
                }

                if node.kind == .loadBalancer {
                    Button {
                        runProtectedSecretAction(reason: tr("请验证身份以查看或编辑负载均衡节点配置")) {
                            editingLoadBalancerNode = node
                        }
                    } label: {
                        Label(tr("编辑负载均衡策略与节点"), systemImage: "slider.horizontal.3")
                    }
                } else {
                    Button {
                        runProtectedSecretAction(reason: tr("请验证身份以查看或编辑节点密钥与参数")) {
                            editingNode = node
                        }
                    } label: {
                        Label(tr("编辑节点参数"), systemImage: "slider.horizontal.3")
                    }
                }

                Button {
                    trafficPlanTargetNodeID = node.id
                    showingTrafficPlanSheet = true
                } label: {
                    Label(tr("流量套餐与合算设置…"), systemImage: "chart.pie")
                }

                Button {
                    runProtectedSecretAction(reason: tr("请验证身份以展示节点分享二维码与链接")) {
                        sharingNode = node
                    }
                } label: {
                    Label(tr("分享与二维码"), systemImage: "qrcode")
                }

                Button {
                    store.duplicateNode(node.id)
                } label: {
                    Label(tr("克隆节点副本"), systemImage: "plus.square.on.square")
                }

                if let exclusiveURL = SuperRayShareCodec.makeExclusiveNodeURL(for: node, allNodes: store.nodes) {
                    Button {
                        runProtectedSecretAction(reason: tr("请验证身份以复制节点专属分享链接")) {
                            PlatformClipboard.setString(exclusiveURL.absoluteString)
                            store.showBanner(tr("已复制 SuperRay 专属分享链接"), tone: .success)
                        }
                    } label: {
                        Label(tr("复制 SuperRay 专属链接"), systemImage: "link")
                    }
                }

                if let link = node.shareLink, !link.isEmpty {
                    Button {
                        runProtectedSecretAction(reason: tr("请验证身份以复制节点通用协议链接")) {
                            PlatformClipboard.setString(link)
                            store.showBanner(tr("已复制通用协议分享链接"), tone: .success)
                        }
                    } label: {
                        Label(tr("复制通用分享链接"), systemImage: "doc.on.doc")
                    }
                }

                Button {
                    runProtectedSecretAction(reason: tr("请验证身份以复制节点明文 JSON 配置")) {
                        PlatformClipboard.setString(node.jsonText)
                        store.showBanner(tr("已复制 JSON"), tone: .success)
                    }
                } label: {
                    Label(tr("复制 JSON 配置"), systemImage: "curlybraces")
                }

                Divider()

                Button(role: .destructive) {
                    store.deleteNode(node.id)
                } label: {
                    Label(tr("删除节点"), systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .cleanBorderlessMenu()
            #endif
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            }
        }
        .contextMenu {
            Button {
                Task { await store.selectNode(node) }
            } label: {
                Label(tr("设为当前连接节点"), systemImage: "checkmark.circle")
            }

            Button {
                store.pingNodes([node], announceSingleResult: true)
            } label: {
                Label(node.kind == .loadBalancer ? tr("测速成员节点") : tr("测试节点延迟"), systemImage: "speedometer")
            }

            Button {
                store.toggleFavorite(node.id)
            } label: {
                Label(
                    node.isFavorite ? tr("取消收藏") : tr("收藏节点"),
                    systemImage: node.isFavorite ? "star.slash" : "star"
                )
            }

            if node.kind == .loadBalancer {
                Button {
                    runProtectedSecretAction(reason: tr("请验证身份以查看或编辑负载均衡节点配置")) {
                        editingLoadBalancerNode = node
                    }
                } label: {
                    Label(tr("编辑负载均衡策略与节点"), systemImage: "slider.horizontal.3")
                }
            } else {
                Button {
                    runProtectedSecretAction(reason: tr("请验证身份以查看或编辑节点密钥与参数")) {
                        editingNode = node
                    }
                } label: {
                    Label(tr("编辑节点参数"), systemImage: "slider.horizontal.3")
                }
            }

            Button {
                runProtectedSecretAction(reason: tr("请验证身份以展示节点分享二维码与链接")) {
                    sharingNode = node
                }
            } label: {
                Label(tr("分享与二维码"), systemImage: "qrcode")
            }

            Button {
                store.duplicateNode(node.id)
            } label: {
                Label(tr("克隆节点副本"), systemImage: "plus.square.on.square")
            }

            if let exclusiveURL = SuperRayShareCodec.makeExclusiveNodeURL(for: node, allNodes: store.nodes) {
                Button {
                    runProtectedSecretAction(reason: tr("请验证身份以复制节点专属分享链接")) {
                        PlatformClipboard.setString(exclusiveURL.absoluteString)
                        store.showBanner(tr("已复制 SuperRay 专属分享链接"), tone: .success)
                    }
                } label: {
                    Label(tr("复制 SuperRay 专属链接"), systemImage: "link")
                }
            }

            if let link = node.shareLink, !link.isEmpty {
                Button {
                    runProtectedSecretAction(reason: tr("请验证身份以复制节点通用协议链接")) {
                        PlatformClipboard.setString(link)
                        store.showBanner(tr("已复制通用协议分享链接"), tone: .success)
                    }
                } label: {
                    Label(tr("复制通用分享链接"), systemImage: "doc.on.doc")
                }
            }

            Button {
                runProtectedSecretAction(reason: tr("请验证身份以复制节点明文 JSON 配置")) {
                    PlatformClipboard.setString(node.jsonText)
                    store.showBanner(tr("已复制 JSON"), tone: .success)
                }
            } label: {
                Label(tr("复制 JSON 配置"), systemImage: "curlybraces")
            }

            Divider()

            Button(role: .destructive) {
                store.deleteNode(node.id)
            } label: {
                Label(tr("删除节点"), systemImage: "trash")
            }
        }
    }

    // MARK: - Toolbar Menus & Paste Sheet

    #if os(macOS)
    private var sortMenuControl: some View {
        MacNativeMenuButton {
            var entries: [MacPopupMenuEntry] = NodeSortOrder.allCases.map { order in
                .item(
                    order.title,
                    isChecked: store.sortOrder == order
                ) {
                    store.sortOrder = order
                    store.savePersistedState()
                }
            }
            entries.append(.divider)
            if !store.subscriptions.isEmpty {
                entries.append(
                    .item(tr("同步全部订阅源"), systemImage: "arrow.triangle.2.circlepath") {
                        Task { await store.refreshAllSubscriptions() }
                    }
                )
            }
            entries.append(
                .item(tr("批量复制 SuperRay 专属链接"), systemImage: "link") {
                    runProtectedSecretAction(reason: tr("请验证身份以批量导出节点分享链接")) {
                        let exported = store.exportSuperRayExclusiveLinks(for: store.sortedNodes(
                            searchText: searchText,
                            favoritesOnly: favoritesOnly,
                            subscriptionFilter: selectedSubscriptionFilter
                        ))
                        if exported.isEmpty {
                            store.showBanner(tr("当前列表暂无可导出的分享链接"), tone: .info)
                        } else {
                            PlatformClipboard.setString(exported)
                            store.showBanner(tr("已批量复制 SuperRay 专属分享链接"), tone: .success)
                        }
                    }
                }
            )
            entries.append(
                .item(tr("批量复制通用分享链接"), systemImage: "doc.on.doc") {
                    runProtectedSecretAction(reason: tr("请验证身份以批量导出节点分享链接")) {
                        let exported = store.exportShareLinks(for: store.sortedNodes(
                            searchText: searchText,
                            favoritesOnly: favoritesOnly,
                            subscriptionFilter: selectedSubscriptionFilter
                        ))
                        if exported.isEmpty {
                            store.showBanner(tr("当前列表暂无可导出的分享链接"), tone: .info)
                        } else {
                            PlatformClipboard.setString(exported)
                            store.showBanner(tr("已批量复制节点分享链接"), tone: .success)
                        }
                    }
                }
            )
            entries.append(
                .item(tr("合并清理重复节点"), systemImage: "square.stack.3d.up.slash") {
                    _ = store.deduplicateNodes()
                }
            )
            entries.append(
                .item(tr("清理超时不可达节点"), systemImage: "xmark.icloud", isDestructive: true) {
                    _ = store.removeUnreachableNodes()
                }
            )
            return entries
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                        }
                )
                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .help(tr("排序与节点批量整理"))
    }

    private var addResourceControl: some View {
        MacNativeMenuButton {
            [
                .item(tr("手动创建节点"), systemImage: "square.and.pencil") {
                    creatingManualNode = true
                },
                .item(tr("创建负载均衡节点"), systemImage: "point.3.connected.trianglepath.dotted") {
                    creatingLoadBalancer = true
                },
                .divider,
                .item(tr("从剪贴板导入"), systemImage: "doc.on.clipboard") {
                    Task { await store.importFromClipboard() }
                },
                .item(tr("添加订阅链接"), systemImage: "link.badge.plus") {
                    creatingSubscription = true
                },
                .item(tr("扫描屏幕二维码"), systemImage: "qrcode.viewfinder") {
                    triggerQRScanAction()
                },
                .item(tr("粘贴多行文本导入"), systemImage: "text.badge.plus") {
                    manualShareInput = ""
                    showingPasteDialog = true
                },
                .item(tr("从本地文件导入"), systemImage: "folder.badge.plus") {
                    showingFileImporter = true
                }
            ]
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight)
                )
                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .help(tr("添加节点、订阅或负载均衡"))
    }
    #endif

    private var sortMenuButton: some View {
        Menu {
            Picker(tr("排序方式"), selection: Binding(
                get: { store.sortOrder },
                set: { order in
                    store.sortOrder = order
                    store.savePersistedState()
                }
            )) {
                ForEach(NodeSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }

            Divider()

            if !store.subscriptions.isEmpty {
                Button {
                    Task { await store.refreshAllSubscriptions() }
                } label: {
                    Label(tr("同步全部订阅源"), systemImage: "arrow.triangle.2.circlepath")
                }
            }

            Button {
                runProtectedSecretAction(reason: tr("请验证身份以批量导出节点分享链接")) {
                    let exported = store.exportSuperRayExclusiveLinks(for: store.sortedNodes(
                        searchText: searchText,
                        favoritesOnly: favoritesOnly,
                        subscriptionFilter: selectedSubscriptionFilter
                    ))
                    if exported.isEmpty {
                        store.showBanner(tr("当前列表暂无可导出的分享链接"), tone: .info)
                    } else {
                        PlatformClipboard.setString(exported)
                        store.showBanner(tr("已批量复制 SuperRay 专属分享链接"), tone: .success)
                    }
                }
            } label: {
                Label(tr("批量复制 SuperRay 专属链接"), systemImage: "link")
            }

            Button {
                runProtectedSecretAction(reason: tr("请验证身份以批量导出节点分享链接")) {
                    let exported = store.exportShareLinks(for: store.sortedNodes(
                        searchText: searchText,
                        favoritesOnly: favoritesOnly,
                        subscriptionFilter: selectedSubscriptionFilter
                    ))
                    if exported.isEmpty {
                        store.showBanner(tr("当前列表暂无可导出的分享链接"), tone: .info)
                    } else {
                        PlatformClipboard.setString(exported)
                        store.showBanner(tr("已批量复制节点分享链接"), tone: .success)
                    }
                }
            } label: {
                Label(tr("批量复制通用分享链接"), systemImage: "doc.on.doc")
            }

            Button {
                _ = store.deduplicateNodes()
            } label: {
                Label(tr("合并清理重复节点"), systemImage: "square.stack.3d.up.slash")
            }

            Button(role: .destructive) {
                _ = store.removeUnreachableNodes()
            } label: {
                Label(tr("清理超时不可达节点"), systemImage: "xmark.icloud")
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 14.5, weight: .medium))
        }
    }

    private var addResourceMenu: some View {
        Menu {
            Button {
                creatingManualNode = true
            } label: {
                Label(tr("手动创建节点"), systemImage: "square.and.pencil")
            }

            Button {
                creatingLoadBalancer = true
            } label: {
                Label(tr("创建负载均衡节点"), systemImage: "point.3.connected.trianglepath.dotted")
            }

            Divider()

            Button {
                Task { await store.importFromClipboard() }
            } label: {
                Label(tr("从剪贴板导入"), systemImage: "doc.on.clipboard")
            }

            Button {
                creatingSubscription = true
            } label: {
                Label(tr("添加订阅链接"), systemImage: "link.badge.plus")
            }

            Button {
                triggerQRScanAction()
            } label: {
                Label(tr("扫描二维码"), systemImage: "qrcode.viewfinder")
            }

            Button {
                manualShareInput = ""
                showingPasteDialog = true
            } label: {
                Label(tr("粘贴多行文本导入"), systemImage: "text.badge.plus")
            }

            Button {
                showingFileImporter = true
            } label: {
                Label(tr("从本地文件导入"), systemImage: "folder.badge.plus")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .medium))
        }
    }

    private func triggerQRScanAction() {
        #if os(macOS)
        Task {
            let outcome = await MacScreenQRScanner.scanAllScreens()
            switch outcome {
            case let .found(payloads):
                HapticsManager.playLightTap()
                await store.importScannedQRText(payloads.joined(separator: "\n"))
            case .permissionRequired:
                macQRScanFallbackState = .permissionRequired
                showingQRScanner = true
            case .noQRCodeOnScreen:
                macQRScanFallbackState = .noQRCodeFound
                showingQRScanner = true
            }
        }
        #else
        showingQRScanner = true
        #endif
    }

    private var pasteImportSheet: some View {
        AdaptiveModalSheet(
            title: tr("文本批量导入"),
            cancelTitle: tr("取消"),
            onCancel: { showingPasteDialog = false },
            confirmTitle: tr("导入"),
            isConfirmDisabled: manualShareInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            onConfirm: {
                Task {
                    if await store.importShareText(manualShareInput) {
                        showingPasteDialog = false
                    }
                }
            }
        ) {
            CenteredPageScroll {
                SurfaceGroup(
                    title: "粘贴分享链接、Base64 或 JSON 配置",
                    footer: "支持多行批量解析 vless://、vmess://、trojan://、ss://、hysteria2://、tuic://、anytls://、ssh://、socks:// 节点。",
                    contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
                ) {
                    TextEditor(text: $manualShareInput)
                        .font(.system(size: 13.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 220)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                }
                        )
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, idealWidth: 580, minHeight: 430, idealHeight: 500)
    }
}
