import Foundation
import SwiftUI
#if os(macOS)
import AppKit
import Darwin

// MARK: - Strict Single-Instance Process Lock & Existing-Window Wakeup Handoff (macOS)

enum MacSingleInstanceGuard {
    static let activateNotificationName = Notification.Name("com.superray.app.activateSingleInstance")
    private static var heldLockFileDescriptor: Int32 = -1

    /// Canonical per-user lock path shared across all `.app` copies (signed, unsigned, Xcode DerivedData, or `/Applications`).
    private static var lockFilePath: String {
        "/tmp/com.superray.app.uid-\(Darwin.getuid()).single-instance.lock"
    }

    private static var isLaunchedFromXcodeDebugger: Bool {
        let env = ProcessInfo.processInfo.environment
        if env["__XCODE_BUILT_PRODUCTS_DIR_PATHS"] != nil || env["XCODE_RUNNING_FOR_PREVIEWS"] != nil {
            return true
        }
        return CommandLine.arguments.contains("-NSDocumentRevisionsDebugMode")
    }

    /// Queries XNU `sysctl(KERN_PROC_PID)` to ignore dying/zombie (`P_WEXIT` / `SZOMB`, e.g. `SX` processes held by lldb).
    private static func isProcessGenuinelyAlive(_ pid: pid_t) -> Bool {
        guard pid > 0, Darwin.kill(pid, 0) == 0 else { return false }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        let rc = sysctl(&mib, 4, &info, &size, nil, 0)
        guard rc == 0, size > 0 else { return false }
        let pStat = Int32(info.kp_proc.p_stat)
        let pFlag = Int32(info.kp_proc.p_flag)
        if pStat == SZOMB || (pFlag & P_WEXIT) != 0 {
            return false
        }
        return true
    }

    private static func readLockedHolderPID() -> pid_t? {
        guard let text = try? String(contentsOfFile: lockFilePath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let raw = Int32(text),
              raw > 0 else {
            return nil
        }
        return raw
    }

    private static func livePeerApplications(excluding myPID: pid_t) -> [NSRunningApplication] {
        let bundlePeers = NSRunningApplication.runningApplications(withBundleIdentifier: SuperRayConstants.appBundleID)
        let workspacePeers = NSWorkspace.shared.runningApplications.filter {
            $0.executableURL?.lastPathComponent == "SuperRay"
        }
        var peerByPID: [pid_t: NSRunningApplication] = [:]
        for app in (bundlePeers + workspacePeers)
        where app.processIdentifier != myPID
            && !app.isTerminated
            && app.activationPolicy != .prohibited
            && isProcessGenuinelyAlive(app.processIdentifier) {
            peerByPID[app.processIdentifier] = app
        }
        return Array(peerByPID.values)
    }

    /// Ensures strictly ONE GUI `SuperRay` process ever runs on macOS via an atomic XNU kernel `O_EXLOCK` lock.
    static func enforceSingleInstanceOrHandoff() {
        let myPID = ProcessInfo.processInfo.processIdentifier

        var fd = Darwin.open(lockFilePath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)

        if fd < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) {
            var activeApps: [NSRunningApplication] = []
            if let holderPID = readLockedHolderPID(),
               holderPID != myPID,
               isProcessGenuinelyAlive(holderPID),
               let holderApp = NSRunningApplication(processIdentifier: holderPID) {
                activeApps.append(holderApp)
            } else {
                activeApps = livePeerApplications(excluding: myPID)
            }

            if isLaunchedFromXcodeDebugger {
                for oldApp in activeApps {
                    _ = oldApp.terminate()
                }
                let deadline = Date().addingTimeInterval(1.4)
                while Date() < deadline {
                    fd = Darwin.open(lockFilePath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)
                    if fd >= 0 { break }
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if fd < 0 {
                    for stubborn in activeApps where isProcessGenuinelyAlive(stubborn.processIdentifier) {
                        _ = stubborn.forceTerminate()
                    }
                    Thread.sleep(forTimeInterval: 0.1)
                    fd = Darwin.open(lockFilePath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)
                }
            } else {
                handoffToExistingInstanceAndExit(existingApps: activeApps)
            }
        }

        if fd >= 0 {
            _ = Darwin.ftruncate(fd, 0)
            let pidText = "\(myPID)\n"
            _ = pidText.withCString { ptr in
                Darwin.write(fd, ptr, strlen(ptr))
            }
            heldLockFileDescriptor = fd
        }
    }

    private static func handoffToExistingInstanceAndExit(existingApps: [NSRunningApplication]) {
        // Extract any .superray file path or superray:// URL passed via command line
        var userInfo: [String: String] = [:]
        for arg in CommandLine.arguments.dropFirst() where !arg.hasPrefix("-") {
            if arg.lowercased().hasPrefix("superray://") || arg.lowercased().hasSuffix(".superray") {
                userInfo["forwardedTarget"] = arg
                break
            }
        }

        DistributedNotificationCenter.default().postNotificationName(
            activateNotificationName,
            object: SuperRayConstants.appBundleID,
            userInfo: userInfo.isEmpty ? nil : userInfo,
            deliverImmediately: true
        )

        for app in existingApps {
            app.unhide()
            _ = app.activate(options: [.activateAllWindows])
        }
        Darwin.exit(0)
    }
}

final class SuperRayMacAppDelegate: NSObject, NSApplicationDelegate {
    var shouldKeepAliveInMenuBar: () -> Bool = { true }
    weak var storeRef: AppStore?
    private var distributedObserverInstalled = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        installSingleInstanceWakeupObserverIfNeeded()
        if let storeRef {
            MacStatusBarResidentController.shared.configure(store: storeRef)
            MacMainMenuController.shared.configure(store: storeRef)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            MacMainMenuController.shared.enforceCustomMainMenuIfNeeded()
        }
    }

