import SwiftUI

struct ServerPickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText = ""
    @State private var favoritesOnly = false
    @State private var showingManualCreateSheet = false
    @Namespace private var filterTabNamespace

    private var totalNodeCount: Int {
        store.nodes.count
    }

    private var favoriteNodeCount: Int {
        store.nodes.filter(\.isFavorite).count
    }

    var body: some View {
        let candidates = store.sortedNodes(
            searchText: searchText,
            favoritesOnly: favoritesOnly
        )

        Group {
            #if os(macOS)
            VStack(spacing: 0) {
                macSheetTopHeader(candidates: candidates)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.55 : 0.78))

                SurfaceDivider(leadingInset: 0)

                CenteredPageScroll {
                    pickerMainContent(candidates: candidates)
                }
            }
            .background(PureCanvasBackground())
            .adaptiveSheetFrame(minWidth: 500, idealWidth: 560, minHeight: 500, idealHeight: 600)
            #else
            NavigationStack {
                CenteredPageScroll {
                    pickerMainContent(candidates: candidates)
                }
                .searchable(text: $searchText, prompt: Text(tr("搜索节点")))
                .navigationTitle(tr("选择节点"))
                .inlineNavigationBarIfSupported()
                .toolbar {
                    ToolbarItem(placement: AppToolbarPlacement.leading) {
                        Button {
                            triggerBatchPing(for: candidates)
                        } label: {
                            SpeedTestIconView(
                                size: 20,
                                isTesting: store.isPinging,
                                isDisabled: candidates.isEmpty && !store.isPinging
                            )
                        }
                        .disabled(candidates.isEmpty && !store.isPinging)
                        .accessibilityLabel(store.isPinging ? tr("停止测速") : tr("批量测速"))
                    }

                    ToolbarItem(placement: AppToolbarPlacement.trailing) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14.5, weight: .semibold))
                        }
                        .accessibilityLabel(tr("关闭"))
                    }
                }
            }
            .presentationDetents([.medium, .large])
            #endif
        }
        .sheet(isPresented: $showingManualCreateSheet) {
            ServerDetailSheet(existingNode: nil)
        }
    }

    private func triggerBatchPing(for candidates: [ServerNode]) {
        HapticsManager.playLightTap()
        if store.isPinging {
            store.cancelPing()
        } else {
            store.pingNodes(candidates)
        }
    }

    @ViewBuilder
    private func pickerMainContent(candidates: [ServerNode]) -> some View {
        SurfaceGroup {
            SurfaceToggleRow(
                title: "自动优选最低延迟节点",
                systemImage: "bolt.badge.clock",
                subtitle: "连接时优先使用已测速最快节点",
                isOn: Binding(
                    get: { store.preferences.autoSelectFastest },
                    set: { newValue in
                        store.preferences.autoSelectFastest = newValue
                        store.savePersistedState()
                    }
                )
            )
        }

        // Balanced Apple-style `全部 / 收藏` Sliding Dual-Tab Switcher right above the server list
        allVsFavoritesSegmentBar

        SurfaceGroup(
            title: favoritesOnly ? "收藏节点" : "可选服务器",
            trailingHeaderText: store.isPinging
                ? trFormat("测速中 (%d)", store.pingingNodeIDs.count)
                : trFormat("%d 个节点", candidates.count),
            contentPadding: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        ) {
            if candidates.isEmpty {
                emptyCandidateStateView
            } else {
                ForEach(Array(candidates.enumerated()), id: \.element.id) { index, node in
                    let isSelected = store.selectedNode?.id == node.id
                    if index > 0 && !isSelected && store.selectedNode?.id != candidates[index - 1].id {
                        SurfaceDivider(leadingInset: 44)
                    }
                    candidateNodeRow(node, isSelected: isSelected)
                }
            }
        }
    }

    // MARK: - Balanced `全部 / 收藏` Sliding Dual-Tab Segment Bar

    private var allVsFavoritesSegmentBar: some View {
        HStack(spacing: 4) {
            filterSegmentButton(
                title: tr("全部"),
                systemImage: "server.rack",
                count: totalNodeCount,
                isActive: !favoritesOnly,
                accentIconColor: nil
            ) {
                guard favoritesOnly else { return }
                HapticsManager.playLightTap()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    favoritesOnly = false
                }
            }

            filterSegmentButton(
                title: tr("收藏"),
                systemImage: favoritesOnly ? "star.fill" : "star",
                count: favoriteNodeCount,
                isActive: favoritesOnly,
                accentIconColor: favoritesOnly ? .orange : nil
            ) {
                guard !favoritesOnly else { return }
                HapticsManager.playLightTap()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    favoritesOnly = true
                }
            }
        }
        .padding(4)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                }
        }
    }

    private func filterSegmentButton(
        title: String,
        systemImage: String,
        count: Int,
        isActive: Bool,
        accentIconColor: Color?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(accentIconColor ?? (isActive ? Color.primary : Color.secondary))

                Text(title)
                    .font(.system(size: 13.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? Color.primary : Color.secondary)
                    .lineLimit(1)

                Text("\(count)")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isActive ? Color.primary.opacity(0.82) : Color.secondary.opacity(0.75))
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                isActive
                                    ? AppTheme.subtleFill(for: colorScheme)
                                    : Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04)
                            )
                    )
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                        }
                        .shadow(
                            color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.05),
                            radius: 5,
                            x: 0,
                            y: 1.5
                        )
                        .matchedGeometryEffect(id: "server-picker-segment-pill", in: filterTabNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Candidate Row & Helpful Empty State

    private func candidateNodeRow(_ node: ServerNode, isSelected: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                Task {
                    await store.selectNode(node)
                    dismiss()
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        if isSelected {
                            Circle()
                                .fill(Color.primary)
                                .frame(width: 20, height: 20)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        } else {
                            Circle()
                                .strokeBorder(Color.secondary.opacity(0.32), lineWidth: 1.4)
                                .frame(width: 20, height: 20)
                        }
                    }
                    .frame(width: 22)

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

                    Spacer(minLength: 6)

                    LatencyIndicatorView(
                        node: node,
                        isPinging: store.pingingNodeIDs.contains(node.id)
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Subtle trailing star button so users can favorite/unfavorite directly inside the picker sheet
            Button {
                HapticsManager.playLightTap()
                withAnimation(.snappy(duration: 0.22)) {
                    store.toggleFavorite(node.id)
                }
            } label: {
                Image(systemName: node.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(node.isFavorite ? Color.orange : Color.secondary.opacity(0.40))
                    .frame(width: 30, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(node.isFavorite ? tr("取消收藏") : tr("收藏节点"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            }
        }
    }

    private var emptyCandidateStateView: some View {
        VStack(spacing: 10) {
            Image(systemName: favoritesOnly && searchText.isEmpty ? "star.slash" : (store.nodes.isEmpty ? "server.rack" : "magnifyingglass"))
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 2)

            Text(
                favoritesOnly && searchText.isEmpty
                    ? tr("暂无收藏节点")
                    : (store.nodes.isEmpty ? tr("暂无可用服务器节点") : tr("暂无匹配节点"))
            )
            .font(AppTheme.rowTitleMediumFont)
            .foregroundStyle(.secondary)

            if favoritesOnly && searchText.isEmpty {
                Text(tr("点击节点右侧星标即可加入收藏，方便快速切换"))
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            } else if store.nodes.isEmpty {
                Button {
                    showingManualCreateSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(tr("手动创建节点"))
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(SuperRayBrandPalette.themeBlueLight)
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    // MARK: - macOS Clean Symmetrical In-Sheet Header & Search Bar

    #if os(macOS)
    private func macSheetTopHeader(candidates: [ServerNode]) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Text(tr("选择节点"))
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    // Standalone Top-Left Batch Speed Test Pill
                    Button {
                        triggerBatchPing(for: candidates)
                    } label: {
                        HStack(spacing: 6) {
                            SpeedTestIconView(
                                size: 17,
                                isTesting: store.isPinging,
                                isDisabled: candidates.isEmpty && !store.isPinging
                            )
                            Text(store.isPinging ? tr("停止测速") : tr("批量测速"))
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(candidates.isEmpty && !store.isPinging ? .tertiary : .primary)
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                }
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(candidates.isEmpty && !store.isPinging)

                    Spacer(minLength: 12)

                    // Standalone Top-Right Circular Close `xmark` Button
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(
                                Circle()
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        Circle()
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .help(tr("关闭"))
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(tr("搜索节点"), text: $searchText)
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
            .frame(height: 35)
            .background(
                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                    }
            )
        }
    }
    #endif
}
