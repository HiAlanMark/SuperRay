import SwiftUI

struct GeodataUpdateSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedSource: GeodataUpstreamSource = .projectXOfficial
    @State private var customGeoIPURL: String = ""
    @State private var customGeoSiteURL: String = ""
    @State private var isUpdating: Bool = false
    @State private var progressStage: String = ""
    @State private var errorMessage: String?
    @State private var confirmRestoreBundled: Bool = false

    var body: some View {
        AdaptiveModalSheet(
            title: tr("GeoIP 路由数据库更新"),
            confirmTitle: tr("完成"),
            isConfirmDisabled: isUpdating,
            onConfirm: { dismiss() }
        ) {
            CenteredPageScroll {
                currentDatabaseStatusCard

                upstreamSourceSelectionCard

                if selectedSource == .customURL {
                    customURLInputCard
                }

                updateActionCard
            }
            .confirmationDialog(
                tr("恢复软件内置默认 GeoIP 数据库？"),
                isPresented: $confirmRestoreBundled,
                titleVisibility: .visible
            ) {
                Button(tr("恢复内置默认库"), role: .destructive) {
                    Task { await store.restoreBundledGeodataDatabases() }
                }
                Button(tr("取消"), role: .cancel) {}
            } message: {
                Text(tr("将恢复为软件内置的默认全球国家/地区 IP 与域名分流规则库。"))
            }
        }
        .adaptiveSheetFrame(minWidth: 540, idealWidth: 600, minHeight: 520, idealHeight: 620)
    }

    // MARK: - Current GeoIP / GeoSite Status

    private var currentDatabaseStatusCard: some View {
        let sizes = GeodataUpdateService.currentFileSizes()

        return SurfaceGroup(title: "当前数据库状态") {
            HStack(spacing: 12) {
                TonalIconWell(systemImage: "globe.asia.australia.fill", active: true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("geoip.dat · geosite.dat")
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)

                        Text(store.installedGeodata == nil ? tr("内置库") : tr("已在线更新"))
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            .foregroundStyle(.secondary)
                    }

                    Text(
                        trFormat(
                            "国家/地区 IP 分类：%d · 域名分类：%d · 总大小 %@ ",
                            store.geoipCategoryCount ?? 250,
                            store.geositeCategoryCount ?? 1500,
                            TrafficFormatter.formatBytes(sizes.geoipBytes + sizes.geositeBytes)
                        )
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                    if let rec = store.installedGeodata {
                        Text(trFormat("上次更新于 %@", rec.updatedAt.formatted(date: .abbreviated, time: .shortened)))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: 4)
            }
            .padding(.vertical, 12)

            if store.installedGeodata != nil {
                SurfaceDivider(leadingInset: 0)

                Button(role: .destructive) {
                    confirmRestoreBundled = true
                } label: {
                    HStack(spacing: 10) {
                        TonalIconWell(systemImage: "arrow.uturn.backward", destructive: true)
                        Text(tr("恢复软件内置默认数据库"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(Color.red)
                        Spacer()
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isUpdating)
            }
        }
    }

    // MARK: - Upstream Source Picker

    private var upstreamSourceSelectionCard: some View {
        SurfaceGroup(
            title: "选择规则库更新源",
            footer: "无需升级软件版本，即可在线更新全球国家与地区 IP 地址库。"
        ) {
            ForEach(Array(GeodataUpstreamSource.allCases.enumerated()), id: \.element.id) { index, src in
                if index > 0 {
                    SurfaceDivider(leadingInset: 42)
                }
                let isSelected = selectedSource == src
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectedSource = src
                    }
                } label: {
                    HStack(spacing: 12) {
                        TonalIconWell(
                            systemImage: src == .customURL ? "link" : "arrow.down.doc",
                            active: isSelected
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(src.title)
                                .font(isSelected ? AppTheme.rowTitleMediumFont : AppTheme.rowTitleFont)
                                .foregroundStyle(.primary)
                            Text(src.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(isSelected ? SuperRayBrandPalette.themeBlueLight : Color.secondary.opacity(0.32))
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isUpdating)
            }
        }
    }

    private var customURLInputCard: some View {
        SurfaceGroup(title: "自定义数据库直链") {
            SurfaceInputRow(
                title: "GeoIP 地址",
                placeholder: "https://example.com/geoip.dat",
                text: $customGeoIPURL,
                monospaced: true,
                keyboard: .url
            )
            SurfaceDivider(leadingInset: 0)
            SurfaceInputRow(
                title: "GeoSite 地址",
                placeholder: "选填，https://example.com/geosite.dat",
                text: $customGeoSiteURL,
                monospaced: true,
                keyboard: .url
            )
        }
    }

    private var updateActionCard: some View {
        SurfaceGroup(contentPadding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
            VStack(alignment: .leading, spacing: 10) {
                if let errorMessage {
                    Text(errorMessage)
                        .font(AppTheme.metaFont)
                        .foregroundStyle(Color.red)
                }

                if isUpdating {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text(progressStage)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                } else {
                    Button {
                        Task { await runDatabaseUpdate() }
                    } label: {
                        Text(tr("立即在线更新 GeoIP 与路由数据库"))
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(SuperRayBrandPalette.themeBlueLight)
                            )
                            .foregroundStyle(Color.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedSource == .customURL && customGeoIPURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func runDatabaseUpdate() async {
        isUpdating = true
        errorMessage = nil
        do {
            try await store.updateGeodataDatabases(
                source: selectedSource,
                customGeoIPURL: customGeoIPURL,
                customGeoSiteURL: customGeoSiteURL
            ) { stage in
                self.progressStage = stage
            }
        } catch {
            errorMessage = error.localizedDescription
            store.showBanner(error.localizedDescription, tone: .error)
        }
        isUpdating = false
    }
}
