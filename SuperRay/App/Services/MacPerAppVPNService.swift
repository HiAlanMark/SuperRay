import Foundation
#if os(macOS)
import AppKit
import Darwin
import Observation
import UniformTypeIdentifiers
#endif

// MARK: - Cross-Platform Plan Descriptor for macOS Per-App Global VPN Dispatcher

public struct MacPerAppDispatcherPlan: Codable, Equatable, Sendable {
    public let publicListenHost: String
    public let publicSocksPort: Int
    public let publicHttpPort: Int
    public let normalBackendSocksPort: Int
    public let normalBackendHttpPort: Int
    public let forceProxySocksPort: Int
    public let forceProxyHttpPort: Int
    public let forceDirectSocksPort: Int
    public let forceDirectHttpPort: Int
    public let policy: MacPerAppVPNPolicy
    public let activeApps: [MacTargetAppItem]

    public init(
        publicListenHost: String,
        publicSocksPort: Int,
        publicHttpPort: Int,
        normalBackendSocksPort: Int,
        normalBackendHttpPort: Int,
        forceProxySocksPort: Int,
        forceProxyHttpPort: Int,
        forceDirectSocksPort: Int,
        forceDirectHttpPort: Int,
        policy: MacPerAppVPNPolicy,
        activeApps: [MacTargetAppItem]
    ) {
        self.publicListenHost = publicListenHost
        self.publicSocksPort = publicSocksPort
        self.publicHttpPort = publicHttpPort
        self.normalBackendSocksPort = normalBackendSocksPort
        self.normalBackendHttpPort = normalBackendHttpPort
        self.forceProxySocksPort = forceProxySocksPort
        self.forceProxyHttpPort = forceProxyHttpPort
        self.forceDirectSocksPort = forceDirectSocksPort
        self.forceDirectHttpPort = forceDirectHttpPort
        self.policy = policy
        self.activeApps = activeApps
    }
}

#if os(macOS)

// MARK: - Live Per-App Connection & Traffic Telemetry

public struct MacPerAppTrafficCounter: Equatable, Sendable {
    public var activeConnections: Int = 0
    public var totalConnections: Int = 0
    public var transferredBytes: Int64 = 0
    public var lastActiveAt: Date? = nil

    public init(
        activeConnections: Int = 0,
        totalConnections: Int = 0,
        transferredBytes: Int64 = 0,
        lastActiveAt: Date? = nil
    ) {
        self.activeConnections = activeConnections
        self.totalConnections = totalConnections
        self.transferredBytes = transferredBytes
        self.lastActiveAt = lastActiveAt
    }
}

@MainActor
@Observable
public final class MacPerAppRuntimeTelemetry {
    public static let shared = MacPerAppRuntimeTelemetry()

    public var isRouterRunning: Bool = false
    public var perAppStats: [String: MacPerAppTrafficCounter] = [:]
    public var unmatchedConnectionsCount: Int = 0

    private init() {}

    public func reset() {
        isRouterRunning = false
        perAppStats = [:]
        unmatchedConnectionsCount = 0
    }
}

// MARK: - Installed & Running macOS Application Discovery Catalog

public struct MacInstalledAppDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let bundleIdentifier: String
    public let bundlePath: String
    public let isRunning: Bool

    public func toTargetItem(isEnabled: Bool = true) -> MacTargetAppItem {
        MacTargetAppItem(
            id: id,
            displayName: displayName,
            bundleIdentifier: bundleIdentifier,
            bundlePath: bundlePath,
            isEnabled: isEnabled
        )
    }
}

@MainActor
public final class MacApplicationCatalogService {
    public static let shared = MacApplicationCatalogService()

    private var iconCache: [String: NSImage] = [:]

    private init() {}

