import Combine
import Darwin
import Foundation
import NetworkExtension

@MainActor
public final class VPNController {
    public var onStatusChange: ((SuperRayConnectionStatus, Date?, String?) -> Void)?
    public var onTelemetryUpdate: ((TrafficTelemetry) -> Void)?

    private var manager: NETunnelProviderManager?
    private var statusCancellable: AnyCancellable?
    private var telemetryTask: Task<Void, Never>?
    private var activeMetricsPort: Int?
    private var inProcessConnectedAt: Date?
    private var activeSessionUsesSystemNE: Bool = false
    private var activeSessionIsOpenVPN: Bool = false
    private var inProcessBalancerDispatcher: ConcurrentBalancerDispatcher?
    #if os(macOS)
    private var inProcessPerAppRouter: MacPerAppSocketRouter?
    #endif

    public var isSystemNetworkExtensionEntitled: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return MacUtunExtensionManager.hasNetworkExtensionEntitlement()
        #endif
    }

    public init() {
        SystemIPSecVPNService.shared.onStatusChange = { [weak self] status, connectedAt, errMsg in
            self?.onStatusChange?(status, connectedAt, errMsg)
        }
        #if !targetEnvironment(simulator)
        if MacUtunExtensionManager.hasNetworkExtensionEntitlement() {
            statusCancellable = NotificationCenter.default
                .publisher(for: .NEVPNStatusDidChange)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] notification in
                    guard let self else { return }
                    if let session = notification.object as? NETunnelProviderSession,
                       let current = self.manager?.connection,
                       session != current {
                        return
                    }
                    #if os(macOS)
                    guard self.activeSessionUsesSystemNE || self.manager?.connection.status == .connected else {
                        return
                    }
                    #endif
                    self.broadcastObservedSystemStatus()
                }
        }
        #endif
    }

    public func refreshExistingProfile() async {
        if SystemIPSecVPNService.shared.isCurrentlyActive {
            activeSessionUsesSystemNE = false
            onStatusChange?(.connected, Date(), nil)
            return
        }
        #if targetEnvironment(simulator)
        let running = await LibXrayBridge.isXrayRunning()
        onStatusChange?(running ? .connected : .disconnected, running ? (inProcessConnectedAt ?? Date()) : nil, nil)
        #elseif os(macOS)
        let libRunning = await LibXrayBridge.isXrayRunning()
        if libRunning {
            activeSessionUsesSystemNE = false
            onStatusChange?(.connected, inProcessConnectedAt ?? Date(), nil)
            return
        }
        if isSystemNetworkExtensionEntitled {
            do {
                let managers = try await NETunnelProviderManager.loadAllFromPreferences()
                self.manager = managers.first { item in
                    (item.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                        == SuperRayConstants.tunnelBundleID
                }
                if let conn = self.manager?.connection,
                   conn.status == .connected || conn.status == .connecting || conn.status == .reasserting {
                    activeSessionUsesSystemNE = true
                    broadcastObservedSystemStatus()
                    return
                }
            } catch {
                // Fall through cleanly to disconnected
            }
        }
        onStatusChange?(.disconnected, nil, nil)
        #else
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            self.manager = managers.first { item in
                (item.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                    == SuperRayConstants.tunnelBundleID
            }
            activeSessionUsesSystemNE = true
            broadcastObservedSystemStatus()
        } catch {
            onStatusChange?(.disconnected, nil, nil)
        }
        #endif
    }

    public static func makeSyntheticDirectStandbyNode() -> ServerNode {
        ServerNode(
            name: "常驻直连待命",
            kind: .outbound,
            protocolName: "DIRECT",
            address: "127.0.0.1",
            port: 0,
            transport: "DIRECT",
            security: "NONE",
            jsonText: #"{"protocol":"freedom","tag":"proxy","settings":{"firewall":[{"action":"allow"}]}}"#,
            groupName: "系统守护"
        )
    }

    public func buildAndSaveSceneAutomationCatalog(
        defaultNode: ServerNode,
        allNodes: [ServerNode],
        routing: RoutingSettings,
        tunnel: SuperRayTunnelOptions,
        preferences: AppPreferences,
        useProxyInboundsOnly: Bool,
        socksPort: Int,
        httpProxyPort: Int,
        metricsPort: Int,
        concurrentPortsPool: [Int] = []
    ) {
        guard let defaultSnap = try? compileSingleSnapshot(
            node: defaultNode,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            useSimulatorSocksInbound: useProxyInboundsOnly,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentPool: concurrentPortsPool
        ) else {
            return
        }

        var directRouting = routing
        directRouting.mode = .directAll
        let directNode = Self.makeSyntheticDirectStandbyNode()
        guard let directSnap = try? compileSingleSnapshot(
            node: directNode,
            allNodes: allNodes,
            routing: directRouting,
            tunnel: tunnel,
            preferences: preferences,
            useSimulatorSocksInbound: useProxyInboundsOnly,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentPool: [],
            overrideRoutingTitle: "纯直连待命"
        ) else {
            return
        }

        var specificMap: [String: StartTunnelSnapshot] = [:]
        for specificID in tunnel.automation.referencedSpecificNodeIDs {
            guard let targetNode = allNodes.first(where: { $0.id == specificID }) else { continue }
            if let compiled = try? compileSingleSnapshot(
                node: targetNode,
                allNodes: allNodes,
                routing: routing,
                tunnel: tunnel,
                preferences: preferences,
                useSimulatorSocksInbound: useProxyInboundsOnly,
                socksPort: socksPort,
                httpProxyPort: httpProxyPort,
                metricsPort: metricsPort,
                concurrentPool: concurrentPortsPool
            ) {
                specificMap[specificID.uuidString] = compiled
            }
        }

        let catalog = PrecompiledSceneRuntimeCatalog(
            automation: tunnel.automation,
            defaultNodeID: defaultNode.id.uuidString,
            defaultNodeSnapshot: defaultSnap,
            directStandbySnapshot: directSnap,
            specificNodeSnapshots: specificMap
        )
        try? catalog.saveToSharedContainer()
    }

    private func compileSingleSnapshot(
        node: ServerNode,
        allNodes: [ServerNode],
        routing: RoutingSettings,
        tunnel: SuperRayTunnelOptions,
        preferences: AppPreferences,
        useSimulatorSocksInbound: Bool,
        socksPort: Int,
        httpProxyPort: Int,
        metricsPort: Int,
        concurrentPool: [Int],
        overrideRoutingTitle: String? = nil
    ) throws -> StartTunnelSnapshot {
        let plan = try XrayConfigCompiler.compileRuntimePlan(
            node: node,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            metricsPort: metricsPort,
            useSimulatorSocksInbound: useSimulatorSocksInbound,
            simulatorSocksPort: socksPort,
            httpProxyPort: httpProxyPort,
            concurrentPortsPool: concurrentPool
        )
        let invokeText = (plan.openVPNProfileJSON != nil)
            ? ""
            : (try LibXrayBridge.makeRunXrayInvokeText(xrayJson: plan.xrayJSON))
        return StartTunnelSnapshot(
            tunnel: tunnel,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentDispatcherPort: plan.concurrentDispatcherPort,
            concurrentMemberPorts: plan.concurrentMemberPorts,
            concurrentFanout: plan.concurrentFanout,
            extraCoreSidecars: plan.extraCoreSidecars,
            torSidecar: plan.torSidecar,
            openVPNProfileJSON: plan.openVPNProfileJSON,
            coreInvokeText: invokeText,
            xrayConfigJson: plan.xrayJSON,
            serverName: node.name,
            serverProtocol: node.protocolName,
            routingModeTitle: overrideRoutingTitle ?? routing.mode.title
        )
    }

    public func rotateActiveTorCircuit() async -> Bool {
        if activeSessionUsesSystemNE {
            let reply = await sendSceneAutomationCommandToTunnel("rotateTorCircuit")
            return (reply?["ok"] as? Bool) == true
        }
        return TorOnionRuntimeController.shared.rotateNewOnionCircuit()
    }

    public func sendSceneAutomationCommandToTunnel(_ command: String = "reloadSceneAutomation") async -> [String: Any]? {
        #if targetEnvironment(simulator)
        return nil
        #else
        guard activeSessionUsesSystemNE,
              let session = manager?.connection as? NETunnelProviderSession,
              session.status == .connected,
              let payload = try? JSONSerialization.data(withJSONObject: ["command": command]) else {
            return nil
        }
        return await withCheckedContinuation { continuation in
            do {
                try session.sendProviderMessage(payload) { replyData in
                    guard let replyData,
                          let dict = (try? JSONSerialization.jsonObject(with: replyData)) as? [String: Any] else {
                        continuation.resume(returning: nil)
                        return
                    }
                    continuation.resume(returning: dict)
                }
            } catch {
                continuation.resume(returning: nil)
            }
        }
        #endif
    }

    public func startTunnel(
        node: ServerNode,
        defaultCatalogNode: ServerNode? = nil,
        allNodes: [ServerNode],
        routing: RoutingSettings,
        tunnel: SuperRayTunnelOptions,
        preferences: AppPreferences,
        overrideRoutingTitle: String? = nil
    ) async throws -> (xrayJSON: String, socksPort: Int, httpProxyPort: Int, metricsPort: Int, usedKernelUtun: Bool) {
        onStatusChange?(.connecting, nil, nil)
        if SuperRaySecuritySeal.detectRuntimeTampering(expectedBundleID: SuperRayConstants.appBundleID) != nil
            || !SuperRaySecuritySeal.verifyActiveAuthorizationLease() {
            onStatusChange?(.disconnected, nil, nil)
            throw SuperRayVPNClientError.unauthorizedRuntimeLease
        }
        GeodataSyncService.ensureBundledGeodataSynced()

        // 1. Apple XNU Kernel Native IKEv2 / Cisco IPsec Path (`NEVPNManager`)
        if node.kind == .outbound,
           node.engineKind == .appleIKEv2 || node.engineKind == .appleCiscoIPSec {
            guard let ipsecSpec = MultiEngineEnvelopeParser.decodeNativeSystemVPN(from: node.jsonText) else {
                onStatusChange?(.disconnected, nil, nil)
                throw XrayCompilerError.invalidNodeJSON("IKEv2 / IPsec 节点配置解析失败")
            }
            stopTelemetryPolling()
            #if os(macOS) || targetEnvironment(simulator)
            await stopInProcessRuntime()
            #endif
            if activeSessionUsesSystemNE {
                manager?.connection.stopVPNTunnel()
                activeSessionUsesSystemNE = false
            }
            activeSessionIsOpenVPN = false
            try await SystemIPSecVPNService.shared.startNativeIPSec(
                nodeName: node.name,
                nodeID: node.id,
                spec: ipsecSpec
            )
            // Keep periodic 60s runtime integrity & license lease watchdog active during native IPsec sessions too
            startTelemetryPolling(metricsPort: 0)
            return (node.jsonText, 0, 0, 0, true)
        }

        // 2. System L2TP over IPsec One-Click `.mobileconfig` Provisioning Path
        if node.kind == .outbound, node.engineKind == .systemL2TP {
            guard let l2tpSpec = MultiEngineEnvelopeParser.decodeNativeSystemVPN(from: node.jsonText) else {
                onStatusChange?(.disconnected, nil, nil)
                throw XrayCompilerError.invalidNodeJSON("L2TP over IPsec 节点配置解析失败")
            }
            let profileURL = try SystemIPSecVPNService.shared.installOrLaunchL2TPProfile(
                nodeName: node.name,
                nodeID: node.id,
                spec: l2tpSpec
            )
            onStatusChange?(.disconnected, nil, nil)
            throw SuperRayVPNClientError.l2tpProfileDispatchedToSystem(profileURL.lastPathComponent)
        }

        if SystemIPSecVPNService.shared.isCurrentlyActive {
            SystemIPSecVPNService.shared.stopNativeIPSec()
        }

        let maxReferencedBalancerMembers = allNodes
            .filter { tunnel.automation.referencedSpecificNodeIDs.contains($0.id) && $0.kind == .loadBalancer }
            .compactMap { $0.balancerConfig?.memberNodeIDs.count }
            .max() ?? 0
        let primaryBalancerPorts: Int
        if node.kind == .loadBalancer,
           let lb = node.balancerConfig,
           lb.strategy == .concurrentRace {
            primaryBalancerPorts = lb.memberNodeIDs.count + 1
        } else {
            primaryBalancerPorts = 0
        }
        let extraBalancerPortCount = max(
            primaryBalancerPorts,
            maxReferencedBalancerMembers > 0 ? (maxReferencedBalancerMembers + 1) : 0
        )

        var excludedPorts = [routing.lanSharePort]

        #if os(macOS)
        let desiredSocks = max(1025, min(65535, preferences.macPro.preferredSocksPort))
        let desiredHttp = max(1025, min(65535, preferences.macPro.preferredHttpPort))
        let socksFree = routing.lanSharePort != desiredSocks && Self.isLoopbackPortAvailable(desiredSocks)
        if !socksFree && !preferences.macPro.autoFallbackOnPortConflict {
            throw SuperRayVPNClientError.portAlreadyInUse(desiredSocks)
        }
        let preferredSocks: Int? = socksFree ? desiredSocks : nil
        if let preferredSocks { excludedPorts.append(preferredSocks) }

        let httpFree = routing.lanSharePort != desiredHttp
            && desiredHttp != desiredSocks
            && Self.isLoopbackPortAvailable(desiredHttp)
        if !httpFree && !preferences.macPro.autoFallbackOnPortConflict {
            throw SuperRayVPNClientError.portAlreadyInUse(desiredHttp)
        }
        let preferredHttp: Int? = httpFree ? desiredHttp : nil
        if let preferredHttp { excludedPorts.append(preferredHttp) }
        #else
        let preferredSocks: Int? = nil
        let preferredHttp: Int? = nil
        #endif

        let totalPortsNeeded = 3 + extraBalancerPortCount + 14
        let ports = (try? await LibXrayBridge.getFreePorts(
            count: totalPortsNeeded,
            excluding: excludedPorts
        )) ?? []

        var cursor = 0
        func nextAllocatedPort(fallback: Int) -> Int {
            if cursor < ports.count {
                let p = ports[cursor]
                cursor += 1
                return p
            }
            return fallback
        }

        let socksPort = preferredSocks ?? nextAllocatedPort(fallback: 10809)
        let httpProxyPort = preferredHttp ?? nextAllocatedPort(fallback: 10810)
        let metricsPort = nextAllocatedPort(fallback: 18587)
        let concurrentPool = cursor < ports.count ? Array(ports.dropFirst(cursor)) : []

        // Decide whether to boot the kernel `NEPacketTunnelProvider` (`utun`) extension or in-process proxy runtime:
        // - Real iOS / iPadOS devices: always boot `SuperRayTunnel.appex` (`NETunnelProviderManager`).
        // - macOS: boot `SuperRayTunnel.appex` (`utun`) when `tunnel.workMode == .vpnTUN` AND signed with NetworkExtension entitlement;
        //   otherwise run high-speed desktop SOCKS5/HTTP runtime (+ automatic System Proxy integration).
        #if targetEnvironment(simulator)
        if node.kind == .outbound, node.engineKind == .openVPN {
            onStatusChange?(.disconnected, nil, nil)
            throw SuperRayVPNClientError.openVPNRequiresKernelUtunSimulator
        }
        let simPlan = try XrayConfigCompiler.compileRuntimePlan(
            node: node,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            metricsPort: metricsPort,
            useSimulatorSocksInbound: true,
            simulatorSocksPort: socksPort,
            httpProxyPort: httpProxyPort,
            concurrentPortsPool: concurrentPool
        )
        let simJSON = simPlan.xrayJSON
        let simInvokeText = try LibXrayBridge.makeRunXrayInvokeText(xrayJson: simJSON)
        let simSnapshot = StartTunnelSnapshot(
            tunnel: tunnel,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentDispatcherPort: simPlan.concurrentDispatcherPort,
            concurrentMemberPorts: simPlan.concurrentMemberPorts,
            concurrentFanout: simPlan.concurrentFanout,
            extraCoreSidecars: simPlan.extraCoreSidecars,
            torSidecar: simPlan.torSidecar,
            openVPNProfileJSON: simPlan.openVPNProfileJSON,
            coreInvokeText: simInvokeText,
            xrayConfigJson: simJSON,
            serverName: node.name,
            serverProtocol: node.protocolName,
            routingModeTitle: overrideRoutingTitle ?? routing.mode.title
        )
        try simSnapshot.saveToSharedContainer()
        buildAndSaveSceneAutomationCatalog(
            defaultNode: defaultCatalogNode ?? node,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            useProxyInboundsOnly: true,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentPortsPool: concurrentPool
        )
        await stopInProcessRuntime()
        do {
            if !simPlan.extraCoreSidecars.isEmpty {
                _ = try SuperExtraCoreBridge.startSidecars(simPlan.extraCoreSidecars)
            }
            if let dispPort = simPlan.concurrentDispatcherPort, !simPlan.concurrentMemberPorts.isEmpty {
                let disp = ConcurrentBalancerDispatcher(
                    listenPort: dispPort,
                    memberPorts: simPlan.concurrentMemberPorts,
                    fanout: simPlan.concurrentFanout
                )
                try disp.start()
                inProcessBalancerDispatcher = disp
            }
            clearSuperRayRuntimeLogs()
            _ = try await LibXrayBridge.invokeAsync(
                method: "runXray",
                payload: ["xrayJson": simJSON]
            )
            if let torPlan = simPlan.torSidecar {
                try await TorOnionRuntimeController.shared.start(plan: torPlan)
            }
        } catch {
            await stopInProcessRuntime()
            throw error
        }
        activeSessionUsesSystemNE = false
        activeSessionIsOpenVPN = false
        let simNow = Date()
        inProcessConnectedAt = simNow
        activeMetricsPort = metricsPort
        onStatusChange?(.connected, simNow, nil)
        startTelemetryPolling(metricsPort: metricsPort)
        return (simJSON, socksPort, httpProxyPort, metricsPort, false)
        #else
        let shouldBootSystemExtensionTunnel: Bool
        #if os(macOS)
        shouldBootSystemExtensionTunnel = (tunnel.workMode == .vpnTUN)
            && !routing.macPerAppVPN.isEffectivelyActive
            && isSystemNetworkExtensionEntitled
            && MacUtunExtensionManager.isTunnelExtensionEmbedded()
        #else
        shouldBootSystemExtensionTunnel = true
        #endif

        if !shouldBootSystemExtensionTunnel {
            #if os(macOS)
            if node.kind == .outbound, node.engineKind == .openVPN {
                onStatusChange?(.disconnected, nil, nil)
                throw SuperRayVPNClientError.openVPNRequiresMacUtun
            }
            let plan = try XrayConfigCompiler.compileRuntimePlan(
                node: node,
                allNodes: allNodes,
                routing: routing,
                tunnel: tunnel,
                preferences: preferences,
                metricsPort: metricsPort,
                useSimulatorSocksInbound: true,
                simulatorSocksPort: socksPort,
                httpProxyPort: httpProxyPort,
                concurrentPortsPool: concurrentPool
            )
            let compiledJSON = plan.xrayJSON
            let invokeText = try LibXrayBridge.makeRunXrayInvokeText(xrayJson: compiledJSON)
            let snapshot = StartTunnelSnapshot(
                tunnel: tunnel,
                socksPort: socksPort,
                httpProxyPort: httpProxyPort,
                metricsPort: metricsPort,
                concurrentDispatcherPort: plan.concurrentDispatcherPort,
                concurrentMemberPorts: plan.concurrentMemberPorts,
                concurrentFanout: plan.concurrentFanout,
                extraCoreSidecars: plan.extraCoreSidecars,
                torSidecar: plan.torSidecar,
                openVPNProfileJSON: plan.openVPNProfileJSON,
                coreInvokeText: invokeText,
                xrayConfigJson: compiledJSON,
                serverName: node.name,
                serverProtocol: node.protocolName,
                routingModeTitle: overrideRoutingTitle ?? routing.mode.title
            )
            try snapshot.saveToSharedContainer()
            buildAndSaveSceneAutomationCatalog(
                defaultNode: defaultCatalogNode ?? node,
                allNodes: allNodes,
                routing: routing,
                tunnel: tunnel,
                preferences: preferences,
                useProxyInboundsOnly: true,
                socksPort: socksPort,
                httpProxyPort: httpProxyPort,
                metricsPort: metricsPort,
                concurrentPortsPool: concurrentPool
            )

            await stopInProcessRuntime()

            do {
                if !plan.extraCoreSidecars.isEmpty {
                    _ = try SuperExtraCoreBridge.startSidecars(plan.extraCoreSidecars)
                }
                if let dispPort = plan.concurrentDispatcherPort, !plan.concurrentMemberPorts.isEmpty {
                    let disp = ConcurrentBalancerDispatcher(
                        listenPort: dispPort,
                        memberPorts: plan.concurrentMemberPorts,
                        fanout: plan.concurrentFanout
                    )
                    try disp.start()
                    inProcessBalancerDispatcher = disp
                }

                clearSuperRayRuntimeLogs()

                _ = try await LibXrayBridge.invokeAsync(
                    method: "runXray",
                    payload: ["xrayJson": compiledJSON]
                )

                if let perAppPlan = plan.macPerAppPlan {
                    let perAppRouter = MacPerAppSocketRouter(plan: perAppPlan)
                    try perAppRouter.start()
                    inProcessPerAppRouter = perAppRouter
                }

                if let torPlan = plan.torSidecar {
                    try await TorOnionRuntimeController.shared.start(plan: torPlan)
                }
            } catch {
                await stopInProcessRuntime()
                throw error
            }

            activeSessionUsesSystemNE = false
            activeSessionIsOpenVPN = false
            let now = Date()
            inProcessConnectedAt = now
            activeMetricsPort = metricsPort
            onStatusChange?(.connected, now, nil)
            startTelemetryPolling(metricsPort: metricsPort, sampleIntervalMs: preferences.macPro.telemetryIntervalMs)
            return (compiledJSON, socksPort, httpProxyPort, metricsPort, false)
            #endif
        }

        // Kernel `utun` / System `NETunnelProviderManager` Path (iOS, iPadOS, and Provisioned macOS!)
        #if os(macOS)
        await stopInProcessRuntime()
        #endif

        let plan = try XrayConfigCompiler.compileRuntimePlan(
            node: node,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            metricsPort: metricsPort,
            useSimulatorSocksInbound: false,
            simulatorSocksPort: socksPort,
            httpProxyPort: httpProxyPort,
            concurrentPortsPool: concurrentPool
        )
        let compiledJSON = plan.xrayJSON
        let isOpenVPNSession = (plan.openVPNProfileJSON != nil)
        let invokeText: String
        if isOpenVPNSession {
            invokeText = ""
        } else {
            try await LibXrayBridge.testXrayConfig(compiledJSON)
            invokeText = try LibXrayBridge.makeRunXrayInvokeText(xrayJson: compiledJSON)
        }

        let snapshot = StartTunnelSnapshot(
            tunnel: tunnel,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentDispatcherPort: plan.concurrentDispatcherPort,
            concurrentMemberPorts: plan.concurrentMemberPorts,
            concurrentFanout: plan.concurrentFanout,
            extraCoreSidecars: plan.extraCoreSidecars,
            torSidecar: plan.torSidecar,
            openVPNProfileJSON: plan.openVPNProfileJSON,
            coreInvokeText: invokeText,
            xrayConfigJson: compiledJSON,
            serverName: node.name,
            serverProtocol: node.protocolName,
            routingModeTitle: overrideRoutingTitle ?? routing.mode.title
        )
        try snapshot.saveToSharedContainer()
        buildAndSaveSceneAutomationCatalog(
            defaultNode: defaultCatalogNode ?? node,
            allNodes: allNodes,
            routing: routing,
            tunnel: tunnel,
            preferences: preferences,
            useProxyInboundsOnly: false,
            socksPort: socksPort,
            httpProxyPort: httpProxyPort,
            metricsPort: metricsPort,
            concurrentPortsPool: concurrentPool
        )

        let vpnManager = try await loadOrCreateTunnelManager()
        configureTunnelManager(vpnManager, tunnel: tunnel, snapshot: snapshot)
        try await vpnManager.saveToPreferences()
        try await vpnManager.loadFromPreferences()
        self.manager = vpnManager

        guard let session = vpnManager.connection as? NETunnelProviderSession else {
            throw SuperRayVPNClientError.invalidTunnelSession
        }

        activeSessionUsesSystemNE = true
        activeSessionIsOpenVPN = isOpenVPNSession
        try session.startTunnel(options: [
            "startedByApp": NSNumber(value: true),
        ])

        activeMetricsPort = isOpenVPNSession ? nil : metricsPort
        startTelemetryPolling(metricsPort: metricsPort)
        broadcastObservedSystemStatus()
        return (compiledJSON, socksPort, httpProxyPort, metricsPort, tunnel.workMode == .vpnTUN || isOpenVPNSession)
        #endif
    }

    public func stopTunnel(manualUserStop: Bool = true) async {
        stopTelemetryPolling()
        onStatusChange?(.disconnecting, nil, nil)

        if SystemIPSecVPNService.shared.isCurrentlyActive {
            SystemIPSecVPNService.shared.stopNativeIPSec()
            return
        }
        activeSessionIsOpenVPN = false

        #if targetEnvironment(simulator)
        await stopInProcessRuntime()
        onStatusChange?(.disconnected, nil, nil)
        #elseif os(macOS)
        if activeSessionUsesSystemNE, isSystemNetworkExtensionEntitled {
            if manager == nil {
                await refreshExistingProfile()
            }
            if manualUserStop, let mgr = manager, mgr.isOnDemandEnabled {
                try? await mgr.loadFromPreferences()
                mgr.isOnDemandEnabled = false
                try? await mgr.saveToPreferences()
            }
            manager?.connection.stopVPNTunnel()
            activeSessionUsesSystemNE = false
            try? await Task.sleep(nanoseconds: 250_000_000)
            broadcastObservedSystemStatus()
        } else {
            await stopInProcessRuntime()
            onStatusChange?(.disconnected, nil, nil)
        }
        #else
        if manager == nil {
            await refreshExistingProfile()
        }
        if manualUserStop, let mgr = manager, mgr.isOnDemandEnabled {
            try? await mgr.loadFromPreferences()
            mgr.isOnDemandEnabled = false
            try? await mgr.saveToPreferences()
        }
        manager?.connection.stopVPNTunnel()
        try? await Task.sleep(nanoseconds: 250_000_000)
        broadcastObservedSystemStatus()
        #endif
    }

    public func removeSystemVPNProfile() async throws {
        stopTelemetryPolling()
        if SystemIPSecVPNService.shared.isCurrentlyActive {
            SystemIPSecVPNService.shared.stopNativeIPSec()
        }
        activeSessionIsOpenVPN = false
        #if os(macOS) || targetEnvironment(simulator)
        await stopInProcessRuntime()
        #endif
        #if !targetEnvironment(simulator)
        if isSystemNetworkExtensionEntitled {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            for item in managers {
                if (item.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                    == SuperRayConstants.tunnelBundleID {
                    item.connection.stopVPNTunnel()
                    try await item.removeFromPreferences()
                }
            }
            self.manager = nil
        }
        #endif
        activeSessionUsesSystemNE = false
        onStatusChange?(.disconnected, nil, nil)
    }

    // MARK: - In-Process Desktop / Simulator Runtime Helpers

    #if os(macOS) || targetEnvironment(simulator)
    private func stopInProcessRuntime() async {
        #if os(macOS)
        inProcessPerAppRouter?.stop()
        inProcessPerAppRouter = nil
        #endif
        await TorOnionRuntimeController.shared.stop()
        SuperExtraCoreBridge.stopAll()
        inProcessBalancerDispatcher?.stop()
        inProcessBalancerDispatcher = nil
        if await LibXrayBridge.isXrayRunning() {
            _ = try? await LibXrayBridge.invokeAsync(method: "stopXray")
        }
        inProcessConnectedAt = nil
    }
    #endif

    #if os(macOS)
    private static func isLoopbackPortAvailable(_ port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return bindResult == 0
    }
    #endif

    // MARK: - Unified iOS / iPadOS / macOS System NetworkExtension (`utun`) Helpers

    private func loadOrCreateTunnelManager() async throws -> NETunnelProviderManager {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        if let existing = managers.first(where: {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                == SuperRayConstants.tunnelBundleID
        }) {
            return existing
        }
        let created = NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = SuperRayConstants.tunnelBundleID
        proto.serverAddress = SuperRayConstants.appName
        created.protocolConfiguration = proto
        created.localizedDescription = SuperRayConstants.appName
        created.isEnabled = true
        return created
    }

    private func configureTunnelManager(
        _ vpnManager: NETunnelProviderManager,
        tunnel: SuperRayTunnelOptions,
        snapshot: StartTunnelSnapshot
    ) {
        let proto = (vpnManager.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
        proto.providerBundleIdentifier = SuperRayConstants.tunnelBundleID
        proto.serverAddress = SuperRayConstants.appName
        proto.includeAllNetworks = tunnel.includeAllNetworks
        proto.excludeLocalNetworks = tunnel.excludeLocalNetworks
        proto.excludeAPNs = tunnel.excludeAPNs
        proto.excludeCellularServices = tunnel.excludeCellularServices
        if let inlineData = try? JSONEncoder().encode(snapshot) {
            proto.providerConfiguration = ["snapshot": inlineData]
        }
        vpnManager.protocolConfiguration = proto
        vpnManager.localizedDescription = SuperRayConstants.appName
        vpnManager.isEnabled = true

        applyOnDemandRules(to: vpnManager, tunnel: tunnel)
    }

    public func syncOnDemandRulesIfInstalled(
        tunnel: SuperRayTunnelOptions,
        allowEnableOnDemand: Bool = true
    ) async {
        #if targetEnvironment(simulator)
        return
        #else
        guard isSystemNetworkExtensionEntitled else { return }
        guard let managers = try? await NETunnelProviderManager.loadAllFromPreferences(),
              let existing = managers.first(where: {
                  ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                      == SuperRayConstants.tunnelBundleID
              }) else {
            return
        }
        try? await existing.loadFromPreferences()
        applyOnDemandRules(to: existing, tunnel: tunnel, allowEnableOnDemand: allowEnableOnDemand)
        try? await existing.saveToPreferences()
        #endif
    }

    private func applyOnDemandRules(
        to vpnManager: NETunnelProviderManager,
        tunnel: SuperRayTunnelOptions,
        allowEnableOnDemand: Bool = true
    ) {
        let auto = tunnel.automation
        guard auto.isEnabled else {
            vpnManager.onDemandRules = []
            vpnManager.isOnDemandEnabled = false
            return
        }

        switch auto.strategy {
        case .alwaysOnSmartKeeper:
            // Keep PacketTunnelProvider resident 24/7 across reboots & radio transitions;
            // PacketTunnelProvider internally hot-swaps Xray between DirectStandby and scene-designated nodes.
            vpnManager.onDemandRules = [NEOnDemandRuleConnect()]
            vpnManager.isOnDemandEnabled = allowEnableOnDemand

        case .systemOnDemand:
            var rules: [NEOnDemandRule] = []

            // 1. Per-SSID Wi-Fi Scene Rules in exact user priority order
            for ssidRule in auto.ssidRules where ssidRule.isEnabled {
                let literals = ssidRule.exactLiteralsForSystemOnDemand
                guard !literals.isEmpty else { continue }
                let neRule = makeSceneOnDemandRule(
                    action: ssidRule.policy.action,
                    interface: .wiFi,
                    includeIgnoreRule: true
                )
                if let neRule {
                    neRule.ssidMatch = literals
                    rules.append(neRule)
                }
            }

            // 2. General / Unmatched Wi-Fi Networks Policy
            if let wifiRule = makeSceneOnDemandRule(
                action: auto.defaultWiFiPolicy.action,
                interface: .wiFi,
                includeIgnoreRule: false
            ) {
                rules.append(wifiRule)
            }

            // 3. Cellular & Wired Ethernet Policies
            #if os(iOS)
            if let cellRule = makeSceneOnDemandRule(
                action: auto.cellularPolicy.action,
                interface: .cellular,
                includeIgnoreRule: false
            ) {
                rules.append(cellRule)
            }
            #elseif os(macOS)
            if let ethRule = makeSceneOnDemandRule(
                action: auto.ethernetPolicy.action,
                interface: .ethernet,
                includeIgnoreRule: false
            ) {
                rules.append(ethRule)
            }
            #endif

            rules.append(NEOnDemandRuleIgnore())
            vpnManager.onDemandRules = rules
            vpnManager.isOnDemandEnabled = allowEnableOnDemand
        }
    }

    private func makeSceneOnDemandRule(
        action: NetworkSceneActionKind,
        interface: NEOnDemandRuleInterfaceType,
        includeIgnoreRule: Bool
    ) -> NEOnDemandRule? {
        let rule: NEOnDemandRule
        switch action {
        case .keepCurrent:
            guard includeIgnoreRule else { return nil }
            rule = NEOnDemandRuleIgnore()
        case .connectDefaultNode, .connectSpecificNode:
            rule = NEOnDemandRuleConnect()
        case .directBypass:
            rule = NEOnDemandRuleDisconnect()
        }
        rule.interfaceTypeMatch = interface
        return rule
    }

    private func broadcastObservedSystemStatus() {
        guard let connection = manager?.connection else {
            onStatusChange?(.disconnected, nil, nil)
            return
        }
        switch connection.status {
        case .connected:
            let snap = StartTunnelSnapshot.loadFromSharedContainer()
            if snap?.openVPNProfileJSON != nil {
                activeSessionIsOpenVPN = true
            }
            if let port = activeMetricsPort ?? snap?.metricsPort {
                startTelemetryPolling(metricsPort: port)
            } else if activeSessionIsOpenVPN {
                startTelemetryPolling(metricsPort: 0)
            }
            onStatusChange?(.connected, connection.connectedDate ?? Date(), nil)
        case .connecting, .reasserting:
            onStatusChange?(.connecting, nil, nil)
        case .disconnecting:
            onStatusChange?(.disconnecting, nil, nil)
        case .disconnected, .invalid:
            stopTelemetryPolling()
            Task { @MainActor in
                let lastErr: String? = await withCheckedContinuation { continuation in
                    connection.fetchLastDisconnectError { err in
                        continuation.resume(returning: err?.localizedDescription)
                    }
                }
                self.onStatusChange?(.disconnected, nil, lastErr)
            }
        @unknown default:
            onStatusChange?(.disconnected, nil, nil)
        }
    }

    private func startTelemetryPolling(metricsPort: Int, sampleIntervalMs: Int = 1000) {
        telemetryTask?.cancel()
        let clampedMs = max(400, min(5000, sampleIntervalMs))
        let sleepNs = UInt64(clampedMs) * 1_000_000
        telemetryTask = Task { @MainActor [weak self] in
            var previousUp: Int64?
            var previousDown: Int64?
            var previousProxyUp: Int64?
            var previousProxyDown: Int64?
            var previousDirectUp: Int64?
            var previousDirectDown: Int64?
            var previousTime: Date?
            var integrityTickCounter: Int = 0

            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: sleepNs)
                guard !Task.isCancelled, let self else { break }

                integrityTickCounter &+= 1
                if integrityTickCounter >= 60 {
                    integrityTickCounter = 0
                    if SuperRaySecuritySeal.detectRuntimeTampering(expectedBundleID: SuperRayConstants.appBundleID) != nil
                        || !SuperRaySecuritySeal.verifyActiveAuthorizationLease() {
                        await self.stopTunnel(manualUserStop: false)
                        self.onStatusChange?(.disconnected, nil, tr("正版授权复核未通过"))
                        break
                    }
                }

                if self.activeSessionIsOpenVPN && self.activeSessionUsesSystemNE {
                    guard let reply = await self.sendSceneAutomationCommandToTunnel("queryOpenVPNStats") else {
                        continue
                    }
                    let up = (reply["uplinkBytes"] as? NSNumber)?.int64Value ?? 0
                    let down = (reply["downlinkBytes"] as? NSNumber)?.int64Value ?? 0
                    let now = Date()
                    var telemetry = TrafficTelemetry()
                    telemetry.uplinkBytes = up
                    telemetry.downlinkBytes = down
                    telemetry.proxyUplinkBytes = up
                    telemetry.proxyDownlinkBytes = down
                    if let prevUp = previousUp, let prevDown = previousDown, let prevTime = previousTime {
                        let dt = max(0.20, now.timeIntervalSince(prevTime))
                        let upRate = max(0, Int64(Double(up - prevUp) / dt))
                        let downRate = max(0, Int64(Double(down - prevDown) / dt))
                        telemetry.uplinkRateBytesPerSec = upRate
                        telemetry.downlinkRateBytesPerSec = downRate
                        telemetry.proxyUplinkRateBps = upRate
                        telemetry.proxyDownlinkRateBps = downRate
                    }
                    previousUp = up
                    previousDown = down
                    previousTime = now
                    self.onTelemetryUpdate?(telemetry)
                    continue
                }

                guard metricsPort > 0,
                      let url = URL(string: "http://\(SuperRayConstants.proxyHost):\(metricsPort)/debug/vars") else {
                    continue
                }
                var req = URLRequest(url: url)
                req.timeoutInterval = 0.85
                guard let (data, _) = try? await URLSession.shared.data(for: req),
                      let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    continue
                }

                let stats = (root["stats"] as? [String: Any]) ?? [:]
                let inbound = (stats["inbound"] as? [String: Any]) ?? [:]
                let outbound = (stats["outbound"] as? [String: Any]) ?? [:]

                func readBucket(_ dict: [String: Any], key: String) -> (up: Int64, down: Int64) {
                    guard let b = dict[key] as? [String: Any] else { return (0, 0) }
                    let u = (b["uplink"] as? NSNumber)?.int64Value ?? 0
                    let d = (b["downlink"] as? NSNumber)?.int64Value ?? 0
                    return (u, d)
                }

                let socksBase = readBucket(inbound, key: XrayConfigCompiler.tunnelInboundTag)
                let perAppProxySocks = readBucket(inbound, key: XrayConfigCompiler.perAppProxySocksInboundTag)
                let perAppDirectSocks = readBucket(inbound, key: XrayConfigCompiler.perAppDirectSocksInboundTag)
                let socksPair = (
                    up: socksBase.up + perAppProxySocks.up + perAppDirectSocks.up,
                    down: socksBase.down + perAppProxySocks.down + perAppDirectSocks.down
                )

                let httpBase = readBucket(inbound, key: XrayConfigCompiler.httpProxyInboundTag)
                let perAppProxyHttp = readBucket(inbound, key: XrayConfigCompiler.perAppProxyHttpInboundTag)
                let perAppDirectHttp = readBucket(inbound, key: XrayConfigCompiler.perAppDirectHttpInboundTag)
                let httpPair = (
                    up: httpBase.up + perAppProxyHttp.up + perAppDirectHttp.up,
                    down: httpBase.down + perAppProxyHttp.down + perAppDirectHttp.down
                )
                let lanPair = readBucket(inbound, key: XrayConfigCompiler.lanInboundTag)

                let up = socksPair.up + httpPair.up + lanPair.up
                let down = socksPair.down + httpPair.down + lanPair.down

                // Outbound split-routing metrics: proxy (including load-balancer member tags) vs direct vs block
                var proxyUp: Int64 = 0
                var proxyDown: Int64 = 0
                var directUp: Int64 = 0
                var directDown: Int64 = 0
                var blockedUp: Int64 = 0
                var memberMap: [String: Int64] = [:]

                for (outTag, rawVal) in outbound {
                    guard let b = rawVal as? [String: Any] else { continue }
                    let u = (b["uplink"] as? NSNumber)?.int64Value ?? 0
                    let d = (b["downlink"] as? NSNumber)?.int64Value ?? 0
                    if outTag == "direct" {
                        directUp += u
                        directDown += d
                    } else if outTag == "block" {
                        blockedUp += (u + d)
                    } else if outTag == "proxy" || outTag.hasPrefix("lb-node-") || outTag.hasPrefix("lb-member-") {
                        // In `concurrentRace`, `"proxy"` forwards into local `lb-member-*`, so avoid double-counting `"proxy"` when `lb-member-*` exists
                        if outTag.hasPrefix("lb-node-") || outTag.hasPrefix("lb-member-") {
                            memberMap[outTag] = u + d
                            proxyUp += u
                            proxyDown += d
                        } else if !outbound.keys.contains(where: { $0.hasPrefix("lb-member-") }) {
                            proxyUp += u
                            proxyDown += d
                        }
                    }
                }

                let now = Date()
                var telemetry = TrafficTelemetry()
                telemetry.uplinkBytes = up
                telemetry.downlinkBytes = down
                telemetry.socksInboundBytes = socksPair.up + socksPair.down
                telemetry.httpInboundBytes = httpPair.up + httpPair.down
                telemetry.lanInboundBytes = lanPair.up + lanPair.down
                telemetry.proxyUplinkBytes = proxyUp
                telemetry.proxyDownlinkBytes = proxyDown
                telemetry.directUplinkBytes = directUp
                telemetry.directDownlinkBytes = directDown
                telemetry.blockedUplinkBytes = blockedUp
                telemetry.balancerMemberBytes = memberMap

                if let memstats = root["memstats"] as? [String: Any] {
                    telemetry.coreHeapAllocBytes = (memstats["Alloc"] as? NSNumber)?.int64Value ?? 0
                    telemetry.coreSysMemoryBytes = (memstats["Sys"] as? NSNumber)?.int64Value ?? 0
                    telemetry.coreTotalAllocBytes = (memstats["TotalAlloc"] as? NSNumber)?.int64Value ?? 0
                    telemetry.coreGCCycles = (memstats["NumGC"] as? NSNumber)?.intValue ?? 0
                }

                if let prevUp = previousUp, let prevDown = previousDown, let prevTime = previousTime {
                    let dt = max(0.20, now.timeIntervalSince(prevTime))
                    telemetry.uplinkRateBytesPerSec = max(0, Int64(Double(up - prevUp) / dt))
                    telemetry.downlinkRateBytesPerSec = max(0, Int64(Double(down - prevDown) / dt))
                    if let pPU = previousProxyUp, let pPD = previousProxyDown {
                        telemetry.proxyUplinkRateBps = max(0, Int64(Double(proxyUp - pPU) / dt))
                        telemetry.proxyDownlinkRateBps = max(0, Int64(Double(proxyDown - pPD) / dt))
                    }
                    if let pDU = previousDirectUp, let pDD = previousDirectDown {
                        telemetry.directUplinkRateBps = max(0, Int64(Double(directUp - pDU) / dt))
                        telemetry.directDownlinkRateBps = max(0, Int64(Double(directDown - pDD) / dt))
                    }
                }

                previousUp = up
                previousDown = down
                previousProxyUp = proxyUp
                previousProxyDown = proxyDown
                previousDirectUp = directUp
                previousDirectDown = directDown
                previousTime = now
                self.onTelemetryUpdate?(telemetry)
            }
        }
    }

    private func stopTelemetryPolling() {
        telemetryTask?.cancel()
        telemetryTask = nil
        onTelemetryUpdate?(TrafficTelemetry())
    }
}

