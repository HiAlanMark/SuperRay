import SwiftUI

struct DiagnosticsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum TabKind: String, CaseIterable, Identifiable {
        case runtimeJSON = "运行配置"
        case errorLog = "错误日志"
        case accessLog = "访问日志"
        case torLog = "洋葱日志"

        var id: String { rawValue }

        var localizedTitle: String {
            tr(rawValue)
        }

        var fileName: String {
            switch self {
            case .runtimeJSON: return "runtime-xray.json"
            case .errorLog: return "error.log"
            case .accessLog: return "access.log"
            case .torLog: return "tor.log"
            }
        }
    }

    @State private var selectedKind: TabKind = .runtimeJSON
    @State private var logContent: String = ""

    var body: some View {
        CenteredPageScroll {
            environmentMetricsRow

            GlassSegmentedBar(
                items: TabKind.allCases.map { item in
                    .init(value: item, title: item.localizedTitle)
                },
                selection: $selectedKind,
                expandsToFillWidth: true,
                verticalItemPadding: 7.5,
                fontSize: 13
            )

            consoleInspectorCard
        }
        .subpageHeader(tr("诊断与日志")) {
            if selectedKind != .runtimeJSON {
                Button(role: .destructive) {
                    store.clearLogs()
                    reloadLog()
                } label: {
                    diagnosticsHeaderIcon(systemName: "trash", tint: .red)
                }
                .buttonStyle(.plain)
                .help(tr("清空日志"))
            }

            Button {
                reloadLog()
            } label: {
                diagnosticsHeaderIcon(systemName: "arrow.clockwise", tint: .primary)
            }
            .buttonStyle(.plain)
            .help(tr("刷新"))

            Button {
                PlatformClipboard.setString(displayedText)
                store.showBanner(tr("已复制到剪贴板"), tone: .success)
            } label: {
                diagnosticsHeaderIcon(systemName: "doc.on.doc", tint: .primary)
            }
            .buttonStyle(.plain)
            .help(tr("复制"))
        }
        .onAppear {
            reloadLog()
        }
        .onChange(of: selectedKind) { _, _ in
            reloadLog()
        }
    }

    @ViewBuilder
    private func diagnosticsHeaderIcon(systemName: String, tint: Color) -> some View {
        #if os(macOS)
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
            )
            .contentShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
        #else
        Image(systemName: systemName)
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
        #endif
    }

    // MARK: - 3-Tile Environment Overview

    private var environmentMetricsRow: some View {
        let appVer = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
        return HStack(spacing: 10) {
            metricSummaryTile(title: tr("软件版本"), value: "v\(appVer)")
            metricSummaryTile(title: tr("路由规则分类"), value: geodataCountSummary)
            metricSummaryTile(title: tr("当前状态"), value: store.connectionStatus.localizedTitle)
        }
    }

    private func metricSummaryTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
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

    private var geodataCountSummary: String {
        if let ip = store.geoipCategoryCount, let site = store.geositeCategoryCount {
            return "\(ip) / \(site)"
        }
        return tr("已就绪")
    }

    // MARK: - Console Code & Log Card

    private var consoleInspectorCard: some View {
        SurfaceGroup(
            contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 14, trailing: 14)
        ) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(AppTheme.statusColor(for: store.connectionStatus))
                        .frame(width: 7, height: 7)
                    Text(selectedKind.fileName)
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    PlatformClipboard.setString(displayedText)
                    store.showBanner(tr("已复制内容"), tone: .success)
                } label: {
                    Text(tr("复制"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(displayedText)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.88))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                    .fill(AppTheme.subtleFill(for: colorScheme))
            )
        }
    }

    private var displayedText: String {
        switch selectedKind {
        case .runtimeJSON:
            if !store.activeRuntimeJSON.isEmpty {
                return store.activeRuntimeJSON
            }
            if let node = store.selectedNode {
                if node.engineKind == .openVPN || node.engineKind == .appleIKEv2 || node.engineKind == .appleCiscoIPSec || node.engineKind == .systemL2TP {
                    return node.jsonText
                }
                if let preview = try? XrayConfigCompiler.compileRuntimeConfig(
                    node: node,
                    allNodes: store.nodes,
                    routing: store.routing,
                    tunnel: store.tunnel,
                    preferences: store.preferences,
                    metricsPort: 18587
                ) {
                    return preview
                }
            }
            return tr("// 选择任意节点后，此处将实时展示当前生效的运行配置 JSON。")
        case .errorLog, .accessLog, .torLog:
            return logContent
        }
    }

    private func reloadLog() {
        switch selectedKind {
        case .runtimeJSON:
            break
        case .errorLog:
            logContent = store.readRuntimeLog(errorLog: true)
        case .accessLog:
            logContent = store.readRuntimeLog(errorLog: false)
        case .torLog:
            let torURL = SuperRayConstants.runtimeDirectoryURL().appendingPathComponent("tor.log")
            if let text = try? String(contentsOf: torURL, encoding: .utf8), !text.isEmpty {
                logContent = text
            } else {
                logContent = tr("// 尚未产生 Tor 洋葱路由运行日志。连接 Tor 洋葱节点后将在此显示电路引导进度。")
            }
        }
    }
}