    public func appIcon(for bundlePath: String) -> NSImage {
        if let cached = iconCache[bundlePath] {
            return cached
        }
        let icon: NSImage
        if FileManager.default.fileExists(atPath: bundlePath) {
            icon = NSWorkspace.shared.icon(forFile: bundlePath)
        } else {
            icon = NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil) ?? NSImage()
        }
        icon.size = NSSize(width: 36, height: 36)
        iconCache[bundlePath] = icon
        return icon
    }

    public func isAppCurrentlyRunning(_ item: MacTargetAppItem) -> Bool {
        if !item.bundleIdentifier.isEmpty {
            let matches = NSWorkspace.shared.runningApplications.contains {
                !$0.isTerminated && $0.bundleIdentifier?.caseInsensitiveCompare(item.bundleIdentifier) == .orderedSame
            }
            if matches { return true }
        }
        let norm = Self.normalizeAppPath(item.bundlePath)
        return NSWorkspace.shared.runningApplications.contains {
            guard !$0.isTerminated, let bURL = $0.bundleURL else { return false }
            return Self.normalizeAppPath(bURL.path) == norm
        }
    }

    public func launchApp(_ item: MacTargetAppItem) {
        let url = URL(fileURLWithPath: item.bundlePath)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
    }

    public func pickAppWithOpenPanel() -> MacTargetAppItem? {
        let panel = NSOpenPanel()
        panel.title = tr("选择需要配置的 Mac 应用程序")
        panel.prompt = tr("添加应用")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle, .application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)

        guard panel.runModal() == .OK, let url = panel.url else {
            return nil
        }
        return Self.inspectAppBundle(at: url, runningBundleIDs: Set(), runningPaths: Set())?.toTargetItem()
    }

    public func discoverInstalledAndRunningApps() async -> [MacInstalledAppDescriptor] {
        let runningApps = NSWorkspace.shared.runningApplications.filter {
            !$0.isTerminated && $0.activationPolicy == .regular
        }
        var runningIDs = Set<String>()
        var runningPaths = Set<String>()
        var seedURLs: [URL] = []

        for app in runningApps {
            if let bid = app.bundleIdentifier, !bid.isEmpty {
                if bid == SuperRayConstants.appBundleID { continue }
                runningIDs.insert(bid.lowercased())
            }
            if let url = app.bundleURL, url.pathExtension.lowercased() == "app" {
                runningPaths.insert(Self.normalizeAppPath(url.path))
                seedURLs.append(url)
            }
        }

        let rIDs = runningIDs
        let rPaths = runningPaths
        let seeds = seedURLs

        return await Task.detached(priority: .userInitiated) {
            var candidateURLs: [URL] = seeds
            let homeApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
            let searchRoots: [URL] = [
                URL(fileURLWithPath: "/Applications", isDirectory: true),
                homeApps,
                URL(fileURLWithPath: "/System/Applications", isDirectory: true),
                URL(fileURLWithPath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications", isDirectory: true),
            ]

            let fm = FileManager.default
            for root in searchRoots {
                guard let level1 = try? fm.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for item in level1 {
                    if item.pathExtension.lowercased() == "app" {
                        candidateURLs.append(item)
                    } else if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                        // Scan 1 subfolder level (e.g. /Applications/Utilities, /Applications/Setapp, JetBrains Toolbox)
                        if let level2 = try? fm.contentsOfDirectory(
                            at: item,
                            includingPropertiesForKeys: nil,
                            options: [.skipsHiddenFiles]
                        ) {
                            for sub in level2 where sub.pathExtension.lowercased() == "app" {
                                candidateURLs.append(sub)
                            }
                        }
                    }
                }
            }

            var seenKeys = Set<String>()
            var discovered: [MacInstalledAppDescriptor] = []

            for url in candidateURLs {
                guard let desc = Self.inspectAppBundle(at: url, runningBundleIDs: rIDs, runningPaths: rPaths) else {
                    continue
                }
                if desc.bundleIdentifier == SuperRayConstants.appBundleID {
                    continue
                }
                let dedupeKey = desc.bundleIdentifier.isEmpty ? desc.bundlePath.lowercased() : desc.bundleIdentifier.lowercased()
                if seenKeys.insert(dedupeKey).inserted {
                    discovered.append(desc)
                }
            }

            discovered.sort { lhs, rhs in
                if lhs.isRunning != rhs.isRunning {
                    return lhs.isRunning && !rhs.isRunning
                }
                return lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
            }
            return discovered
        }.value
    }

    nonisolated private static func inspectAppBundle(
        at url: URL,
        runningBundleIDs: Set<String>,
        runningPaths: Set<String>
    ) -> MacInstalledAppDescriptor? {
        let resolvedPath = url.resolvingSymlinksInPath().path
        let rawPath = url.path
        // Prefer standard `/Applications/Safari.app` user-visible path when valid
        let canonicalPath = FileManager.default.fileExists(atPath: rawPath) ? rawPath : resolvedPath
        guard canonicalPath.lowercased().hasSuffix(".app") else { return nil }

        let bundle = Bundle(url: URL(fileURLWithPath: canonicalPath))
        let bundleID = (bundle?.bundleIdentifier ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let display: String = {
            let fmName = FileManager.default.displayName(atPath: canonicalPath)
            let strippedFM = fmName.lowercased().hasSuffix(".app")
                ? String(fmName.dropLast(4))
                : fmName
            if !strippedFM.isEmpty {
                return strippedFM
            }
            if let locName = bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String, !locName.isEmpty {
                return locName
            }
            if let dispName = bundle?.infoDictionary?["CFBundleDisplayName"] as? String, !dispName.isEmpty {
                return dispName
            }
            if let bName = bundle?.infoDictionary?["CFBundleName"] as? String, !bName.isEmpty {
                return bName
            }
            return URL(fileURLWithPath: canonicalPath).deletingPathExtension().lastPathComponent
        }()

        let normPath = normalizeAppPath(canonicalPath)
        let normResolved = normalizeAppPath(resolvedPath)
        let isRunning = (!bundleID.isEmpty && runningBundleIDs.contains(bundleID.lowercased()))
            || runningPaths.contains(normPath)
            || runningPaths.contains(normResolved)

        let stableID = !bundleID.isEmpty ? bundleID : canonicalPath
        return MacInstalledAppDescriptor(
            id: stableID,
            displayName: display,
            bundleIdentifier: bundleID,
            bundlePath: canonicalPath,
            isRunning: isRunning
        )
    }

    nonisolated fileprivate static func normalizeAppPath(_ path: String) -> String {
        var clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.count > 1 && clean.hasSuffix("/") {
            clean.removeLast()
        }
        return clean.lowercased()
    }
}

