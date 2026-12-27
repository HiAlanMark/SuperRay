import SwiftUI
import UniformTypeIdentifiers

struct ThirdPartyRoutingManagementSubview: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showingImportSheet = false
    @State private var showingFileImporter = false
    @State private var refreshingSetIDs: Set<UUID> = []
    @State private var isRefreshingAll = false
    @State private var loadingPresetID: String?

    private var hasRemoteRuleSets: Bool {
        store.routing.externalRuleSets.contains { ($0.sourceURL ?? "").isEmpty == false }
    }

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            if store.routing.mode == .smart && !store.routing.externalRuleSets.isEmpty {
                SurfaceGroup {
                    SurfaceToggleRow(
                        title: "在区域分流中启用第三方规则集",
                        systemImage: "arrow.triangle.branch",
                        subtitle: "优先匹配已启用的第三方分流规则集，未命中时再按国家与地区 IP 分流",
                        isOn: $bindableStore.routing.includeExternalRuleSetsInSmartMode
                    )
                }
            }

            importEntryActionsCard

            if !store.routing.externalRuleSets.isEmpty {
                importedRuleSetsCard(ruleSets: $bindableStore.routing.externalRuleSets)
            }

            curatedPresetsCard
        }
        .subpageHeader(tr("第三方分流规则与链接")) {
            if hasRemoteRuleSets {
                Button {
                    Task { await refreshAllRemoteRuleSets() }
                } label: {
                    if isRefreshingAll {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRefreshingAll)
            }
        }
        .onChange(of: store.routing) { _, _ in
            store.savePersistedState()
        }
        .sheet(isPresented: $showingImportSheet) {
            ThirdPartyRoutingImportSheet()
                .environment(store)
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.json, .yaml, .plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let first = urls.first else { return }
                Task { await importRoutingFile(from: first) }
            case let .failure(error):
                store.showBanner("\(tr("读取文件失败"))：\(error.localizedDescription)", tone: .error)
            }
        }
    }

    // MARK: - Quick Import Actions Card

    private var importEntryActionsCard: some View {
        SurfaceGroup(
            title: "导入分流链接与配置文件",
            footer: "兼容 Xray 路由 JSON、Clash 分流规则与 Rule-Provider、通用 .list / .conf 规则集以及 superray://routing 快捷分流链接。"
        ) {
            Button {
                showingImportSheet = true
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(systemImage: "link.badge.plus", active: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("输入分流链接或规则文本"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(tr("支持远程规则订阅 URL、快捷分流协议链接或直接粘贴规则"))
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
                Task { await importFromClipboardQuick() }
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(systemImage: "doc.on.clipboard")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("从剪贴板一键识别导入"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(tr("自动识别已复制的分流链接、Clash YAML 或 Xray 路由配置"))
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
                showingFileImporter = true
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(systemImage: "folder")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("导入本地分流规则文件"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text(tr("支持 .yaml、.yml、.json、.list、.conf 与 .txt 格式"))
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

    // MARK: - Active Imported Rule-Sets Card

    private func importedRuleSetsCard(ruleSets: Binding<[ExternalRoutingRuleSet]>) -> some View {
        let enabledCount = store.routing.externalRuleSets.filter(\.isEnabled).count

        return SurfaceGroup(
            title: "已导入的分流规则集",
            trailingHeaderText: trFormat("启用 %d / %d", enabledCount, store.routing.externalRuleSets.count),
            footer: "您可随时为单个规则集切换「按原规则分流」或统一指定「全部走代理 / 直连 / 拦截」。"
        ) {
            ForEach(Array(ruleSets.enumerated()), id: \.element.id) { index, $item in
                if index > 0 {
                    SurfaceDivider(leadingInset: 0)
                }
                ruleSetRow(item: $item)
            }
        }
    }

    private func ruleSetRow(item: Binding<ExternalRoutingRuleSet>) -> some View {
        let value = item.wrappedValue
        let isRefreshing = refreshingSetIDs.contains(value.id)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(value.name)
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(value.isEnabled ? .primary : .tertiary)
                            .lineLimit(1)

                        Text(value.format.badgeTitle)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.13)))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)

                        if value.sourceURL != nil {
                            Image(systemName: "cloud")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(
                        trFormat(
                            "共 %d 条（域名 %d · IP %d）· %@",
                            value.totalRuleCount,
                            value.domainRuleCount,
                            value.ipRuleCount,
                            value.actionPolicy.title
                        )
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                }

                Spacer(minLength: 6)

                Toggle("", isOn: item.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    #if os(macOS)
                    .controlSize(.small)
                    #endif
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(ExternalRuleActionPolicy.allCases) { policy in
                        Button {
                            item.wrappedValue.actionPolicy = policy
                            store.savePersistedState()
                        } label: {
                            HStack {
                                Text(policy.title)
                                if value.actionPolicy == policy {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.swap")
                            .font(.system(size: 11, weight: .medium))
                        Text(value.actionPolicy.title)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .cleanBorderlessMenu()

                if value.sourceURL != nil {
                    Button {
                        Task { await refreshSingleRuleSet(value) }
                    } label: {
                        HStack(spacing: 4) {
                            if isRefreshing {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            Text(tr("更新"))
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                }

                Menu {
                    if let quickLink = ThirdPartyRoutingImportService.makeQuickShareLink(for: value) {
                        Button {
                            PlatformClipboard.setString(quickLink)
                            store.showBanner(tr("已复制分流快捷分享链接"), tone: .success)
                        } label: {
                            Label(tr("复制快捷分流链接"), systemImage: "link")
                        }
                    }
                    Button {
                        if let json = try? ThirdPartyRoutingImportService.exportAsXrayRoutingJSON(value) {
                            PlatformClipboard.setString(json)
                            store.showBanner(tr("已复制标准路由 JSON"), tone: .success)
                        }
                    } label: {
                        Label(tr("复制路由 JSON 配置"), systemImage: "curlybraces")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 26)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .cleanBorderlessMenu()

                Spacer()

                Button(role: .destructive) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.routing.externalRuleSets.removeAll { $0.id == value.id }
                        store.savePersistedState()
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.red.opacity(0.85))
                        .frame(width: 28, height: 26)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 11)
    }

    // MARK: - Curated Open-Source Community Rule-Sets

    private var curatedPresetsCard: some View {
        SurfaceGroup(
            title: "精选开源分流规则源",
            footer: "以上均为社区公开维护的标准化分流规则源，点击即可按需订阅并随时更新。"
        ) {
            ForEach(Array(CuratedRoutingRulePreset.presets.enumerated()), id: \.element.id) { index, preset in
                if index > 0 {
                    SurfaceDivider(leadingInset: 0)
                }
                let alreadyAdded = store.routing.externalRuleSets.contains { $0.sourceURL == preset.urlString }
                let isLoading = loadingPresetID == preset.id

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(preset.title)
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)
                        Text("\(preset.subtitle) · \(preset.actionPolicy.title)")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if alreadyAdded {
                        Text(tr("已添加"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    } else {
                        Button {
                            Task { await subscribePreset(preset) }
                        } label: {
                            HStack(spacing: 5) {
                                if isLoading {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "plus")
                                        .font(.system(size: 11, weight: .bold))
                                }
                                Text(tr("订阅"))
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5.5)
                            .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight))
                        }
                        .buttonStyle(.plain)
                        .disabled(loadingPresetID != nil)
                    }
                }
                .padding(.vertical, 10.5)
            }
        }
    }

    // MARK: - Actions

    private func importFromClipboardQuick() async {
        guard let raw = PlatformClipboard.getString()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            store.showBanner(tr("剪贴板为空，请先复制分流链接或规则内容"), tone: .info)
            return
        }
        await store.importThirdPartyRoutingInput(raw)
    }

    private func importRoutingFile(from fileURL: URL) async {
        let secured = fileURL.startAccessingSecurityScopedResource()
        defer {
            if secured { fileURL.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: fileURL),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            store.showBanner(tr("无法读取所选分流文件，请确认为 UTF-8 文本格式"), tone: .error)
            return
        }
        let baseName = fileURL.deletingPathExtension().lastPathComponent
        await store.importThirdPartyRoutingInput(text, preferredName: baseName)
    }

    private func subscribePreset(_ preset: CuratedRoutingRulePreset) async {
        loadingPresetID = preset.id
        defer { loadingPresetID = nil }
        await store.importThirdPartyRoutingInput(
            preset.urlString,
            preferredName: preset.title,
            defaultAction: preset.defaultAction,
            actionPolicy: preset.actionPolicy
        )
    }

    private func refreshSingleRuleSet(_ item: ExternalRoutingRuleSet) async {
        refreshingSetIDs.insert(item.id)
        defer { refreshingSetIDs.remove(item.id) }
        do {
            let refreshed = try await ThirdPartyRoutingImportService.refreshRemoteRuleSet(item)
            if let idx = store.routing.externalRuleSets.firstIndex(where: { $0.id == item.id }) {
                store.routing.externalRuleSets[idx] = refreshed
                store.savePersistedState()
                store.showBanner(
                    trFormat("已更新「%@」（共 %d 条规则）", refreshed.name, refreshed.totalRuleCount),
                    tone: .success
                )
            }
        } catch {
            store.showBanner(error.localizedDescription, tone: .error)
        }
    }

    private func refreshAllRemoteRuleSets() async {
        isRefreshingAll = true
        defer { isRefreshingAll = false }
        var updatedCount = 0
        for item in store.routing.externalRuleSets where item.sourceURL != nil {
            if let refreshed = try? await ThirdPartyRoutingImportService.refreshRemoteRuleSet(item),
               let idx = store.routing.externalRuleSets.firstIndex(where: { $0.id == item.id }) {
                store.routing.externalRuleSets[idx] = refreshed
                updatedCount += 1
            }
        }
        store.savePersistedState()
        if updatedCount > 0 {
            store.showBanner(trFormat("已同步更新 %d 个远程分流规则集", updatedCount), tone: .success)
        } else {
            store.showBanner(tr("远程分流规则集更新失败，请检查网络连接"), tone: .error)
        }
    }
}

struct ThirdPartyRoutingImportSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name: String = ""
    @State private var inputContent: String = ""
    @State private var defaultAction: RouteAction = .proxy
    @State private var actionPolicy: ExternalRuleActionPolicy = .followRuleOrDefault
    @State private var isImporting = false
    @State private var errorText: String?

    var body: some View {
        AdaptiveModalSheet(
            title: tr("导入第三方分流规则"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: isImporting ? tr("解析中…") : tr("导入"),
            isConfirmDisabled: isImporting || inputContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            onConfirm: {
                Task { await performImport() }
            }
        ) {
            CenteredPageScroll {
                SurfaceGroup(
                    title: "规则来源",
                    footer: "可填入 https:// 远程规则订阅地址（Clash YAML / .list / Xray JSON）、superray://routing 快捷链接，或直接粘贴多行分流规则。"
                ) {
                    SurfaceInputRow(
                        title: "规则集名称",
                        placeholder: "选填，留空将自动命名",
                        text: $name
                    )

                    SurfaceDivider(leadingInset: 0)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(tr("分流链接或规则内容"))
                                .font(AppTheme.rowTitleFont)
                                .foregroundStyle(.primary)
                            Spacer()
                            Button {
                                if let clip = PlatformClipboard.getString(), !clip.isEmpty {
                                    inputContent = clip
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.on.clipboard")
                                        .font(.system(size: 11, weight: .medium))
                                    Text(tr("粘贴"))
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                        }

                        TextEditor(text: $inputContent)
                            .font(.system(size: 12.5, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 132, maxHeight: 210)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            )
                    }
                    .padding(.vertical, 10)
                }

                SurfaceGroup(
                    title: "分流动作策略",
                    footer: "若导入的是纯域名/IP 列表（未自带 PROXY / DIRECT 标记），将按下方默认动作执行；也可强制将整个规则集统一设为代理、直连或拦截。"
                ) {
                    HStack {
                        Text(tr("规则集处理方式"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        Picker(tr("规则集处理方式"), selection: $actionPolicy) {
                            ForEach(ExternalRuleActionPolicy.allCases) { policy in
                                Text(policy.title).tag(policy)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    .padding(.vertical, 10)

                    if actionPolicy == .followRuleOrDefault {
                        SurfaceDivider(leadingInset: 0)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("无标记规则默认动作"))
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)

                            GlassSegmentedBar(
                                items: RouteAction.allCases.map { act in
                                    .init(value: act, title: act.title)
                                },
                                selection: $defaultAction,
                                expandsToFillWidth: true,
                                verticalItemPadding: 7,
                                fontSize: 13
                            )
                        }
                        .padding(.vertical, 10)
                    }
                }

                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(SuperRayBrandPalette.failureCrimson)
                        .padding(.horizontal, 6)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 530, idealWidth: 600, minHeight: 490, idealHeight: 570)
    }

    private func performImport() async {
        errorText = nil
        isImporting = true
        defer { isImporting = false }

        do {
            let ruleSet = try await ThirdPartyRoutingImportService.importFromInput(
                inputContent,
                preferredName: name,
                defaultAction: defaultAction,
                actionPolicy: actionPolicy
            )
            store.upsertExternalRoutingRuleSet(ruleSet)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