    private func installSingleInstanceWakeupObserverIfNeeded() {
        guard !distributedObserverInstalled else { return }
        distributedObserverInstalled = true

        DistributedNotificationCenter.default().addObserver(
            forName: MacSingleInstanceGuard.activateNotificationName,
            object: SuperRayConstants.appBundleID,
            queue: .main
        ) { [weak self] note in
            let forwarded = note.userInfo?["forwardedTarget"] as? String
            MainActor.assumeIsolated {
                MacWindowActivationHelper.bringMainWorkspaceToFront()
                if let forwarded, !forwarded.isEmpty, let store = self?.storeRef {
                    let url: URL? = forwarded.lowercased().hasPrefix("superray://")
                        ? URL(string: forwarded)
                        : URL(fileURLWithPath: forwarded)
                    if let url {
                        Task { await store.handleIncomingURL(url) }
                    }
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MacWindowActivationHelper.bringMainWorkspaceToFront()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep SuperRay alive as a resident background utility in the macOS top-right Menu Bar
        return !shouldKeepAliveInMenuBar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Synchronously stop any temporary capture proxy & restore macOS system proxy settings on Cmd+Q / system logout
        // so Safari & system networking NEVER remain pointed to a closed local port.
        MacPacketCaptureProxyService.shared.stop(restoreNormalProxy: false)
        MacSystemProxyManager.clearSystemProxy()
    }
}
#endif

@main
enum SuperRayMainEntry {
    static func main() {
        SuperRaySecuritySeal.armAntiDebuggerIfDistribution()
        #if os(macOS)
        if CommandLine.arguments.count >= 2 && CommandLine.arguments[1] == "--libxray-ping-worker" {
            LibXrayBridge.runIsolatedWorkerFromStandardIO()
            return
        }
        MacSingleInstanceGuard.enforceSingleInstanceOrHandoff()
        #endif
        MainActor.assumeIsolated {
            AppStore.registerShortcutIntentBridge()
        }
        SuperRayApp.main()
    }
}

struct SuperRayApp: App {
    @State private var store = AppStore.shared
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @NSApplicationDelegateAdaptor(SuperRayMacAppDelegate.self) private var macAppDelegate
    #elseif os(iOS)
    @UIApplicationDelegateAdaptor(SuperRayIOSAppDelegate.self) private var iosAppDelegate
    #endif

    var body: some Scene {
        #if os(macOS)
        // Strictly Single-Instance Primary Workspace Window on macOS (never spawns a 2nd duplicate window)
        Window("SuperRay", id: "main-workspace") {
            RootShellView()
                .environment(store)
                .environment(\.locale, store.preferences.language.resolvedLocale)
                .preferredColorScheme(store.preferences.appearanceMode.preferredColorScheme)
                .frame(minWidth: 780, minHeight: 560)
                .onAppear {
                    let s = store
                    macAppDelegate.storeRef = s
                    macAppDelegate.shouldKeepAliveInMenuBar = {
                        guard s.hasAcceptedFirstLaunchDisclaimer else { return false }
                        return s.preferences.showMenuBarExtra || s.connectionStatus == .connected || s.isConnectionPaused
                    }
                    MacStatusBarResidentController.shared.configure(store: s)
                    MacMainMenuController.shared.configure(store: s)
                    DispatchQueue.main.async {
                        MacMainMenuController.shared.enforceCustomMainMenuIfNeeded()
                    }
                }
                .onChange(of: store.preferences.language) { _, _ in
                    MacMainMenuController.shared.rebuildTopLevelMenuBar()
                }
                .onOpenURL { url in
                    MacWindowActivationHelper.bringMainWorkspaceToFront()
                    Task {
                        await store.handleIncomingURL(url)
                    }
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            await store.handleAppDidBecomeActive()
                        }
                    } else {
                        BiometricPrivacyService.shared.invalidateGraceSession()
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1140, height: 740)
        .handlesExternalEvents(matching: Set(arrayLiteral: "*"))
        #else
        WindowGroup(id: "main-workspace") {
            RootShellView()
                .environment(store)
                .environment(\.locale, store.preferences.language.resolvedLocale)
                .preferredColorScheme(store.preferences.appearanceMode.preferredColorScheme)
                .onOpenURL { url in
                    Task {
                        await store.handleIncomingURL(url)
                    }
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            await store.handleAppDidBecomeActive()
                        }
                    } else {
                        BiometricPrivacyService.shared.invalidateGraceSession()
                    }
                }
        }
        #endif
    }
}
