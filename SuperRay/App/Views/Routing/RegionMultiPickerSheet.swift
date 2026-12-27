import SwiftUI

struct RegionMultiPickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let initialCodes: [String]
    let policy: RegionIPRoutePolicy
    var replacingCode: String? = nil
    var onSave: ([String]) -> Void

    @State private var selectedSet: Set<String>
    @State private var orderedSelection: [String]
    @State private var searchText: String = ""
    @State private var activeContinent: GeoIPContinentGroup = .all

    init(
        initialCodes: [String],
        policy: RegionIPRoutePolicy,
        replacingCode: String? = nil,
        onSave: @escaping ([String]) -> Void
    ) {
        let normalized = GeoIPRegionCatalog.normalizeCodes(initialCodes)
        self.initialCodes = normalized
        self.policy = policy
        self.replacingCode = replacingCode?.uppercased()
        self.onSave = onSave
        _selectedSet = State(initialValue: Set(normalized))
        _orderedSelection = State(initialValue: normalized)
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredRegions: [GeoIPRegionItem] {
        GeoIPRegionCatalog.sortedRegionsForActiveLanguage().filter { region in
            switch activeContinent {
            case .all:
                break
            case .selected:
                if !selectedSet.contains(region.code) { return false }
            default:
                if region.continent != activeContinent { return false }
            }
            return region.matches(searchText)
        }
    }

    private var commonRegions: [GeoIPRegionItem] {
        GeoIPRegionCatalog.suggestedCodes.compactMap { GeoIPRegionCatalog.item(for: $0) }
    }

    var body: some View {
        AdaptiveModalSheet(
            title: replacingCode == nil ? tr("选择国家与地区") : tr("修改国家与地区"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: orderedSelection.isEmpty ? tr("完成") : trFormat("完成 (%lld)", orderedSelection.count),
            onConfirm: {
                onSave(orderedSelection)
                dismiss()
            }
        ) {
            CenteredPageScroll {
                if let target = replacingCode {
                    HStack(spacing: 10) {
                        RegionFlagBadge(code: target, width: 27, height: 18, cornerRadius: 4)
                        Text(trFormat("正在修改「%@」— 点击任意新国家即可替换，也可继续多选或取消勾选", GeoIPRegionCatalog.displayName(for: target)))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(AppTheme.elevatedCardFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    }
                }

                searchAndFilterHeader

                if !orderedSelection.isEmpty && activeContinent != .selected {
                    selectedHorizontalStrip
                }

                if !isSearching && activeContinent == .all {
                    detectedIPRecommendationSection
                    commonRegionsSection
                }

                allRegionsSection
            }
            .task {
                await store.refreshDetectedPublicIP()
            }
        }
        .adaptiveSheetFrame(minWidth: 560, idealWidth: 640, minHeight: 560, idealHeight: 670)
    }

    // MARK: - Clean Search & Continent Filter

    private var searchAndFilterHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField(tr("搜索国家或地区"), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(AppTheme.rowTitleFont)
                    .foregroundStyle(.primary)
                    .disableAutocapitalizationIfSupported()
                    .autocorrectionDisabled()

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GeoIPContinentGroup.allCases) { group in
                        let isActive = activeContinent == group
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                activeContinent = group
                            }
                        } label: {
                            Text(tabTitle(for: group))
                                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6.5)
                                .background {
                                    Capsule()
                                        .fill(
                                            isActive
                                                ? Color.primary
                                                : AppTheme.elevatedCardFill(for: colorScheme)
                                        )
                                        .overlay {
                                            if !isActive {
                                                Capsule()
                                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                            }
                                        }
                                }
                                .foregroundStyle(
                                    isActive
                                        ? (colorScheme == .dark ? Color.black : Color.white)
                                        : Color.primary
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func tabTitle(for group: GeoIPContinentGroup) -> String {
        switch group {
        case .selected:
            return orderedSelection.isEmpty ? group.title : trFormat("已选 %d", orderedSelection.count)
        default:
            return group.title
        }
    }

    // MARK: - Compact Horizontal Selected Strip

    private var selectedHorizontalStrip: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(orderedSelection, id: \.self) { code in
                        Button {
                            toggleRegion(code)
                        } label: {
                            HStack(spacing: 6) {
                                RegionFlagBadge(code: code, width: 21, height: 14, cornerRadius: 3.5)
                                Text(GeoIPRegionCatalog.displayName(for: code))
                                    .font(.system(size: 13, weight: .medium))
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background {
                                Capsule()
                                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            }
                            .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button(tr("清空")) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    selectedSet.removeAll()
                    orderedSelection.removeAll()
                }
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Color.red)
            .buttonStyle(.plain)
        }
    }

    // MARK: - Automatic Current IP Location Recommendation

    private var detectedIPRecommendationSection: some View {
        SurfaceGroup(title: "智能推荐（当前 IP 所在地）") {
            if let detected = store.detectedPublicIP,
               let region = GeoIPRegionCatalog.item(for: detected.countryCode) {
                let isSelected = selectedSet.contains(region.code)
                HStack(spacing: 12) {
                    Button {
                        toggleRegion(region.code)
                    } label: {
                        HStack(spacing: 12) {
                            RegionFlagBadge(code: region.code, width: 30, height: 20, cornerRadius: 4.5)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(region.localizedName)
                                        .font(AppTheme.rowTitleMediumFont)
                                        .foregroundStyle(.primary)

                                    Text(tr("当前网络"))
                                        .font(.system(size: 11, weight: .medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                        .foregroundStyle(.secondary)
                                }

                                Text(detectedLocationSubtitle(detected))
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20))
                                .foregroundStyle(isSelected ? Color.primary : Color.secondary.opacity(0.32))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await store.refreshDetectedPublicIP(force: true) }
                    } label: {
                        if store.isDetectingPublicIP {
                            ProgressView()
                                .controlSize(.small)
                                .frame(width: 24, height: 24)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.tertiary)
                                .frame(width: 24, height: 24)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 11)
            } else if store.isDetectingPublicIP {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(tr("正在识别当前网络所在国家与地区…"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.vertical, 12)
            } else {
                Button {
                    Task { await store.refreshDetectedPublicIP(force: true) }
                } label: {
                    HStack(spacing: 10) {
                        TonalIconWell(systemImage: "location")
                        Text(tr("点击识别当前 IP 所在国家或地区"))
                            .font(AppTheme.secondaryValueFont)
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func detectedLocationSubtitle(_ info: DetectedPublicIPInfo) -> String {
        if let city = info.city, !city.isEmpty {
            return "\(city) · \(info.ip)"
        }
        return info.ip
    }

    // MARK: - Common Regions Section

    private var commonRegionsSection: some View {
        SurfaceGroup(title: "常用国家与地区") {
            ForEach(Array(commonRegions.enumerated()), id: \.element.code) { index, region in
                if index > 0 {
                    SurfaceDivider(leadingInset: 56)
                }
                regionRow(region)
            }
        }
    }

    // MARK: - Full 250 Regions Section

    private var allRegionsSection: some View {
        let items = filteredRegions

        return SurfaceGroup(
            title: activeContinent == .selected ? "已选国家与地区" : trFormat("全部国家与地区 (%d)", items.count)
        ) {
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: activeContinent == .selected ? "globe" : "magnifyingglass")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text(activeContinent == .selected ? tr("尚未选择任何国家或地区") : tr("未找到匹配的国家或地区"))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.code) { index, region in
                        if index > 0 {
                            SurfaceDivider(leadingInset: 56)
                        }
                        regionRow(region)
                    }
                }
            }
        }
    }

    private func regionRow(_ region: GeoIPRegionItem) -> some View {
        let isSelected = selectedSet.contains(region.code)

        return Button {
            toggleRegion(region.code)
        } label: {
            HStack(spacing: 12) {
                RegionFlagBadge(code: region.code, width: 30, height: 20, cornerRadius: 4.5)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(region.localizedName)
                        .font(isSelected ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)

                    Text(region.secondaryDisplayLabel)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text(region.code)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(
                        isSelected
                            ? Color.primary
                            : Color.secondary.opacity(0.30)
                    )
            }
            .padding(.vertical, 10.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @State private var hasAppliedInitialReplace = false

    private func toggleRegion(_ rawCode: String) {
        let code = rawCode.uppercased()
        withAnimation(.easeInOut(duration: 0.15)) {
            if let target = replacingCode,
               !hasAppliedInitialReplace,
               code != target,
               !selectedSet.contains(code) {
                // First new selection in '修改' mode smoothly replaces the target country in-place
                hasAppliedInitialReplace = true
                selectedSet.remove(target)
                selectedSet.insert(code)
                if let idx = orderedSelection.firstIndex(of: target) {
                    orderedSelection[idx] = code
                } else {
                    orderedSelection.append(code)
                }
                return
            }

            if selectedSet.contains(code) {
                selectedSet.remove(code)
                orderedSelection.removeAll { $0 == code }
            } else {
                selectedSet.insert(code)
                orderedSelection.append(code)
            }
        }
    }
}
