import Darwin
import Foundation
import Network

final class PathChangeMonitor: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.superray.app.tunnel.path")
    private var policy: PathChangePolicy
    private var path: NWPath?
    private var onReset: (@Sendable ([String]?) -> Void)?
    private var timer: DispatchSourceTimer?
    private var cancelled = false

    init(policy: PathChangePolicy = PathChangePolicy()) {
        self.policy = policy
    }

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in self?.handle(path) }
        monitor.start(queue: queue)
    }

    func arm(onReset: @escaping @Sendable ([String]?) -> Void) {
        queue.async {
            guard !self.cancelled else { return }
            self.onReset = onReset
            self.drain()
        }
    }

    func cancel() {
        monitor.cancel()
        queue.async {
            self.cancelled = true
            self.onReset = nil
            self.timer?.cancel()
            self.timer = nil
        }
    }

    private static func now() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9
    }

    private func handle(_ path: NWPath) {
        guard !cancelled else { return }
        self.path = path
        let snapshot = Self.read(path)?.snapshot
        policy.update(snapshot, now: Self.now())
        drain()
    }

    private func drain() {
        guard !cancelled, let onReset else { return }
        let current = path == nil ? nil : Self.read(monitor.currentPath)
        if let previous = policy.tick(now: Self.now(), current: current?.snapshot), let current {
            let keep = PathChangePolicy.keepLocalAddrs(
                previous: previous,
                current: current.snapshot,
                addresses: current.addresses
            )
            onReset(keep)
        }
        timer?.cancel()
        timer = nil
        guard let due = policy.nextDue else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + min(max(0, due - Self.now()), 5), leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in self?.drain() }
        timer.resume()
        self.timer = timer
    }

    static func read(_ path: NWPath) -> (snapshot: PathSnapshot, addresses: [String])? {
        let physical: [NWInterface.InterfaceType] = [.wifi, .cellular, .wiredEthernet]
        guard path.status == .satisfied,
              let interface = path.availableInterfaces.first(where: { physical.contains($0.type) }) else {
            return nil
        }
        let gateways = path.gateways.compactMap { endpoint -> String? in
            guard case let .hostPort(host, _) = endpoint, case let .ipv4(address) = host else { return nil }
            return "\(address)"
        }
        let addresses = addresses(of: interface.name)
        let snapshot = PathSnapshot(
            interface: "\(interface.type):\(interface.name)",
            ipv4: addresses.ipv4,
            gateways: gateways,
            ipv6Prefixes: addresses.ipv6Prefixes
        )
        return (snapshot, addresses.ipv4 + addresses.ipv6)
    }

    private static func addresses(of name: String) -> (ipv4: [String], ipv6: [String], ipv6Prefixes: [String]) {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return ([], [], []) }
        defer { freeifaddrs(head) }
        var ipv4: [String] = []
        var ipv6: [String] = []
        var prefixes: [String] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let address = entry.pointee.ifa_addr,
                  String(cString: entry.pointee.ifa_name) == name else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(
                address,
                socklen_t(address.pointee.sa_len),
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
            ) == 0 else { continue }
            let text = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if family == AF_INET {
                ipv4.append(text)
                continue
            }
            ipv6.append(String(text.prefix { $0 != "%" }))
            let bytes = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                withUnsafeBytes(of: $0.pointee.sin6_addr) { Array($0) }
            }
            if let prefix = PathSnapshot.globalPrefix64(bytes) { prefixes.append(prefix) }
        }
        return (ipv4, ipv6, prefixes)
    }
}
