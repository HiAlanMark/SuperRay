import SwiftUI

// MARK: - SuperRay Version Update Prompt Sheet (Update Now / Skip This Version / Never Remind)

struct AppVersionUpdatePromptSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    let release: AppVersionReleaseInfo

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("软件版本更新"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    Image(store.preferences.selectedIcon.previewAssetName(for: colorScheme))
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.10), radius: 10, x: 0, y: 4)
                        .padding(.top, 4)

                    VStack(spacing: 7) {
                        SuperRayWordmarkView(status: .disconnected, height: 24)

                        Text(trFormat("发现新版本 v%@", release.version))
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 6) {
                            Text(trFormat("当前版本 v%@", SuperRayConstants.appVersion))
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)

                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.tertiary)

                            Text("v\(release.version)")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    }

                    // Release Notes Box
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(tr("本次更新内容"))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if let dateText = release.releaseDateText, !dateText.isEmpty {
                                Text(dateText)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        Text(release.releaseNotes(for: store.preferences.language.resolvedLanguageCode))
                            .font(.system(size: 13))
                            .foregroundStyle(.primary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )

                    // 3 Clear User Choices: Update Now / Skip This Version / Never Remind
                    VStack(spacing: 10) {
                        Button {
                            openURL(release.downloadURL)
                            dismiss()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 14.5, weight: .semibold))
                                Text(tr("立即前往更新"))
                                    .font(.system(size: 14.5, weight: .semibold))
                            }
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 45)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(SuperRayBrandPalette.themeBlueLight)
                            )
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 10) {
                            Button {
                                store.skipAppVersionUpdate(release.version)
                                dismiss()
                            } label: {
                                Text(tr("跳过此版本"))
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 41)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(AppTheme.subtleFill(for: colorScheme))
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                                            }
                                    )
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.disableAutomaticAppUpdatePrompts()
                                dismiss()
                            } label: {
                                Text(tr("永不提示"))
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 41)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(AppTheme.subtleFill(for: colorScheme))
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.7)
                                            }
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
        #if os(macOS)
        .frame(width: 440, height: 470)
        #else
        .presentationDetents([.height(485), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        #endif
    }
}

// MARK: - Secondary Open-Source Kernels & Licenses Detail Sheet (Only visible after tapping the small button)

struct OpenSourceComponentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private struct ComponentItem: Identifiable {
        let id: String
        let name: String
        let license: String
        let roleDescription: String
        let repoURL: String
    }

    private var components: [ComponentItem] {
        [
            ComponentItem(
                id: "xray-core",
                name: "Xray-core",
                license: "MPL-2.0",
                roleDescription: tr("用于处理 VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、WireGuard 等协议连接与流量路由分流。"),
                repoURL: "https://github.com/XTLS/Xray-core"
            ),
            ComponentItem(
                id: "tor",
                name: "Tor",
                license: "BSD-3-Clause",
                roleDescription: tr("用于提供三跳洋葱路由匿名链路与 .onion 网络连接能力。"),
                repoURL: "https://gitlab.torproject.org/tpo/core/tor"
            ),
            ComponentItem(
                id: "quic-go",
                name: "quic-go",
                license: "MIT",
                roleDescription: tr("为自研 TUIC v5 原生扩展传输引擎提供 RFC 9000 QUIC 1.3、0-RTT 握手与 BBR 拥塞控制底层传输支持。"),
                repoURL: "https://github.com/quic-go/quic-go"
            ),
            ComponentItem(
                id: "utls-xcrypto",
                name: "uTLS & Go x/crypto",
                license: "BSD-3-Clause",
                roleDescription: tr("为自研 AnyTLS、ShadowTLS v3、SSH 隧道与 OpenVPN 原生引擎提供 TLS 指纹拟态及 AEAD 密码学原语支持。"),
                repoURL: "https://github.com/refraction-networking/utls"
            ),
            ComponentItem(
                id: "geodata",
                name: "domain-list-community & geoip",
                license: "MIT / CC-BY-SA-4.0",
                roleDescription: tr("提供全球国家与地区 IP 网段 (GeoIP) 及域名分类 (GeoSite) 离线匹配数据。"),
                repoURL: "https://github.com/v2fly/domain-list-community"
            ),
        ]
    }

    var body: some View {
        AdaptiveModalSheet(
            title: tr("开源组件与内核说明"),
            confirmTitle: tr("完成"),
            onConfirm: { dismiss() }
        ) {
            CenteredPageScroll {
                SurfaceGroup(
                    title: "开源组件使用说明",
                    footer: "以上开源项目均封装为经过稳定性与兼容性验证的内置本地组件，随 SuperRay 整体版本统一测试与迭代。"
                ) {
                    Text(tr("SuperRay 在客户端界面、多端体验与系统网络扩展层独立研发的同时，在底层协议兼容实现中使用了以下优秀开源项目与内核，特此说明并致谢："))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 12)
                }

                SurfaceGroup(title: "使用的开源内核与组件清单") {
                    ForEach(Array(components.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(item.name)
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundStyle(.primary)

                                Text(item.license)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                                    .foregroundStyle(.secondary)

                                Spacer()

                                if let url = URL(string: item.repoURL) {
                                    Link(destination: url) {
                                        HStack(spacing: 3) {
                                            Text(tr("源码仓库"))
                                                .font(.system(size: 12, weight: .medium))
                                            Image(systemName: "arrow.up.right")
                                                .font(.system(size: 10, weight: .semibold))
                                        }
                                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                    }
                                }
                            }

                            Text(item.roleDescription)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .lineSpacing(2.4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 11.5)
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, idealWidth: 580, minHeight: 490, idealHeight: 580)
    }
}
