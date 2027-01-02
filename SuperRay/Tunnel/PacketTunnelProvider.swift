import Darwin
import Foundation
import LibXray
import NetworkExtension

private let utunControlName = "com.apple.net.utun_control"

// Minimal kernel control declarations for Darwin utun fd lookup on iOS/iPadOS/Mac.
private let sysprotoControl: Int32 = 2
private let afSystem: UInt8 = 32
private let ctliocginfo: UInt = 0xC0644E03

private struct CtlInfo {
    var ctl_id: UInt32 = 0
    var ctl_name: (
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar
    ) = (
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    )
}

private struct SockaddrCtl {
    var sc_len: UInt8 = 0
    var sc_family: UInt8 = 0
    var ss_sysaddr: UInt16 = 0
    var sc_id: UInt32 = 0
    var sc_unit: UInt32 = 0
    var sc_reserved: (UInt32, UInt32, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0)
}

enum SuperRayTunnelError: LocalizedError {
    case missingStartSnapshot
    case unauthorizedLicenseLease
    case missingTunFileDescriptor
    case invalidExcludedRoute(String)
    case startXrayFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingStartSnapshot:
            return "未找到隧道启动快照，请先在 SuperRay 主界面选择节点并启动。"
        case .unauthorizedLicenseLease:
            return "正版授权凭证已过期或未通过校验，请打开 SuperRay 主界面完成授权验证。"
        case .missingTunFileDescriptor:
            return "无法获取系统 utun 虚拟网卡文件描述符。"
        case let .invalidExcludedRoute(cidr):
            return "无效的排除网段 CIDR：\(cidr)"
        case let .startXrayFailed(detail):
            return "内核启动失败：\(detail)"
        }
    }
}

final class PacketTunnelProvider: NEPacketTunnelProvider, @unchecked Sendable {
    private static let stateQueue = DispatchQueue(label: "com.superray.app.tunnel.state")
    private let lifecycle = XrayRuntimeLifecycle()
    private var pathMonitor: (generation: UInt64, monitor: PathChangeMonitor)?
    private var sceneNetworkObserver: PhysicalNetworkObserver?
    private var balancerDispatcher: ConcurrentBalancerDispatcher?
    private var activeExtraSidecarPlans: [ExtraCoreSidecarPlan] = []
    private var activeSceneRuntimeKey: String = "default-node"
    private var activeSceneIsDirectStandby: Bool = false
    private var activeSceneServerName: String = ""
    private var activeSceneProtocol: String = "VPN"
    private var activeSceneRoutingTitle: String = ""
    private var activeSceneRuleLabel: String = ""
    private var tunnelConnectedAt: Date?

