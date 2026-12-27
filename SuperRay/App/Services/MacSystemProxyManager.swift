#if os(macOS)
import AppKit
import Foundation

/// Manages macOS system-wide HTTP, HTTPS, and SOCKS5 proxy settings via `/usr/sbin/networksetup`
/// with automatic crash-recovery healing on launch and guaranteed cleanup on disconnect or app quit.
public enum MacSystemProxyManager {
    private static let appliedServicesDefaultsKey = "superray.mac.system_proxy.applied_services"
    private static let appliedPortsDefaultsKey = "superray.mac.system_proxy.applied_ports"

    private static let bypassDomains: [String] = [
        "127.0.0.1",
        "localhost",
        "*.local",
        "169.254/16",
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
    ]

    /// Lists active, enabled hardware network services (e.g. "Wi-Fi", "Ethernet", "USB 10/100/1000 LAN").
    public static func listEnabledNetworkServices() -> [String] {
        guard let output = runNetworkSetup(["-listallnetworkservices"]) else {
            return []
        }
        var services: [String] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("An asterisk") || line.hasPrefix("*") {
                continue
            }
            // Skip virtual VPN / bridge / Thunderbolt Bridge interfaces that don't carry primary upstream traffic
            let lower = line.lowercased()
            if lower.contains("superray") || lower.contains("super ray") || lower.contains("thunderbolt bridge") || lower.contains("iphone usb") {
                continue
            }
            services.append(line)
        }
        return services
    }

    /// Enables HTTP, HTTPS, and SOCKS5 system proxies pointing to `127.0.0.1` on active macOS network services.
    @discardableResult
    public static func applySystemProxy(
        socksPort: Int,
        httpPort: Int,
        customBypassDomains: [String]? = nil
    ) -> Bool {
        let services = listEnabledNetworkServices()
        guard !services.isEmpty else { return false }

        let host = SuperRayConstants.proxyHost
        let effectiveBypass: [String] = {
            if let custom = customBypassDomains, !custom.isEmpty {
                return custom
            }
            return bypassDomains
        }()
        var appliedServices: [String] = []

        for service in services {
            var ok = true
            if httpPort > 0 {
                ok = runNetworkSetupExitZero(["-setwebproxy", service, host, "\(httpPort)"]) && ok
                ok = runNetworkSetupExitZero(["-setsecurewebproxy", service, host, "\(httpPort)"]) && ok
                _ = runNetworkSetupExitZero(["-setwebproxystate", service, "on"])
                _ = runNetworkSetupExitZero(["-setsecurewebproxystate", service, "on"])
            }
            if socksPort > 0 {
                ok = runNetworkSetupExitZero(["-setsocksfirewallproxy", service, host, "\(socksPort)"]) && ok
                _ = runNetworkSetupExitZero(["-setsocksfirewallproxystate", service, "on"])
            }
            _ = runNetworkSetupExitZero(["-setproxybypassdomains", service] + effectiveBypass)
            if ok {
                appliedServices.append(service)
            }
        }

        if !appliedServices.isEmpty {
            UserDefaults.standard.set(appliedServices, forKey: appliedServicesDefaultsKey)
            UserDefaults.standard.set([socksPort, httpPort], forKey: appliedPortsDefaultsKey)
            UserDefaults.standard.synchronize()
            return true
        }
        return false
    }

    /// Disables HTTP, HTTPS, and SOCKS5 system proxies across all previously modified (or active) services.
    public static func clearSystemProxy() {
        let recorded = (UserDefaults.standard.stringArray(forKey: appliedServicesDefaultsKey)) ?? []
        let targetServices = Array(Set(recorded + listEnabledNetworkServices()))
        guard !targetServices.isEmpty else { return }

        for service in targetServices {
            // Only turn off if we recorded applying it OR if the service currently points to 127.0.0.1 on our ports
            if recorded.contains(service) || isServicePointingToLocalSuperRay(service) {
                _ = runNetworkSetupExitZero(["-setwebproxystate", service, "off"])
                _ = runNetworkSetupExitZero(["-setsecurewebproxystate", service, "off"])
                _ = runNetworkSetupExitZero(["-setsocksfirewallproxystate", service, "off"])
            }
        }

        UserDefaults.standard.removeObject(forKey: appliedServicesDefaultsKey)
        UserDefaults.standard.removeObject(forKey: appliedPortsDefaultsKey)
        UserDefaults.standard.synchronize()
    }

    /// Heals orphaned `127.0.0.1` system proxy settings if the app was previously force-killed while connected.
    public static func healOrphanedProxyOnStartupIfNeeded(isCoreCurrentlyRunning: Bool) {
        guard !isCoreCurrentlyRunning else { return }
        let recorded = UserDefaults.standard.stringArray(forKey: appliedServicesDefaultsKey) ?? []
        if !recorded.isEmpty {
            clearSystemProxy()
            return
        }
        // Also check if any service is still enabled on 127.0.0.1:10809 or 127.0.0.1:10810
        for service in listEnabledNetworkServices() where isServicePointingToLocalSuperRay(service) {
            _ = runNetworkSetupExitZero(["-setwebproxystate", service, "off"])
            _ = runNetworkSetupExitZero(["-setsecurewebproxystate", service, "off"])
            _ = runNetworkSetupExitZero(["-setsocksfirewallproxystate", service, "off"])
        }
    }

    private static func isServicePointingToLocalSuperRay(_ service: String) -> Bool {
        let recordedPorts = Set(UserDefaults.standard.array(forKey: appliedPortsDefaultsKey) as? [Int] ?? [10809, 10810])
        for flag in ["-getwebproxy", "-getsecurewebproxy", "-getsocksfirewallproxy"] {
            guard let info = runNetworkSetup([flag, service]) else { continue }
            let lines = info.components(separatedBy: .newlines)
            let enabled = lines.contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("Enabled: Yes") }
            let isLocal = lines.contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("Server: 127.0.0.1") }
            let matchesPort = lines.contains { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("Port:") else { return false }
                let numStr = trimmed.replacingOccurrences(of: "Port:", with: "").trimmingCharacters(in: .whitespaces)
                if let port = Int(numStr) {
                    return recordedPorts.contains(port) || port == 10809 || port == 10810
                }
                return false
            }
            if enabled && isLocal && matchesPort {
                return true
            }
        }
        return false
    }

    private static func runNetworkSetup(_ arguments: [String]) -> String? {
        let exe = URL(fileURLWithPath: "/usr/sbin/networksetup")
        guard FileManager.default.isExecutableFile(atPath: exe.path) else { return nil }
        let proc = Process()
        proc.executableURL = exe
        proc.arguments = arguments
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private static func runNetworkSetupExitZero(_ arguments: [String]) -> Bool {
        let exe = URL(fileURLWithPath: "/usr/sbin/networksetup")
        guard FileManager.default.isExecutableFile(atPath: exe.path) else { return false }
        let proc = Process()
        proc.executableURL = exe
        proc.arguments = arguments
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }
}
#endif