public enum SuperRayVPNClientError: LocalizedError {
    case invalidTunnelSession
    case unauthorizedRuntimeLease
    case portAlreadyInUse(Int)
    case l2tpProfileDispatchedToSystem(String)
    case openVPNRequiresKernelUtunSimulator
    case openVPNRequiresMacUtun

    public var errorDescription: String? {
        switch self {
        case .invalidTunnelSession:
            return tr("系统 VPN 会话尚未就绪，请检查 Network Extension 权限。")
        case .unauthorizedRuntimeLease:
            return tr("正版授权复核未通过")
        case let .portAlreadyInUse(port):
            return trFormat("本地端口 %d 已被其他程序占用，请更换端口或开启自动避让。", port)
        case let .l2tpProfileDispatchedToSystem(fileName):
            return trFormat("已生成并唤起系统 L2TP over IPsec 描述文件安装器（%@），请在系统设置中确认安装并启用。", fileName)
        case .openVPNRequiresKernelUtunSimulator:
            return tr("OpenVPN 协议运行在三层虚拟网卡 (utun) 上，iOS 模拟器不支持内核 utun，请在 iPhone / iPad 真机或开启虚拟网卡的 Mac 上连接。")
        case .openVPNRequiresMacUtun:
            return tr("OpenVPN 是三层虚拟网卡隧道协议，请在 Mac「设置 → 系统网络扩展」中切换为虚拟网卡 (TUN) 模式后连接。")
        }
    }
}