    private var tunnelFileDescriptor: Int32? {
        var ctlInfo = CtlInfo()
        withUnsafeMutablePointer(to: &ctlInfo.ctl_name) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: ptr.pointee)) { buf in
                _ = strncpy(buf, utunControlName, 95)
            }
        }
        for fd: Int32 in 0...1024 {
            var addr = SockaddrCtl()
            var ret: Int32 = -1
            var len = socklen_t(MemoryLayout<SockaddrCtl>.size)
            withUnsafeMutablePointer(to: &addr) { addrPtr in
                addrPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    ret = getpeername(fd, sockPtr, &len)
                }
            }
            if ret != 0 || addr.sc_family != afSystem {
                continue
            }
            if ctlInfo.ctl_id == 0 {
                ret = withUnsafeMutablePointer(to: &ctlInfo) { infoPtr in
                    ioctl(fd, ctliocginfo, infoPtr)
                }
                if ret != 0 {
                    continue
                }
            }
            if addr.sc_id == ctlInfo.ctl_id {
                return fd
            }
        }
        return nil
    }

    override func startTunnel(
        options: [String: NSObject]? = nil,
        completionHandler: @escaping @Sendable (Error?) -> Void
    ) {
        SuperRaySecuritySeal.armAntiDebuggerIfDistribution()
        if SuperRaySecuritySeal.detectRuntimeTampering(expectedBundleID: SuperRayConstants.tunnelBundleID) != nil
            || !SuperRaySecuritySeal.verifyActiveAuthorizationLease() {
            SuperRayWidgetBridge.updateStatusOnly(.failed)
            completionHandler(SuperRayTunnelError.unauthorizedLicenseLease)
            return
        }

        let snapshot: StartTunnelSnapshot
        if let providerConfig = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration,
           let inlineData = providerConfig["snapshot"] as? Data,
           let decoded = try? JSONDecoder().decode(StartTunnelSnapshot.self, from: inlineData) {
            snapshot = decoded
        } else if let saved = StartTunnelSnapshot.loadFromSharedContainer() {
            snapshot = saved
        } else {
            SuperRayWidgetBridge.updateStatusOnly(.failed)
            completionHandler(SuperRayTunnelError.missingStartSnapshot)
            return
        }

        let generation = Self.stateQueue.sync { () -> UInt64 in
            pathMonitor?.monitor.cancel()
            pathMonitor = nil
            sceneNetworkObserver?.cancel()
            sceneNetworkObserver = nil
            return lifecycle.beginStart()
        }

        Task {
            do {
                try lifecycle.check(generation)

                // Resolve initial snapshot against Smart Network Scene Automation catalog if enabled
                var bootSnapshot = snapshot
                var bootRuntimeKey = "default-node"
                var bootDirectStandby = false
                var bootRuleLabel = ""

                if let catalog = PrecompiledSceneRuntimeCatalog.loadFromSharedContainer(),
                   catalog.automation.isEnabled {
                    let obs = await PhysicalNetworkObserver.inspectCurrentNow()
                    let decision = SmartNetworkSceneEvaluator.evaluate(
                        observation: obs,
                        config: catalog.automation
                    )
                    bootRuleLabel = decision.matchedRuleLabel
                    if let resolved = catalog.resolveSnapshot(for: decision) {
                        if catalog.automation.strategy == .alwaysOnSmartKeeper || !resolved.isDirectStandby {
                            bootSnapshot = resolved.snapshot
                            bootRuntimeKey = resolved.runtimeKey
                            bootDirectStandby = resolved.isDirectStandby
                        }
                    }
                }

                publishTunnelWidgetStatus(
                    status: .connecting,
                    snapshot: bootSnapshot,
                    isDirectStandby: bootDirectStandby,
                    sceneLabel: bootRuleLabel,
                    connectedAt: nil
                )

                let networkSettings = try buildNetworkSettings(from: bootSnapshot)
                try await setTunnelNetworkSettings(networkSettings)
                try lifecycle.check(generation)
                try await startXrayCore(snapshot: bootSnapshot, generation: generation)
                try lifecycle.check(generation)

                let connectedDate = Date()
                Self.stateQueue.sync {
                    self.activeSceneRuntimeKey = bootRuntimeKey
                    self.activeSceneIsDirectStandby = bootDirectStandby
                    self.activeSceneServerName = bootSnapshot.serverName
                    self.activeSceneProtocol = bootSnapshot.serverProtocol
                    self.activeSceneRoutingTitle = bootSnapshot.routingModeTitle
                    self.activeSceneRuleLabel = bootRuleLabel
                    self.tunnelConnectedAt = connectedDate
                }

                publishTunnelWidgetStatus(
                    status: .connected,
                    snapshot: bootSnapshot,
                    isDirectStandby: bootDirectStandby,
                    sceneLabel: bootRuleLabel,
                    connectedAt: connectedDate
                )

                armBackgroundSceneAutomationObserver()
                completionHandler(nil)
            } catch {
                SuperRayWidgetBridge.updateStatusOnly(.failed)
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason) async {
        Self.stateQueue.sync {
            sceneNetworkObserver?.cancel()
            sceneNetworkObserver = nil
            tunnelConnectedAt = nil
        }
        SuperRayWidgetBridge.updateStatusOnly(.disconnecting)
        await TorOnionRuntimeController.shared.stop()
        let generation = await withCheckedContinuation { continuation in
            let token = lifecycle.stop(operation: {
                self.stopXrayCore()
            }) { token in
                continuation.resume(returning: token)
            }
            Self.stateQueue.async {
                if let current = self.pathMonitor, !self.lifecycle.isCurrent(current.generation) {
                    current.monitor.cancel()
                    self.pathMonitor = nil
                }
                _ = token
            }
        }
        if lifecycle.isCurrent(generation) {
            SuperRayWidgetBridge.updateStatusOnly(.disconnected)
        }
    }

    override func handleAppMessage(_ messageData: Data) async -> Data? {
        guard let obj = (try? JSONSerialization.jsonObject(with: messageData)) as? [String: Any],
              let command = obj["command"] as? String else {
            return messageData
        }

        if command == "reloadSceneAutomation" {
            let obs = await PhysicalNetworkObserver.inspectCurrentNow()
            await evaluateAndApplySceneAutomation(for: obs, forceReapply: true)
        } else if command == "rotateTorCircuit" {
            let ok = TorOnionRuntimeController.shared.rotateNewOnionCircuit()
            let prog = TorOnionRuntimeController.shared.queryBootstrapProgress()
            return try? JSONSerialization.data(withJSONObject: [
                "ok": ok,
                "rotated": ok,
                "bootstrapPercent": prog?.percent ?? 100,
                "bootstrapSummary": prog?.summary ?? "Done",
            ])
        } else if command == "queryOpenVPNStats" {
            let counters = SuperOpenVPNRuntimeController.shared.currentTrafficCounters()
            return try? JSONSerialization.data(withJSONObject: [
                "uplinkBytes": counters.sent,
                "downlinkBytes": counters.received,
                "received": counters.received,
                "sent": counters.sent,
            ])
        }

        let reply: [String: Any] = Self.stateQueue.sync {
            [
                "activeRuntimeKey": activeSceneRuntimeKey,
                "isDirectStandby": activeSceneIsDirectStandby,
                "serverName": activeSceneServerName,
                "serverProtocol": activeSceneProtocol,
                "routingModeTitle": activeSceneRoutingTitle,
                "matchedRuleLabel": activeSceneRuleLabel,
            ]
        }
        return try? JSONSerialization.data(withJSONObject: reply)
    }

    private func armBackgroundSceneAutomationObserver() {
        let observer = PhysicalNetworkObserver()
        Self.stateQueue.sync {
            sceneNetworkObserver?.cancel()
            sceneNetworkObserver = observer
        }
        observer.start { [weak self] observation in
            guard let self else { return }
            Task {
                await self.evaluateAndApplySceneAutomation(for: observation, forceReapply: false)
            }
        }
    }

    private func evaluateAndApplySceneAutomation(
        for observation: PhysicalNetworkObservation,
        forceReapply: Bool
    ) async {
        guard let catalog = PrecompiledSceneRuntimeCatalog.loadFromSharedContainer(),
              catalog.automation.isEnabled else {
            return
        }

        let decision = SmartNetworkSceneEvaluator.evaluate(
            observation: observation,
            config: catalog.automation
        )

        Self.stateQueue.sync {
            self.activeSceneRuleLabel = decision.matchedRuleLabel
        }

        // In System On-Demand mode, entering a Direct Bypass network tears down the VPN session cleanly
        if catalog.automation.strategy == .systemOnDemand,
           decision.target == .directBypass {
            cancelTunnelWithError(nil)
            return
        }

        guard let resolved = catalog.resolveSnapshot(for: decision) else {
            return
        }

        let shouldSwap: Bool = Self.stateQueue.sync {
            if forceReapply { return true }
            return self.activeSceneRuntimeKey != resolved.runtimeKey
        }
        guard shouldSwap else { return }

        let nextGeneration = Self.stateQueue.sync { () -> UInt64 in
            pathMonitor?.monitor.cancel()
            pathMonitor = nil
            return lifecycle.beginStart()
        }

        do {
            let nextSettings = try buildNetworkSettings(from: resolved.snapshot)
            try await setTunnelNetworkSettings(nextSettings)
            try lifecycle.check(nextGeneration)
            try await startXrayCore(snapshot: resolved.snapshot, generation: nextGeneration)
            try lifecycle.check(nextGeneration)
            try? resolved.snapshot.saveToSharedContainer()

            let preservedConnectedAt: Date = Self.stateQueue.sync {
                self.activeSceneRuntimeKey = resolved.runtimeKey
                self.activeSceneIsDirectStandby = resolved.isDirectStandby
                self.activeSceneServerName = resolved.snapshot.serverName
                self.activeSceneProtocol = resolved.snapshot.serverProtocol
                self.activeSceneRoutingTitle = resolved.snapshot.routingModeTitle
                return self.tunnelConnectedAt ?? Date()
            }

            publishTunnelWidgetStatus(
                status: .connected,
                snapshot: resolved.snapshot,
                isDirectStandby: resolved.isDirectStandby,
                sceneLabel: decision.matchedRuleLabel,
                connectedAt: preservedConnectedAt
            )
        } catch {
            // Keep existing session alive if transient path swap raced
        }
    }

    private func publishTunnelWidgetStatus(
        status: SuperRayConnectionStatus,
        snapshot: StartTunnelSnapshot,
        isDirectStandby: Bool,
        sceneLabel: String,
        connectedAt: Date?
    ) {
        var current = SuperRayWidgetBridge.loadSnapshot()
        current.status = status
        current.statusTitle = isDirectStandby && status == .connected ? "常驻直连待命" : nil
        current.isPaused = false
        current.isDirectStandby = isDirectStandby
        current.activeSceneLabel = sceneLabel.isEmpty ? nil : sceneLabel
        current.serverName = snapshot.serverName
        current.serverProtocol = snapshot.serverProtocol
        current.routingModeTitle = snapshot.routingModeTitle
        current.connectedAt = connectedAt
        if status == .connecting {
            current.uplinkBytes = 0
            current.downlinkBytes = 0
        }
        current.updatedAt = Date()
        SuperRayWidgetBridge.publish(current)
    }

    private func buildNetworkSettings(from snapshot: StartTunnelSnapshot) throws -> NEPacketTunnelNetworkSettings {
        let tun = snapshot.tunnel
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: SuperRayConstants.proxyHost)

        if tun.workMode == .systemProxy {
            let ipv4 = NEIPv4Settings(
                addresses: [tun.tunIPv4.isEmpty ? "198.18.0.1" : tun.tunIPv4],
                subnetMasks: ["255.255.255.0"]
            )
            ipv4.includedRoutes = []
            settings.ipv4Settings = ipv4

            let proxySettings = NEProxySettings()
            let httpServer = NEProxyServer(address: SuperRayConstants.proxyHost, port: snapshot.httpProxyPort)
            proxySettings.httpEnabled = true
            proxySettings.httpServer = httpServer
            proxySettings.httpsEnabled = true
            proxySettings.httpsServer = httpServer
            proxySettings.excludeSimpleHostnames = true
            proxySettings.matchDomains = [""]
            proxySettings.exceptionList = ["127.0.0.1", "localhost", "*.local", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
            settings.proxySettings = proxySettings
            return settings
        }

        let isOpenVPNBootstrap = !(snapshot.openVPNProfileJSON ?? "").isEmpty
        let ipv4 = NEIPv4Settings(
            addresses: [tun.tunIPv4.isEmpty ? "198.18.0.1" : tun.tunIPv4],
            subnetMasks: ["255.254.0.0"]
        )
        // For OpenVPN, allocate the utun FD first WITHOUT hijacking default route 0.0.0.0/0 so outer DNS + TLS handshake
        // routes directly over the physical uplink; `OnNetworkSettings` installs pushed routes + server IP exclusion once ready.
        ipv4.includedRoutes = isOpenVPNBootstrap ? [] : [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4
        settings.mtu = SuperRayConstants.tunMTU

        var dnsServers: [String] = []
        if !tun.tunDnsIPv4.trimmingCharacters(in: .whitespaces).isEmpty {
            dnsServers.append(tun.tunDnsIPv4.trimmingCharacters(in: .whitespaces))
        }

        if tun.enableIPv6 && !isOpenVPNBootstrap {
            let ipv6 = NEIPv6Settings(addresses: ["fc00::1"], networkPrefixLengths: [64])
            ipv6.includedRoutes = [NEIPv6Route.default()]
            settings.ipv6Settings = ipv6
            if !tun.tunDnsIPv6.trimmingCharacters(in: .whitespaces).isEmpty {
                dnsServers.append(tun.tunDnsIPv6.trimmingCharacters(in: .whitespaces))
            }
        }

        if dnsServers.isEmpty {
            dnsServers = ["1.1.1.1"]
        }

        if !isOpenVPNBootstrap {
            if tun.enableDoT {
                let dot = NEDNSOverTLSSettings(servers: dnsServers)
                if !tun.dotServerName.trimmingCharacters(in: .whitespaces).isEmpty {
                    dot.serverName = tun.dotServerName.trimmingCharacters(in: .whitespaces)
                }
                dot.matchDomains = [""]
                settings.dnsSettings = dot
            } else {
                let dns = NEDNSSettings(servers: dnsServers)
                dns.matchDomains = [""]
                settings.dnsSettings = dns
            }
        }

        if !tun.includeAllNetworks && !isOpenVPNBootstrap {
            var excluded = tun.excludedRoutes
            if tun.enableIPv6 {
                // Exclude IPv6 link-local and Apple Continuity/HomeKit/Matter ULA (`fd00::/8`), while keeping FakeDNS (`2001:2::/48`) inside utun
                for localV6 in ["fe80::/10", "fd00::/8"] where !excluded.contains(localV6) {
                    excluded.append(localV6)
                }
            }
            if tun.hideVpnIcon {
                if !excluded.contains("0.0.0.0/31") {
                    excluded.append("0.0.0.0/31")
                }
                if tun.enableIPv6 && !excluded.contains("::/127") {
                    excluded.append("::/127")
                }
            }
            try applyExcludedRoutes(excluded, to: settings)
        }

        return settings
    }

    private func applyExcludedRoutes(_ cidrs: [String], to settings: NEPacketTunnelNetworkSettings) throws {
        var ipv4Routes: [NEIPv4Route] = []
        var ipv6Routes: [NEIPv6Route] = []
        for raw in cidrs {
            let cidr = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if cidr.isEmpty { continue }
            let parts = cidr.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, let prefix = Int(parts[1]), prefix >= 0 else {
                throw SuperRayTunnelError.invalidExcludedRoute(cidr)
            }
            let address = String(parts[0])
            var v4 = in_addr()
            var v6 = in6_addr()
            if inet_pton(AF_INET, address, &v4) == 1 {
                guard prefix <= 32 else { throw SuperRayTunnelError.invalidExcludedRoute(cidr) }
                let mask = (0..<4).map { idx in
                    let bits = min(8, max(0, prefix - idx * 8))
                    return String((0xff << (8 - bits)) & 0xff)
                }.joined(separator: ".")
                ipv4Routes.append(NEIPv4Route(destinationAddress: address, subnetMask: mask))
            } else if inet_pton(AF_INET6, address, &v6) == 1 {
                guard prefix <= 128 else { throw SuperRayTunnelError.invalidExcludedRoute(cidr) }
                if settings.ipv6Settings != nil {
                    ipv6Routes.append(
                        NEIPv6Route(
                            destinationAddress: address,
                            networkPrefixLength: NSNumber(value: prefix)
                        )
                    )
                }
            } else {
                throw SuperRayTunnelError.invalidExcludedRoute(cidr)
            }
        }
        settings.ipv4Settings?.excludedRoutes = ipv4Routes
        settings.ipv6Settings?.excludedRoutes = ipv6Routes
    }

    private func startXrayCore(snapshot: StartTunnelSnapshot, generation: UInt64) async throws {
        let monitor = PathChangeMonitor()
        Self.stateQueue.sync {
            guard lifecycle.isCurrent(generation) else { return }
            pathMonitor?.monitor.cancel()
            pathMonitor = (generation, monitor)
            monitor.start()
        }

        do {
            try lifecycle.check(generation)
            await TorOnionRuntimeController.shared.stop()
            SuperOpenVPNRuntimeController.shared.stop()
            SuperExtraCoreBridge.stopAll()

            // Dedicated L3 OpenVPN Daemon Path (`SuperExtraCore.xcframework`)
            if let ovpnProfileJSON = snapshot.openVPNProfileJSON, !ovpnProfileJSON.isEmpty {
                guard let fd = tunnelFileDescriptor else {
                    throw SuperRayTunnelError.missingTunFileDescriptor
                }
                let stateData = try? LibXrayBridge.invokeSync([
                    "apiVersion": 3,
                    "method": "getXrayState",
                ])
                if (stateData?["running"] as? Bool) == true {
                    _ = try? LibXrayBridge.invokeSync([
                        "apiVersion": 3,
                        "method": "stopXray",
                    ])
                }
                try SuperOpenVPNRuntimeController.shared.startOnPacketTunnel(
                    profileJSON: ovpnProfileJSON,
                    tunFD: fd,
                    applySettings: { [weak self] dynamicSettings in
                        self?.setTunnelNetworkSettings(dynamicSettings) { _ in }
                        return true
                    },
                    onFatalDisconnect: { [weak self] reason in
                        let err = NSError(
                            domain: "SuperOpenVPN",
                            code: -99,
                            userInfo: [NSLocalizedDescriptionKey: reason]
                        )
                        self?.cancelTunnelWithError(err)
                    }
                )
                return
            }

            let tunFD: Int32?
            if snapshot.tunnel.workMode == .vpnTUN {
                guard let fd = tunnelFileDescriptor else {
                    throw SuperRayTunnelError.missingTunFileDescriptor
                }
                tunFD = fd
            } else {
                tunFD = nil
            }
            let patchedInvokeText = try patchXrayInvokeTextForRuntime(snapshot.coreInvokeText, tunFD: tunFD)

            Self.stateQueue.sync {
                balancerDispatcher?.stop()
                balancerDispatcher = nil
                activeExtraSidecarPlans = snapshot.extraCoreSidecars
            }
            if !snapshot.extraCoreSidecars.isEmpty {
                _ = try SuperExtraCoreBridge.startSidecars(snapshot.extraCoreSidecars)
            }
            if let dispPort = snapshot.concurrentDispatcherPort, !snapshot.concurrentMemberPorts.isEmpty {
                let disp = ConcurrentBalancerDispatcher(
                    listenPort: dispPort,
                    memberPorts: snapshot.concurrentMemberPorts,
                    fanout: snapshot.concurrentFanout
                )
                try disp.start()
                Self.stateQueue.sync {
                    balancerDispatcher = disp
                }
            }

            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lifecycle.start(generation: generation, operation: {
                    let stateData = try LibXrayBridge.invokeSync([
                        "apiVersion": 3,
                        "method": "getXrayState",
                    ])
                    if (stateData["running"] as? Bool) == true {
                        _ = try? LibXrayBridge.invokeSync([
                            "apiVersion": 3,
                            "method": "stopXray",
                        ])
                    }
                    try self.lifecycle.check(generation)
                    clearSuperRayRuntimeLogs()
                    _ = try LibXrayBridge.invokeRawTextSync(patchedInvokeText)
                }) { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            }

            if let torPlan = snapshot.torSidecar {
                try lifecycle.check(generation)
                try await TorOnionRuntimeController.shared.start(plan: torPlan)
            }

            try lifecycle.check(generation)
            monitor.arm { [weak self] keepLocalAddrs in
                self?.resetConnectionsAfterPathChange(keepLocalAddrs, generation: generation)
            }
        } catch {
            SuperOpenVPNRuntimeController.shared.stop()
            SuperExtraCoreBridge.stopAll()
            await TorOnionRuntimeController.shared.stop()
            Self.stateQueue.sync {
                if pathMonitor?.monitor === monitor { pathMonitor = nil }
            }
            monitor.cancel()
            throw error
        }
    }

    private func resetConnectionsAfterPathChange(_ keepLocalAddrs: [String]?, generation: UInt64) {
        let sidecarsToRefresh = Self.stateQueue.sync { activeExtraSidecarPlans }
        lifecycle.start(generation: generation, operation: {
            if !sidecarsToRefresh.isEmpty {
                _ = try? SuperExtraCoreBridge.startSidecars(sidecarsToRefresh)
            }
            var payload: [String: Any] = [:]
            if let keepLocalAddrs {
                payload["keepLocalAddrs"] = keepLocalAddrs
            }
            _ = try? LibXrayBridge.invokeSync([
                "apiVersion": 3,
                "method": "resetConnections",
                "payload": payload,
            ])
        }) { _ in }
    }

    private func stopXrayCore() {
        SuperOpenVPNRuntimeController.shared.stop()
        SuperExtraCoreBridge.stopAll()
        Self.stateQueue.sync {
            activeExtraSidecarPlans = []
            balancerDispatcher?.stop()
            balancerDispatcher = nil
        }
        do {
            _ = try LibXrayBridge.invokeSync([
                "apiVersion": 3,
                "method": "stopXray",
            ])
        } catch {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) {
                exit(0)
            }
        }
    }
}
