import NetworkExtension
import SwiftUI

struct TunnelSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var newExcludedCIDR = ""
    @State private var confirmResetVPN = false
    @State private var isInstallingUtun = false

    var body: some View {
        @Bindable var bindableStore = store

        CenteredPageScroll {
            utunPermissionPackageCard

            SurfaceGroup(
                title: "虚拟网卡（utun）与隧道 DNS",
                footer: "配置 Apple Network Extension 虚拟接口地址及系统层 DNS。"
            ) {
                SurfaceInputRow(
                    title: "TUN IPv4",
                    placeholder: "198.18.0.1",
                    text: $bindableStore.tunnel.tunIPv4,
                    monospaced: true
                )
                SurfaceDivider(leadingInset: 0)
                SurfaceInputRow(
                    title: "隧道 IPv4 DNS",
                    placeholder: "1.1.1.1",
                    text: $bindableStore.tunnel.tunDnsIPv4,
                    monospaced: true
                )
                SurfaceDivider(leadingInset: 0)
                SurfaceToggleRow(
                    title: "启用 IPv6 双栈隧道",
                    systemImage: "6.circle",
                    subtitle: "同时支持 IPv4 与 IPv6 网络传输",
                    isOn: $bindableStore.tunnel.enableIPv6
                )

                if store.tunnel.enableIPv6 {
                    SurfaceDivider(leadingInset: 0)
                    SurfaceInputRow(
                        title: "隧道 IPv6 DNS",
                        placeholder: "2606:4700:4700::1111",
                        text: $bindableStore.tunnel.tunDnsIPv6,
                        monospaced: true
                    )
                }

                SurfaceDivider(leadingInset: 0)
                SurfaceToggleRow(
                    title: "启用 DNS-over-TLS (DoT)",
                    systemImage: "lock.shield",
                    isOn: $bindableStore.tunnel.enableDoT
                )

                if store.tunnel.enableDoT {
                    SurfaceDivider(leadingInset: 0)
                    SurfaceInputRow(
                        title: "DoT 主机名",
                        placeholder: "cloudflare-dns.com",
                        text: $bindableStore.tunnel.dotServerName,
                        monospaced: true
                    )
                }
            }

            SurfaceGroup(title: "系统网络接管与隐私") {
                SurfaceToggleRow(
                    title: "严格接管全部流量",
                    systemImage: "network.badge.shield.half.filled",
                    subtitle: "接管设备上所有应用与后台网络连接",
                    isOn: $bindableStore.tunnel.includeAllNetworks
                )
                SurfaceDivider()
                SurfaceToggleRow(
                    title: "排除本地局域网与隔空投送",
                    systemImage: "airplayaudio",
                    isOn: $bindableStore.tunnel.excludeLocalNetworks
                )
                SurfaceDivider()
                SurfaceToggleRow(
                    title: "排除 Apple APNs 推送通道",
                    systemImage: "bell.badge",
                    subtitle: "防止后台推送中断并降低待机功耗",
                    isOn: $bindableStore.tunnel.excludeAPNs
                )
                SurfaceDivider()
                SurfaceToggleRow(
                    title: "排除运营商基础蜂窝服务",
                    systemImage: "antenna.radiowaves.left.and.right",
                    isOn: $bindableStore.tunnel.excludeCellularServices
                )

                if !store.tunnel.includeAllNetworks {
                    SurfaceDivider()
                    SurfaceToggleRow(
                        title: "弱化系统状态栏 VPN 标记",
                        systemImage: "eye.slash",
                        isOn: $bindableStore.tunnel.hideVpnIcon
                    )
                }
            }

            SurfaceGroup(
                title: "智能网络场景自动连接（常驻守护 / On-Demand）",
                footer: "支持为不同 Wi-Fi (SSID)、蜂窝移动网与有线以太网分别绑定默认节点、指定单节点、负载均衡组或纯直连待命。"
            ) {
                SurfaceNavigationRow(
                    title: "配置多条件网络场景自动化",
                    systemImage: "wifi.router",
                    subtitle: store.currentPhysicalNetworkDisplayTitle,
                    value: store.tunnel.automation.isEnabled ? store.tunnel.automation.strategy.localizedShortTitle : tr("未开启")
                ) {
                    SmartNetworkAutomationView()
                }
            }

            if !store.tunnel.includeAllNetworks {
                SurfaceGroup(title: "排除路由网段（CIDR）") {
                    ForEach(Array(store.tunnel.excludedRoutes.enumerated()), id: \.element) { index, cidr in
                        if index > 0 {
                            SurfaceDivider(leadingInset: 0)
                        }
                        HStack {
                            Text(cidr)
                                .font(AppTheme.secondaryValueFont.monospaced())
                                .foregroundStyle(.primary)
                            Spacer()
                            Button(role: .destructive) {
                                store.tunnel.excludedRoutes.removeAll { $0 == cidr }
                                store.savePersistedState()
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(Color.red.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 10)
                    }

                    if !store.tunnel.excludedRoutes.isEmpty {
                        SurfaceDivider(leadingInset: 0)
                    }

                    HStack(spacing: 10) {
                        let isAddDisabled = newExcludedCIDR.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        TextField(tr("新增网段，如 192.168.50.0/24"), text: $newExcludedCIDR)
                            .textFieldStyle(.plain)
                            .font(AppTheme.secondaryValueFont.monospaced())
                            .foregroundStyle(.primary)
                            #if os(macOS)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                    }
                            )
                            #endif
                            .disableAutocapitalizationIfSupported()
                            .autocorrectionDisabled()

                        Button {
                            let clean = newExcludedCIDR.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty, !store.tunnel.excludedRoutes.contains(clean) else { return }
                            store.tunnel.excludedRoutes.append(clean)
                            newExcludedCIDR = ""
                            store.savePersistedState()
                        } label: {
                            Text(tr("添加"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(isAddDisabled ? Color.secondary.opacity(0.6) : Color.white)
                                .padding(.horizontal, 13)
                                .frame(height: 30)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isAddDisabled ? AppTheme.subtleFill(for: colorScheme) : SuperRayBrandPalette.themeBlueLight)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(isAddDisabled)
                    }
                    .padding(.vertical, 10)
                }
            }

            SurfaceGroup {
                Button {
                    store.tunnel = SuperRayTunnelOptions()
                    store.savePersistedState()
                    store.showBanner(tr("已恢复默认隧道参数"), tone: .info)
                } label: {
                    HStack {
                        AppleRowLabel(title: "恢复默认隧道设置", systemImage: "arrow.counterclockwise")
                        Spacer()
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                SurfaceDivider()

                Button(role: .destructive) {
                    confirmResetVPN = true
                } label: {
                    HStack {
                        AppleRowLabel(
                            title: "移除系统 VPN 描述文件",
                            systemImage: "trash",
                            destructive: true
                        )
                        Spacer()
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .subpageHeader(tr("系统网络扩展")) {
            Button {
                Task { await store.refreshUtunPermissionStatus() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
        }
        .task {
            await store.refreshUtunPermissionStatus()
        }
        .onChange(of: store.tunnel) { _, _ in
            Task { await store.syncOnDemandRulesToSystemVPN() }
        }
        .confirmationDialog(
            tr("移除系统 VPN 描述文件？"),
            isPresented: $confirmResetVPN,
            titleVisibility: .visible
        ) {
            Button(tr("移除描述文件"), role: .destructive) {
                Task { await store.resetSystemVPNProfile() }
            }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("不会删除任何节点或订阅数据；下次连接时系统将重新请求 VPN 授权。"))
        }
    }

    // MARK: - NetworkExtension `utun` Permission Package & Live Kernel Interface Status Card

    private var utunPermissionPackageCard: some View {
        let snap = store.utunPermissionSnapshot

        return SurfaceGroup(
            title: "虚拟网卡扩展状态",
            footer: snap.hasNetworkExtensionEntitlement
                ? "系统网络扩展权限已就绪，可通过虚拟网卡接管全系统 TCP / UDP 网络连接。"
                : "当前运行环境未启用系统虚拟网卡扩展权限，连接时将自动使用系统代理模式保障网络畅通。"
        ) {
            utunStatusRow(
                title: "虚拟网卡扩展组件",
                isReady: snap.tunnelPluginEmbedded,
                statusText: snap.tunnelPluginEmbedded ? tr("已就绪") : tr("未安装")
            )

            SurfaceDivider(leadingInset: 0)

            utunStatusRow(
                title: "系统网络扩展授权",
                isReady: snap.hasNetworkExtensionEntitlement,
                statusText: snap.hasNetworkExtensionEntitlement ? tr("已授权") : tr("未启用")
            )

            SurfaceDivider(leadingInset: 0)

            utunStatusRow(
                title: "系统 VPN 配置状态",
                isReady: snap.systemVPNProfileInstalled && snap.systemVPNProfileEnabled,
                statusText: snap.systemVPNProfileInstalled
                    ? (snap.systemVPNProfileEnabled ? tr("已安装启用") : tr("已安装未启用"))
                    : tr("待授权安装")
            )

            SurfaceDivider(leadingInset: 0)

            HStack {
                Text(tr("当前虚拟网卡接口"))
                    .font(AppTheme.rowTitleFont)
                    .foregroundStyle(.primary)
                Spacer()
                Text(snap.activeUtunInterfaceName ?? tr("未挂载（待机）"))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(snap.activeUtunInterfaceName != nil ? Color.green : Color.secondary)
            }
            .padding(.vertical, 10)

            SurfaceDivider(leadingInset: 0)

            Button {
                isInstallingUtun = true
                Task {
                    await store.installAndAuthorizeUtunPermission()
                    isInstallingUtun = false
                }
            } label: {
                HStack(spacing: 8) {
                    if isInstallingUtun {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    Text(
                        snap.systemVPNProfileInstalled
                            ? tr("重新同步并校验系统 utun 虚拟网卡权限")
                            : tr("安装并授权系统 utun 虚拟网卡权限")
                    )
                    .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(snap.hasNetworkExtensionEntitlement ? Color.white : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            snap.hasNetworkExtensionEntitlement
                                ? SuperRayBrandPalette.themeBlueLight
                                : AppTheme.subtleFill(for: colorScheme)
                        )
                        .overlay {
                            if !snap.hasNetworkExtensionEntitlement {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                            }
                        }
                )
            }
            .buttonStyle(.plain)
            .disabled(isInstallingUtun)
            .padding(.vertical, 8)
        }
    }

    private func utunStatusRow(title: String, isReady: Bool, statusText: String) -> some View {
        HStack(spacing: 10) {
            Text(tr(title))
                .font(AppTheme.rowTitleFont)
                .foregroundStyle(.primary)
            Spacer()
            HStack(spacing: 5) {
                Circle()
                    .fill(isReady ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(statusText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isReady ? .primary : .secondary)
            }
        }
        .padding(.vertical, 10)
    }
}