// MARK: - High-Speed Darwin `<libproc.h>` Per-App Transparent Socket Router

public final class MacPerAppSocketRouter: @unchecked Sendable {
    private let plan: MacPerAppDispatcherPlan
    private let lock = NSLock()
    private var isStopped = false
    private var socksListenFD: Int32 = -1
    private var httpListenFD: Int32 = -1

    // Cached mapping of user PIDs belonging to any active selected app -> `MacTargetAppItem.id`
    private var targetPIDToAppID: [pid_t: String] = [:]
    private var lastPIDRefreshUptimeNs: UInt64 = 0

    // Short-lived (1.2s) ephemeral local port -> matchedAppID? micro-cache
    private var recentPortCache: [UInt16: (appID: String?, expiresNs: UInt64)] = [:]

    // Thread-safe per-app traffic & connection counters flushed periodically to MainActor telemetry
    private var localStats: [String: MacPerAppTrafficCounter] = [:]
    private var localUnmatchedConnections: Int = 0
    private var workspaceObservers: [NSObjectProtocol] = []
    private var telemetryFlushTimer: DispatchSourceTimer?

    public init(plan: MacPerAppDispatcherPlan) {
        self.plan = plan
    }

    public func start() throws {
        socksListenFD = try Self.bindListener(host: plan.publicListenHost, port: plan.publicSocksPort)
        do {
            httpListenFD = try Self.bindListener(host: plan.publicListenHost, port: plan.publicHttpPort)
        } catch {
            close(socksListenFD)
            socksListenFD = -1
            throw error
        }

        refreshTargetPIDMapLocked(force: true)
        installWorkspaceAppLifecycleObservers()
        startPeriodicTelemetryPublisher()

        let sFD = socksListenFD
        let hFD = httpListenFD
        let sListenPort = UInt16(clamping: plan.publicSocksPort)
        let hListenPort = UInt16(clamping: plan.publicHttpPort)

        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            self?.acceptLoop(listenFD: sFD, listenerPort: sListenPort, isHTTPListener: false)
        }
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            self?.acceptLoop(listenFD: hFD, listenerPort: hListenPort, isHTTPListener: true)
        }
    }

    public func stop() {
        lock.lock()
        if isStopped {
            lock.unlock()
            return
        }
        isStopped = true
        let sFD = socksListenFD
        let hFD = httpListenFD
        socksListenFD = -1
        httpListenFD = -1
        let observers = workspaceObservers
        workspaceObservers.removeAll()
        let timer = telemetryFlushTimer
        telemetryFlushTimer = nil
        lock.unlock()

        timer?.cancel()
        if sFD >= 0 {
            Darwin.shutdown(sFD, SHUT_RDWR)
            Darwin.close(sFD)
        }
        if hFD >= 0 {
            Darwin.shutdown(hFD, SHUT_RDWR)
            Darwin.close(hFD)
        }
        let nc = NSWorkspace.shared.notificationCenter
        for obs in observers {
            nc.removeObserver(obs)
        }
        Task { @MainActor in
            MacPerAppRuntimeTelemetry.shared.reset()
        }
    }

    deinit {
        stop()
    }

    // MARK: - Workspace Lifecycle & Telemetry Sync

    private func installWorkspaceAppLifecycleObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let launchObs = nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.refreshTargetPIDMapLocked(force: true)
            self.lock.unlock()
        }
        let termObs = nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.refreshTargetPIDMapLocked(force: true)
            self.lock.unlock()
        }
        lock.lock()
        workspaceObservers = [launchObs, termObs]
        lock.unlock()
    }

    private func startPeriodicTelemetryPublisher() {
        Task { @MainActor in
            MacPerAppRuntimeTelemetry.shared.isRouterRunning = true
        }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 0.8, repeating: 1.0)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stopped = self.isStopped
            let snapStats = self.localStats
            let snapUnmatched = self.localUnmatchedConnections
            let nowNs = DispatchTime.now().uptimeNanoseconds
            if self.recentPortCache.count > 256 {
                self.recentPortCache = self.recentPortCache.filter { $0.value.expiresNs > nowNs }
            }
            self.lock.unlock()
            guard !stopped else { return }
            Task { @MainActor in
                MacPerAppRuntimeTelemetry.shared.isRouterRunning = true
                MacPerAppRuntimeTelemetry.shared.perAppStats = snapStats
                MacPerAppRuntimeTelemetry.shared.unmatchedConnectionsCount = snapUnmatched
            }
        }
        lock.lock()
        telemetryFlushTimer = timer
        lock.unlock()
        timer.resume()
    }

    // MARK: - Socket Listener & Zero-Copy Bidirectional TCP Splice

    private static func bindListener(host: String, port: Int) throws -> Int32 {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr.s_addr = (host == "0.0.0.0") ? INADDR_ANY : inet_addr("127.0.0.1")

        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(fd, 256) == 0 else {
            let err = errno
            Darwin.close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }
        return fd
    }

    private func acceptLoop(listenFD: Int32, listenerPort: UInt16, isHTTPListener: Bool) {
        while true {
            var peerAddr = sockaddr_in()
            var peerLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &peerAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    Darwin.accept(listenFD, sockPtr, &peerLen)
                }
            }
            if clientFD < 0 {
                lock.lock()
                let stopped = isStopped
                lock.unlock()
                if stopped { break }
                if errno == EINTR { continue }
                usleep(10_000)
                continue
            }

            let clientEphemeralPort = UInt16(bigEndian: peerAddr.sin_port)
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.handleAcceptedConnection(
                    clientFD: clientFD,
                    clientEphemeralPort: clientEphemeralPort,
                    listenerPort: listenerPort,
                    isHTTPListener: isHTTPListener
                )
            }
        }
    }

    private func handleAcceptedConnection(
        clientFD: Int32,
        clientEphemeralPort: UInt16,
        listenerPort: UInt16,
        isHTTPListener: Bool
    ) {
        var one: Int32 = 1
        setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(clientFD, IPPROTO_TCP, TCP_NODELAY, &one, socklen_t(MemoryLayout<Int32>.size))

        let matchedAppID = resolveOwningSelectedAppID(
            clientPort: clientEphemeralPort,
            listenerPort: listenerPort
        )

        let targetBackendPort: Int = {
            switch plan.policy {
            case .onlySelectedAppsGlobalVPN:
                if matchedAppID != nil {
                    return isHTTPListener ? plan.forceProxyHttpPort : plan.forceProxySocksPort
                } else {
                    return isHTTPListener ? plan.forceDirectHttpPort : plan.forceDirectSocksPort
                }
            case .bypassSelectedAppsDirect:
                if matchedAppID != nil {
                    return isHTTPListener ? plan.forceDirectHttpPort : plan.forceDirectSocksPort
                } else {
                    return isHTTPListener ? plan.normalBackendHttpPort : plan.normalBackendSocksPort
                }
            }
        }()

        guard let backendFD = Self.connectLoopbackBackend(port: targetBackendPort) else {
            Darwin.close(clientFD)
            return
        }

        lock.lock()
        if let appID = matchedAppID {
            var entry = localStats[appID] ?? MacPerAppTrafficCounter()
            entry.activeConnections += 1
            entry.totalConnections += 1
            entry.lastActiveAt = Date()
            localStats[appID] = entry
        } else {
            localUnmatchedConnections += 1
        }
        lock.unlock()

        let relayGroup = DispatchGroup()
        relayGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let upBytes = Self.pumpHalfDuplex(from: clientFD, to: backendFD)
            Darwin.shutdown(backendFD, SHUT_WR)
            if let self, let appID = matchedAppID, upBytes > 0 {
                self.recordBytes(upBytes, for: appID)
            }
            relayGroup.leave()
        }

        relayGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let downBytes = Self.pumpHalfDuplex(from: backendFD, to: clientFD)
            Darwin.shutdown(clientFD, SHUT_WR)
            if let self, let appID = matchedAppID, downBytes > 0 {
                self.recordBytes(downBytes, for: appID)
            }
            relayGroup.leave()
        }

        relayGroup.notify(queue: DispatchQueue.global(qos: .utility)) { [weak self] in
            Darwin.close(clientFD)
            Darwin.close(backendFD)
            if let self, let appID = matchedAppID {
                self.lock.lock()
                if var entry = self.localStats[appID] {
                    entry.activeConnections = max(0, entry.activeConnections - 1)
                    self.localStats[appID] = entry
                }
                self.lock.unlock()
            }
        }
    }

    private func recordBytes(_ delta: Int64, for appID: String) {
        lock.lock()
        var entry = localStats[appID] ?? MacPerAppTrafficCounter()
        entry.transferredBytes += delta
        entry.lastActiveAt = Date()
        localStats[appID] = entry
        lock.unlock()
    }

    private static func connectLoopbackBackend(port: Int) -> Int32? {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return nil }
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let rc = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard rc == 0 else {
            Darwin.close(fd)
            return nil
        }
        return fd
    }

    private static func pumpHalfDuplex(from src: Int32, to dst: Int32) -> Int64 {
        var total: Int64 = 0
        var buffer = [UInt8](repeating: 0, count: 32_768)
        while true {
            let n = buffer.withUnsafeMutableBytes { rawBuf in
                Darwin.recv(src, rawBuf.baseAddress, rawBuf.count, 0)
            }
            if n <= 0 { break }
            let ok = buffer.withUnsafeBytes { rawBuf -> Bool in
                guard let base = rawBuf.baseAddress else { return false }
                var offset = 0
                while offset < n {
                    let written = Darwin.send(dst, base.advanced(by: offset), n - offset, 0)
                    if written <= 0 { return false }
                    offset += written
                }
                return true
            }
            total += Int64(n)
            if !ok { break }
        }
        return total
    }

    // MARK: - Darwin `<libproc.h>` Process & Socket Ownership Resolution

    private func resolveOwningSelectedAppID(clientPort: UInt16, listenerPort: UInt16) -> String? {
        guard clientPort > 0 else { return nil }
        let nowNs = DispatchTime.now().uptimeNanoseconds

        lock.lock()
        if let cached = recentPortCache[clientPort], cached.expiresNs > nowNs {
            lock.unlock()
            return cached.appID
        }
        if nowNs - lastPIDRefreshUptimeNs > 2_000_000_000 {
            refreshTargetPIDMapLocked(force: true)
        }
        let currentCandidates = targetPIDToAppID
        let shouldAllowRetryRefresh = (nowNs - lastPIDRefreshUptimeNs) > 350_000_000
        lock.unlock()

        if let hit = Self.findPIDOwningPort(
            clientPort: clientPort,
            listenerPort: listenerPort,
            among: currentCandidates
        ) {
            cachePortResult(clientPort: clientPort, appID: hit, nowNs: nowNs)
            return hit
        }

        // If a selected app or its network helper subprocess launched <2s ago, refresh PID table once and re-check new PIDs
        if shouldAllowRetryRefresh {
            lock.lock()
            let previousPIDs = Set(targetPIDToAppID.keys)
            refreshTargetPIDMapLocked(force: true)
            let freshOnly = targetPIDToAppID.filter { !previousPIDs.contains($0.key) }
            lock.unlock()

            if !freshOnly.isEmpty,
               let hit = Self.findPIDOwningPort(
                   clientPort: clientPort,
                   listenerPort: listenerPort,
                   among: freshOnly
               ) {
                cachePortResult(clientPort: clientPort, appID: hit, nowNs: nowNs)
                return hit
            }
        }

        cachePortResult(clientPort: clientPort, appID: nil, nowNs: nowNs)
        return nil
    }

    private func cachePortResult(clientPort: UInt16, appID: String?, nowNs: UInt64) {
        lock.lock()
        recentPortCache[clientPort] = (appID: appID, expiresNs: nowNs + 1_200_000_000)
        lock.unlock()
    }

    private static func findPIDOwningPort(
        clientPort: UInt16,
        listenerPort: UInt16,
        among candidates: [pid_t: String]
    ) -> String? {
        guard !candidates.isEmpty else { return nil }
        let sockInfoStride = Int32(MemoryLayout<socket_fdinfo>.stride)
        let fdInfoStride = MemoryLayout<proc_fdinfo>.stride

        for (pid, appID) in candidates {
            let estimatedBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard estimatedBytes > 0 else { continue }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: max(4, Int(estimatedBytes) / fdInfoStride + 12))
            let actualBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * fdInfoStride))
            guard actualBytes > 0 else { continue }
            let fdCount = Int(actualBytes) / fdInfoStride

            for idx in 0..<fdCount where fds[idx].proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
                var sInfo = socket_fdinfo()
                let got = proc_pidfdinfo(pid, fds[idx].proc_fd, PROC_PIDFDSOCKETINFO, &sInfo, sockInfoStride)
                guard got == sockInfoStride, sInfo.psi.soi_kind == SOCKINFO_TCP else { continue }
                let lport = UInt16(bigEndian: UInt16(truncatingIfNeeded: sInfo.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport))
                if lport == clientPort {
                    let fport = UInt16(bigEndian: UInt16(truncatingIfNeeded: sInfo.psi.soi_proto.pri_tcp.tcpsi_ini.insi_fport))
                    if fport == listenerPort || fport == 0 {
                        return appID
                    }
                }
            }
        }
        return nil
    }

    private func refreshTargetPIDMapLocked(force: Bool) {
        let nowNs = DispatchTime.now().uptimeNanoseconds
        if !force && (nowNs - lastPIDRefreshUptimeNs) < 300_000_000 {
            return
        }
        lastPIDRefreshUptimeNs = nowNs

        let targets = plan.activeApps
        guard !targets.isEmpty else {
            targetPIDToAppID = [:]
            return
        }

        let myPID = getpid()
        let uid = getuid()

        // Normalize target matchers (bundle path prefixes, resolved symlink path prefixes, and bundle IDs)
        struct CompiledAppMatcher {
            let appID: String
            let bundleIDLower: String
            let bundleIDDotPrefix: String
            let pathPrefixes: [String]
            let isSafari: Bool
        }

        let matchers: [CompiledAppMatcher] = targets.map { item in
            let bid = item.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let normRaw = MacApplicationCatalogService.normalizeAppPath(item.bundlePath)
            let resolved = MacApplicationCatalogService.normalizeAppPath(
                URL(fileURLWithPath: item.bundlePath).resolvingSymlinksInPath().path
            )
            var prefixes: [String] = []
            if !normRaw.isEmpty { prefixes.append(normRaw + "/") }
            if !resolved.isEmpty && resolved != normRaw { prefixes.append(resolved + "/") }
            let isSafari = (bid == "com.apple.safari") || normRaw.hasSuffix("/safari.app")
            return CompiledAppMatcher(
                appID: item.id,
                bundleIDLower: bid,
                bundleIDDotPrefix: bid.isEmpty ? "" : (bid + "."),
                pathPrefixes: prefixes,
                isSafari: isSafari
            )
        }

        var matchedMap: [pid_t: String] = [:]

        // 1. Query user process table (`KERN_PROC_UID`) to obtain both `pid` and `ppid` in one syscall
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: uid)]
        var bufSize: Int = 0
        var parentByPID: [pid_t: pid_t] = [:]
        var userPIDs: [pid_t] = []

        if sysctl(&mib, 4, nil, &bufSize, nil, 0) == 0 && bufSize > 0 {
            let count = bufSize / MemoryLayout<kinfo_proc>.stride + 32
            var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)
            var actualSize = procs.count * MemoryLayout<kinfo_proc>.stride
            if sysctl(&mib, 4, &procs, &actualSize, nil, 0) == 0 {
                let actualCount = actualSize / MemoryLayout<kinfo_proc>.stride
                for i in 0..<actualCount {
                    let pid = procs[i].kp_proc.p_pid
                    let ppid = procs[i].kp_eproc.e_ppid
                    if pid > 0 && pid != myPID {
                        userPIDs.append(pid)
                        parentByPID[pid] = ppid
                    }
                }
            }
        }

        if userPIDs.isEmpty {
            let byteCount = proc_listpids(UInt32(PROC_UID_ONLY), uid, nil, 0)
            var pids = [pid_t](repeating: 0, count: max(1, Int(byteCount) / MemoryLayout<pid_t>.stride + 16))
            let got = proc_listpids(UInt32(PROC_UID_ONLY), uid, &pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
            let n = max(0, Int(got) / MemoryLayout<pid_t>.stride)
            for i in 0..<n where pids[i] > 0 && pids[i] != myPID {
                userPIDs.append(pids[i])
            }
        }

        // 2. Match executable paths via `proc_pidpath` (catches main app + Chromium/Electron/WeChat/Helper XPC bundles!)
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        for pid in userPIDs {
            let len = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
            guard len > 0 else { continue }
            let pathLower = String(cString: pathBuf).lowercased()

            for matcher in matchers {
                if matcher.pathPrefixes.contains(where: { pathLower.hasPrefix($0) }) {
                    matchedMap[pid] = matcher.appID
                    break
                }
                if matcher.isSafari && pathLower.contains("/cryptexes/app/system/")
                    && pathLower.contains("com.apple.webkit.networking") {
                    matchedMap[pid] = matcher.appID
                    break
                }
            }
        }

        // 3. Also check `NSRunningApplication` bundle identifiers (catches helper processes with matching bundle ID prefixes)
        for running in NSWorkspace.shared.runningApplications where !running.isTerminated {
            let pid = running.processIdentifier
            guard pid > 0, pid != myPID, matchedMap[pid] == nil else { continue }
            guard let bid = running.bundleIdentifier?.lowercased(), !bid.isEmpty else { continue }
            for matcher in matchers where !matcher.bundleIDLower.isEmpty {
                if bid == matcher.bundleIDLower || (!matcher.bundleIDDotPrefix.isEmpty && bid.hasPrefix(matcher.bundleIDDotPrefix)) {
                    matchedMap[pid] = matcher.appID
                    break
                }
            }
        }

        // 4. Propagate down parent -> child `ppid` chains (catches spawned CLI/helper subprocesses outside `.app` bundle)
        if !matchedMap.isEmpty && !parentByPID.isEmpty {
            for pid in userPIDs where matchedMap[pid] == nil {
                var cursor = parentByPID[pid]
                var hops = 0
                while let p = cursor, p > 1, hops < 6 {
                    if let inheritedAppID = matchedMap[p] {
                        matchedMap[pid] = inheritedAppID
                        break
                    }
                    cursor = parentByPID[p]
                    hops += 1
                }
            }
        }

        targetPIDToAppID = matchedMap
    }
}
#endif
