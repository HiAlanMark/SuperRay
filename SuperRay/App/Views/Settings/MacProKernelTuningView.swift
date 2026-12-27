#if os(macOS)
import SwiftUI

struct MacProKernelTuningView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var isPresentedAsSheet: Bool = false

    @State private var socksPortText: String = "10809"
    @State private var httpPortText: String = "10810"
    @State private var capturePortText: String = "10888"
    @State private var isReloading: Bool = false
    @State private var showingCompiledJSONSheet: Bool = false

    var body: some View {
        Group {
            if isPresentedAsSheet {
                AdaptiveModalSheet(
                    title: tr("Mac 网络高级调优"),
                    cancelTitle: tr("关闭"),
                    onCancel: { dismiss() },
                    confirmTitle: store.connectionStatus == .connected ? tr("保存并立即应用") : tr("保存参数"),
                    isConfirmLoading: isReloading,
                    onConfirm: {
                        commitPortTextFields()
                        Task {
                            isReloading = true
                            await store.applyMacProHotReload()
                            isReloading = false
                            dismiss()
                        }
                    }
                ) {
                    tuningScrollBody
                }
                .adaptiveSheetFrame(minWidth: 680, idealWidth: 760, minHeight: 620, idealHeight: 740)
            } else {
                tuningScrollBody
                    .subpageHeader(tr("Mac 网络高级调优")) {
                        Button {
                            commitPortTextFields()
                            Task {
                                isReloading = true
                                await store.applyMacProHotReload()
                                isReloading = false
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if isReloading {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "bolt.badge.clock")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                Text(store.connectionStatus == .connected ? tr("保存并立即应用") : tr("保存参数"))
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight))
                        }
                        .buttonStyle(.plain)
                        .disabled(isReloading)
                    }
            }
        }
        .onAppear {
            syncTextFieldsFromStore()
        }
        .sheet(isPresented: $showingCompiledJSONSheet) {
            compiledRuntimePreviewSheet
        }
    }

    private var tuningScrollBody: some View {
        @Bindable var bindableStore = store

        return CenteredPageScroll {
            liveEngineStatusBanner

            // 1. Local Ports, Listen Bind & System Proxy Bypass
            SurfaceGroup(
                title: "本地监听端口、绑定地址与系统代理绕过",
                footer: "支持自定义固定 SOCKS5 / HTTP 端口；关闭「仅绑定本机回环」后监听 0.0.0.0，可供本机 Docker、虚拟机或局域网设备直接接入。"
            ) {
                portEditorRow(
                    title: "首选 SOCKS5 端口",
                    subtitle: "默认 10809，支持 TCP + UDP 代理转发",
                    text: $socksPortText
                ) { parsed in
                    store.preferences.macPro.preferredSocksPort = parsed
                    store.savePersistedState()
                }

                SurfaceDivider(leadingInset: 0)

                portEditorRow(
                    title: "首选 HTTP / HTTPS 端口",
                    subtitle: "默认 10810，供系统全局代理与终端 HTTP_PROXY 使用",
                    text: $httpPortText
                ) { parsed in
                    store.preferences.macPro.preferredHttpPort = parsed
                    store.savePersistedState()
                }

                SurfaceDivider(leadingInset: 0)

                portEditorRow(
                    title: "内置深度抓包代理端口",
                    subtitle: "默认 10888，供工具箱 HTTP/HTTPS 抓包器独立监听",
                    text: $capturePortText
                ) { parsed in
                    store.preferences.macPro.captureProxyPort = parsed
                    store.savePersistedState()
                }

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "端口冲突时自动避让空闲端口",
                    systemImage: "arrow.triangle.branch",
                    subtitle: "关闭后若首选端口被占用将直接报错提示，便于严格固定端口场景",
                    isOn: $bindableStore.preferences.macPro.autoFallbackOnPortConflict
                )

                SurfaceDivider()

                SurfaceToggleRow(
                    title: "仅绑定本机安全回环 (127.0.0.1)",
                    systemImage: "lock.laptopcomputer",
                    subtitle: store.preferences.macPro.bindLoopbackOnly
                        ? "当前仅本机进程可访问代理端口"
                        : "当前监听 0.0.0.0（允许虚拟机与局域网接入）",
                    isOn: $bindableStore.preferences.macPro.bindLoopbackOnly
                )

                SurfaceDivider()

                SurfaceToggleRow(
                    title: "启用 SOCKS5 UDP Associate 转发",
                    systemImage: "wave.3.right",
                    subtitle: "支持 QUIC、游戏联机与语音实时 UDP 流量通过本地 SOCKS5",
                    isOn: $bindableStore.preferences.macPro.enableSocksUDP
                )

                SurfaceDivider()

                SurfaceToggleRow(
                    title: "启用 HTTP 入站透明代理支持",
                    systemImage: "arrow.left.arrow.right.square",
                    subtitle: "向本地 HTTP 入站代理启用透明转发 (allowTransparent)",
                    isOn: $bindableStore.preferences.macPro.httpAllowTransparent
                )

                SurfaceDivider(leadingInset: 0)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(tr("macOS 系统代理绕过域与网段 (Bypass List)"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        Button(tr("恢复标准列表")) {
                            store.preferences.macPro.systemProxyBypassList = MacDesktopProConfig.defaultBypassText
                            store.savePersistedState()
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .buttonStyle(.plain)
                    }

                    TextField(
                        MacDesktopProConfig.defaultBypassText,
                        text: $bindableStore.preferences.macPro.systemProxyBypassList,
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, design: .monospaced))
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                    )
                }
                .padding(.vertical, 10)
            }

            // 2. Xray Policy Level-0 Connection Pool, Timeouts & Buffer Size
            SurfaceGroup(
                title: "连接池、握手超时与转发缓冲区",
                footer: "高带宽桌面环境建议 512–2048 KB 缓冲区；低内存模式可设为 0 KB。"
            ) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("每连接内部转发缓存 (bufferSize)"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("增大缓存可提升千兆宽带并发吞吐上限"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(tr("缓存大小"), selection: $bindableStore.preferences.macPro.bufferSizeKB) {
                        Text(tr("0 KB（无缓冲）")).tag(0)
                        Text("128 KB").tag(128)
                        Text(tr("512 KB（标准）")).tag(512)
                        Text("1024 KB (1 MB)").tag(1024)
                        Text("2048 KB (2 MB)").tag(2048)
                        Text("4096 KB (4 MB)").tag(4096)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("协议握手超时 (handshake)"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("TLS / Reality / VMess 建立连接最大等待秒数"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    AdaptiveStepperRowControl(
                        displayValue: trFormat("%lld 秒", store.preferences.macPro.handshakeTimeoutSec),
                        value: $bindableStore.preferences.macPro.handshakeTimeoutSec,
                        range: 2...30
                    )
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("空闲连接保活时长 (connIdle)"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("无双向数据传输后自动回收底层连接的时间"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(tr("空闲超时"), selection: $bindableStore.preferences.macPro.connIdleTimeoutSec) {
                        Text(tr("60 秒")).tag(60)
                        Text(tr("180 秒")).tag(180)
                        Text(tr("300 秒（默认）")).tag(300)
                        Text(tr("600 秒")).tag(600)
                        Text(tr("1800 秒")).tag(1800)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                HStack {
                    Text(tr("下行关闭后上行等待 (uplinkOnly)"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    AdaptiveStepperRowControl(
                        displayValue: trFormat("%lld 秒", store.preferences.macPro.uplinkOnlySec),
                        value: $bindableStore.preferences.macPro.uplinkOnlySec,
                        range: 0...15
                    )
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                HStack {
                    Text(tr("上行关闭后下行等待 (downlinkOnly)"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    AdaptiveStepperRowControl(
                        displayValue: trFormat("%lld 秒", store.preferences.macPro.downlinkOnlySec),
                        value: $bindableStore.preferences.macPro.downlinkOnlySec,
                        range: 0...30
                    )
                }
                .padding(.vertical, 9)
            }

            // 3. Socket (`sockopt`) & Global `Mux.Cool` Multiplexing
            SurfaceGroup(
                title: "TCP 传输参数与全局多路复用 (Mux)",
                footer: "全局启用多路复用时会自动跳过不支持复用的流控节点，确保连接稳定兼容。"
            ) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TCP Fast Open (TFO)")
                            .font(AppTheme.rowTitleFont)
                        Text(tr("允许在 TCP SYN 首个握手包携带数据以减少 1 个 RTT"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("TCP Fast Open", selection: $bindableStore.preferences.macPro.tcpFastOpenPolicy) {
                        ForEach(MacTriStateOption.allCases) { opt in
                            Text(opt.title).tag(opt)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "启用 TCP_NODELAY（禁用 Nagle 算法）",
                    systemImage: "bolt.horizontal.icloud",
                    subtitle: "即时发送小数据包，降低 SSH、AI 流式对话与网页交互延迟",
                    isOn: $bindableStore.preferences.macPro.tcpNoDelay
                )

                SurfaceDivider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("TCP Keep-Alive 心跳探测间隔"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("防止路由器或运营商 NAT 提前掐断长连接"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(tr("Keep-Alive"), selection: $bindableStore.preferences.macPro.tcpKeepAliveIntervalSec) {
                        Text(tr("系统默认")).tag(0)
                        Text(tr("15 秒")).tag(15)
                        Text(tr("30 秒")).tag(30)
                        Text(tr("60 秒")).tag(60)
                        Text(tr("120 秒")).tag(120)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "全局覆盖开启 Mux.Cool 多路复用",
                    systemImage: "arrow.triangle.merge",
                    subtitle: "在单条物理 TLS 隧道上并发复用多条子请求，降低高频新建连接开销",
                    isOn: $bindableStore.preferences.macPro.overrideGlobalMux
                )

                if store.preferences.macPro.overrideGlobalMux {
                    SurfaceDivider()

                    HStack {
                        Text(tr("TCP 最大并发子流 (concurrency)"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        AdaptiveStepperRowControl(
                            displayValue: "\(store.preferences.macPro.globalMuxConcurrency)",
                            value: $bindableStore.preferences.macPro.globalMuxConcurrency,
                            range: 1...32
                        )
                    }
                    .padding(.vertical, 9)

                    SurfaceDivider(leadingInset: 0)

                    HStack {
                        Text(tr("XUDP 并发流上限 (xudpConcurrency)"))
                            .font(AppTheme.rowTitleFont)
                        Spacer()
                        AdaptiveStepperRowControl(
                            displayValue: "\(store.preferences.macPro.globalXudpConcurrency)",
                            value: $bindableStore.preferences.macPro.globalXudpConcurrency,
                            range: 1...32
                        )
                    }
                    .padding(.vertical, 9)
                }
            }

            // 4. Advanced DNS Engine & Sniffing Exclusions
            SurfaceGroup(
                title: "高级 DNS 引擎、EDNS 子网与流量嗅探细化",
                footer: "EDNS Client Subnet (clientIp) 可辅助权威 DNS 返回距离特定运营商更近的 CDN 节点 IP。"
            ) {
                HStack {
                    Text(tr("DNS 双栈查询策略 (queryStrategy)"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    Picker(tr("查询策略"), selection: $bindableStore.preferences.macPro.dnsQueryStrategy) {
                        ForEach(MacDNSQueryStrategy.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                SurfaceInputRow(
                    title: "EDNS 客户端子网 IP",
                    placeholder: "选填，如 223.5.5.5 或留空",
                    text: $bindableStore.preferences.macPro.dnsClientSubnet,
                    monospaced: true
                )

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "禁用内置 DNS 缓存 (disableCache)",
                    systemImage: "memorychip",
                    isOn: $bindableStore.preferences.macPro.disableDNSCache
                )

                SurfaceDivider()

                SurfaceToggleRow(
                    title: "禁用 DNS Fallback 回退匹配 (disableFallback)",
                    systemImage: "shield.slash",
                    isOn: $bindableStore.preferences.macPro.disableDNSFallback
                )

                SurfaceDivider()

                SurfaceToggleRow(
                    title: "仅使用连接元数据嗅探 (metadataOnly)",
                    systemImage: "eye.trianglebadge.exclamationmark",
                    subtitle: "开启后不读取应用层首包载荷，兼容服务端主动发包协议",
                    isOn: $bindableStore.preferences.macPro.sniffMetadataOnly
                )

                SurfaceDivider(leadingInset: 0)

                SurfaceInputRow(
                    title: "嗅探排除域名",
                    placeholder: "courier.push.apple.com",
                    text: $bindableStore.preferences.macPro.sniffDomainsExcluded,
                    monospaced: true
                )
            }

            // 5. Telemetry Sampling Rate, Live Connection Stream & Reset
            SurfaceGroup(title: "遥测采样精度、实时抓包流与操作") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("数据看板与吞吐波形采样间隔"))
                            .font(AppTheme.rowTitleFont)
                        Text(tr("高频采样提供更细腻的瞬时带宽波形，节能模式进一步降低后台唤醒"))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(tr("采样周期"), selection: $bindableStore.preferences.macPro.telemetryIntervalMs) {
                        Text(tr("500 毫秒（高频专业）")).tag(500)
                        Text(tr("1000 毫秒（标准 1Hz）")).tag(1000)
                        Text(tr("2000 毫秒（低功耗）")).tag(2000)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.vertical, 9)

                SurfaceDivider(leadingInset: 0)

                SurfaceToggleRow(
                    title: "开启实时连接流日志（供抓包嗅探器使用）",
                    systemImage: "waveform.path.ecg",
                    subtitle: "连接期间实时输出连接目标与分流命中轨迹至工具箱嗅探器",
                    isOn: $bindableStore.preferences.macPro.enableLiveAccessLogStream
                )

                SurfaceDivider()

                SurfaceToggleRow(
                    title: "顶部菜单栏常驻显示实时下行网速",
                    systemImage: "speedometer",
                    isOn: $bindableStore.preferences.macPro.menuBarShowLiveSpeed
                )

                SurfaceDivider(leadingInset: 0)

                HStack(spacing: 12) {
                    Button {
                        showingCompiledJSONSheet = true
                    } label: {
                        Label(tr("预览当前运行配置 JSON"), systemImage: "curlybraces")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button(role: .destructive) {
                        store.preferences.macPro = MacDesktopProConfig()
                        syncTextFieldsFromStore()
                        store.savePersistedState()
                        store.showBanner(tr("已恢复默认网络调优参数"), tone: .info)
                    } label: {
                        Label(tr("恢复全部默认专业参数"), systemImage: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.red)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 11)
            }
        }
        .onChange(of: store.preferences.macPro) { _, _ in
            store.savePersistedState()
        }
    }

    private var liveEngineStatusBanner: some View {
        let listenHost = store.preferences.macPro.bindLoopbackOnly ? "127.0.0.1" : "0.0.0.0"
        let activeSocks = store.activeLocalSocksPort ?? store.preferences.macPro.preferredSocksPort
        let activeHttp = store.activeLocalHttpPort ?? store.preferences.macPro.preferredHttpPort

        return SurfaceGroup(
            contentPadding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        ) {
            HStack(spacing: 14) {
                TonalIconWell(systemImage: "slider.horizontal.2.square.on.square", active: store.connectionStatus == .connected)

                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("本地监听与网络运行状态"))
                        .font(AppTheme.rowTitleMediumFont)
                    Text("\(listenHost) · SOCKS5 :\(activeSocks) · HTTP :\(activeHttp) · Buffer \(store.preferences.macPro.bufferSizeKB) KB · \(store.preferences.macPro.telemetryIntervalMs) ms")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if !isPresentedAsSheet {
                    Button {
                        commitPortTextFields()
                        Task {
                            isReloading = true
                            await store.applyMacProHotReload()
                            isReloading = false
                        }
                    } label: {
                        Text(store.connectionStatus == .connected ? tr("立即应用参数") : tr("已就绪"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(store.connectionStatus == .connected ? .white : .secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(
                                    store.connectionStatus == .connected
                                        ? SuperRayBrandPalette.themeBlueLight
                                        : AppTheme.subtleFill(for: colorScheme)
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.connectionStatus != .connected || isReloading)
                }
            }
        }
    }

    private func portEditorRow(
        title: String,
        subtitle: String,
        text: Binding<String>,
        onValidPort: @escaping (Int) -> Void
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title))
                    .font(AppTheme.rowTitleFont)
                Text(tr(subtitle))
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 10)
            TextField("10809", text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .frame(width: 84)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                )
                .onChange(of: text.wrappedValue) { _, newVal in
                    let digits = newVal.filter(\.isNumber)
                    if let p = Int(digits), (1025...65535).contains(p) {
                        onValidPort(p)
                    }
                }
        }
        .padding(.vertical, 9)
    }

    private func syncTextFieldsFromStore() {
        socksPortText = "\(store.preferences.macPro.preferredSocksPort)"
        httpPortText = "\(store.preferences.macPro.preferredHttpPort)"
        capturePortText = "\(store.preferences.macPro.captureProxyPort)"
    }

    private func commitPortTextFields() {
        if let s = Int(socksPortText.filter(\.isNumber)), (1025...65535).contains(s) {
            store.preferences.macPro.preferredSocksPort = s
        }
        if let h = Int(httpPortText.filter(\.isNumber)), (1025...65535).contains(h) {
            store.preferences.macPro.preferredHttpPort = h
        }
        if let c = Int(capturePortText.filter(\.isNumber)), (1025...65535).contains(c) {
            store.preferences.macPro.captureProxyPort = c
        }
        store.savePersistedState()
    }

    private var compiledRuntimePreviewSheet: some View {
        let previewJSON: String = {
            if !store.activeRuntimeJSON.isEmpty {
                return store.activeRuntimeJSON
            }
            if let sel = store.selectedNode {
                if sel.engineKind == .openVPN || sel.engineKind == .appleIKEv2 || sel.engineKind == .appleCiscoIPSec || sel.engineKind == .systemL2TP {
                    return sel.jsonText
                }
                if let compiled = try? XrayConfigCompiler.compileRuntimeConfig(
                    node: sel,
                    allNodes: store.nodes,
                    routing: store.routing,
                    tunnel: store.tunnel,
                    preferences: store.preferences,
                    metricsPort: store.activeMetricsPort ?? 18587,
                    useSimulatorSocksInbound: true,
                    simulatorSocksPort: store.preferences.macPro.preferredSocksPort,
                    httpProxyPort: store.preferences.macPro.preferredHttpPort
                ) {
                    return compiled
                }
            }
            return tr("请先导入或选择一个服务器节点以预览完整编译配置。")
        }()

        return AdaptiveModalSheet(
            title: tr("当前运行配置 JSON"),
            cancelTitle: tr("关闭"),
            onCancel: { showingCompiledJSONSheet = false },
            confirmTitle: tr("复制全部 JSON"),
            onConfirm: {
                PlatformClipboard.setString(previewJSON)
                store.showBanner(tr("已复制完整运行配置 JSON"), tone: .success)
            }
        ) {
            ScrollView {
                Text(previewJSON)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
        }
        .adaptiveSheetFrame(minWidth: 660, idealWidth: 740, minHeight: 520, idealHeight: 660)
    }
}
#endif
