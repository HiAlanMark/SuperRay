import Foundation

struct PathSnapshot: Equatable, Sendable {
    var interface: String
    var ipv4: [String]
    var gateways: [String]
    var ipv6Prefixes: [String]

    init(interface: String, ipv4: [String], gateways: [String], ipv6Prefixes: [String] = []) {
        self.interface = interface
        self.ipv4 = Array(Set(ipv4)).sorted()
        self.gateways = Array(Set(gateways)).sorted()
        let ipv6Only = self.ipv4.allSatisfy(Self.isXlatClient)
        self.ipv6Prefixes = ipv6Only ? Array(Set(ipv6Prefixes)).sorted() : []
    }

    private static func isXlatClient(_ address: String) -> Bool {
        let octets = address.split(separator: ".").compactMap { UInt8($0) }
        return octets.count == 4 && octets[0] == 192 && octets[1] == 0 && octets[2] == 0 && octets[3] < 8
    }

    static func globalPrefix64(_ address: [UInt8]) -> String? {
        guard address.count == 16, address[0] & 0xE0 == 0x20 else { return nil }
        let groups = stride(from: 0, to: 8, by: 2).map {
            String(UInt16(address[$0]) << 8 | UInt16(address[$0 + 1]), radix: 16)
        }
        return groups.joined(separator: ":") + "::/64"
    }
}

struct PathChangePolicy: Sendable {
    struct Tunables: Sendable {
        var settleDelay = 1.5
        var maxBurst = 8.0
        var minInterval = 5.0
        var minSleep = 10.0
    }

    let tunables: Tunables
    private(set) var baseline: PathSnapshot?
    private var strayed: [PathSnapshot] = []
    private var latest: PathSnapshot?
    private var staleAfterSleep = false
    private var wakeReset: Double?
    private var seeded = false
    private var burstStart: Double?
    private var settleDue: Double?
    private var deferredUntil: Double?
    private var lastReset: Double?

    init(_ tunables: Tunables = Tunables()) {
        self.tunables = tunables
    }

    var nextDue: Double? {
        [settleDue, deferredUntil].compactMap { $0 }.min()
    }

    mutating func update(_ snapshot: PathSnapshot?, now: Double) {
        guard seeded else {
            seeded = true
            latest = snapshot
            baseline = snapshot
            return
        }
        let undecided = staleAfterSleep || (baseline == nil && snapshot != nil)
        guard snapshot != latest || (undecided && settleDue == nil) else { return }
        if let reset = wakeReset, snapshot != baseline || now - reset >= tunables.settleDelay {
            wakeReset = nil
            if now - reset < tunables.settleDelay { baseline = nil }
        }
        latest = snapshot
        guard snapshot != nil else {
            burstStart = nil
            settleDue = nil
            return
        }
        let start = burstStart ?? now
        burstStart = start
        settleDue = min(now + tunables.settleDelay, start + tunables.maxBurst)
    }

    mutating func tick(now: Double, current: PathSnapshot?) -> [PathSnapshot]? {
        guard let due = nextDue, now >= due else { return nil }
        if let settle = settleDue, now >= settle {
            settleDue = nil
            burstStart = nil
        }
        if let deferred = deferredUntil, now >= deferred {
            deferredUntil = nil
        }
        guard settleDue == nil, let current else { return nil }
        guard let baseline else {
            self.baseline = current
            staleAfterSleep = false
            return nil
        }
        let earlier = [baseline] + strayed
        let previous = staleAfterSleep ? earlier : earlier.filter { $0 != current }
        guard !previous.isEmpty else { return nil }
        if let last = lastReset, now - last < tunables.minInterval {
            deferredUntil = last + tunables.minInterval
            if current != baseline, !strayed.contains(current) { strayed.append(current) }
            return nil
        }
        lastReset = now
        self.baseline = current
        strayed = []
        staleAfterSleep = false
        wakeReset = nil
        return previous
    }

    static func keepLocalAddrs(previous: [PathSnapshot], current: PathSnapshot, addresses: [String]) -> [String]? {
        guard !addresses.isEmpty, !previous.isEmpty,
              previous.allSatisfy({ $0.interface != current.interface && Set($0.ipv4).isDisjoint(with: current.ipv4) })
        else { return nil }
        return addresses
    }
}
