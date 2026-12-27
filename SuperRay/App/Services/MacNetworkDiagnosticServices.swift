import Darwin
import Foundation
import Network
import Observation

// MARK: - 1. Live Xray Access Log Connection & Routing Sniffer (Incremental Tail, 0% Idle CPU)

public struct CapturedXrayFlowItem: Identifiable, Equatable, Sendable {
    public enum RouteDisposition: String, Sendable {
        case proxy
        case direct
        case block
        case dns
        case other
    }

    public let id: UUID
    public let timestampText: String
    public let clientAddress: String
    public let accepted: Bool
    public let transportProto: String
    public let targetHost: String
    public let targetPort: Int
    public let inboundTag: String
    public let outboundTag: String
    public let disposition: RouteDisposition
    public let rawLine: String
}

@Observable
@MainActor
public final class MacAccessLogStreamMonitor {
    public var items: [CapturedXrayFlowItem] = []
    public var isPaused: Bool = false
    public var totalCapturedCount: Int = 0
    public var proxyHitCount: Int = 0
    public var directHitCount: Int = 0
    public var blockHitCount: Int = 0

    private var tailTask: Task<Void, Never>?
    private var lastFileOffset: UInt64 = 0
    private var partialLineBuffer: String = ""

    public init() {}

    public func startMonitoring() {
        guard tailTask == nil else { return }
        pollIncrementalBytes()
        tailTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 550_000_000)
                if let self, !self.isPaused {
                    self.pollIncrementalBytes()
                }
            }
        }
    }

    public func stopMonitoring() {
        tailTask?.cancel()
        tailTask = nil
    }

    public func clear() {
        items.removeAll()
        totalCapturedCount = 0
        proxyHitCount = 0
        directHitCount = 0
        blockHitCount = 0
    }

    public func exportAsJSON() -> String {
        let payload: [[String: Any]] = items.map { item in
            [
                "time": item.timestampText,
                "client": item.clientAddress,
                "status": item.accepted ? "accepted" : "rejected",
                "transport": item.transportProto,
                "host": item.targetHost,
                "port": item.targetPort,
                "inbound": item.inboundTag,
                "outbound": item.outboundTag,
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return text
    }

    private func pollIncrementalBytes() {
        let logURL = SuperRayConstants.runtimeDirectoryURL().appendingPathComponent("access.log")
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: logURL.path),
              let fileSize = (attrs[.size] as? NSNumber)?.uint64Value else {
            return
        }

        if fileSize < lastFileOffset {
            lastFileOffset = 0
            partialLineBuffer = ""
        }
        guard fileSize > lastFileOffset,
              let handle = try? FileHandle(forReadingFrom: logURL) else {
            return
        }
        defer { try? handle.close() }

        if lastFileOffset == 0 && fileSize > 65_536 {
            lastFileOffset = fileSize - 65_536
        }

        do {
            try handle.seek(toOffset: lastFileOffset)
            let chunk = try handle.readToEnd() ?? Data()
            lastFileOffset += UInt64(chunk.count)
            guard !chunk.isEmpty, let chunkStr = String(data: chunk, encoding: .utf8) else { return }

            let combined = partialLineBuffer + chunkStr
            var lines = combined.components(separatedBy: "\n")
            if !combined.hasSuffix("\n") {
                partialLineBuffer = lines.popLast() ?? ""
            } else {
                partialLineBuffer = ""
            }

            var parsedBatch: [CapturedXrayFlowItem] = []
            for raw in lines {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, let parsed = Self.parseAccessLogLine(trimmed) else { continue }
                if parsed.outboundTag == "metricsOut" || parsed.inboundTag == "metricsOut" { continue }
                if parsed.targetHost == "127.0.0.1" && parsed.inboundTag.isEmpty { continue }
                parsedBatch.append(parsed)
                switch parsed.disposition {
                case .proxy: proxyHitCount += 1
                case .direct: directHitCount += 1
                case .block: blockHitCount += 1
                case .dns, .other: break
                }
            }

            if !parsedBatch.isEmpty {
                totalCapturedCount += parsedBatch.count
                items.insert(contentsOf: parsedBatch.reversed(), at: 0)
                if items.count > 400 {
                    items.removeLast(items.count - 400)
                }
            }
        } catch {
            return
        }
    }

    public static func parseAccessLogLine(_ line: String) -> CapturedXrayFlowItem? {
        let tokens = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard tokens.count >= 4 else { return nil }

        let timeToken: String = {
            if tokens.count >= 2 && tokens[0].contains("/") && tokens[1].contains(":") {
                return String(tokens[1].prefix(12))
            }
            return String(tokens[0].prefix(12))
        }()

        var clientAddr = "127.0.0.1"
        if let fromIdx = tokens.firstIndex(of: "from"), fromIdx + 1 < tokens.count {
            var rawClient = tokens[fromIdx + 1]
            if rawClient.lowercased().hasPrefix("tcp:") || rawClient.lowercased().hasPrefix("udp:") {
                rawClient = String(rawClient.dropFirst(4))
            }
            clientAddr = rawClient
        }

        let accepted: Bool
        let targetRaw: String
        if let accIdx = tokens.firstIndex(of: "accepted"), accIdx + 1 < tokens.count {
            accepted = true
            targetRaw = tokens[accIdx + 1]
        } else if let rejIdx = tokens.firstIndex(of: "rejected"), rejIdx + 1 < tokens.count {
            accepted = false
            targetRaw = tokens[rejIdx + 1]
        } else {
            return nil
        }

        var transport = "TCP"
        var endpoint = targetRaw
        if endpoint.lowercased().hasPrefix("tcp:") {
            transport = "TCP"
            endpoint = String(endpoint.dropFirst(4))
        } else if endpoint.lowercased().hasPrefix("udp:") {
            transport = "UDP"
            endpoint = String(endpoint.dropFirst(4))
        }
        while endpoint.hasPrefix("/") {
            endpoint.removeFirst()
        }

        var host = endpoint
        var port = 0
        if endpoint.hasPrefix("["),
           let closeBracket = endpoint.firstIndex(of: "]") {
            host = String(endpoint[endpoint.index(after: endpoint.startIndex)..<closeBracket])
            let remainder = endpoint[endpoint.index(after: closeBracket)...]
            if remainder.hasPrefix(":"), let parsedPort = Int(remainder.dropFirst()) {
                port = parsedPort
            }
        } else if let colon = endpoint.lastIndex(of: ":"),
                  let parsedPort = Int(endpoint[endpoint.index(after: colon)...]) {
            host = String(endpoint[..<colon])
            port = parsedPort
        }

        var inbound = ""
        var outbound = accepted ? "proxy" : "block"
        if let openBracket = line.lastIndex(of: "["),
           let closeBracket = line.lastIndex(of: "]"),
           openBracket < closeBracket {
            let inside = String(line[line.index(after: openBracket)..<closeBracket])
            let parts: [String]
            if inside.contains(">>") {
                parts = inside.components(separatedBy: ">>")
            } else if inside.contains("->") {
                parts = inside.components(separatedBy: "->")
            } else {
                parts = [inside]
            }
            if parts.count >= 2 {
                inbound = parts[0].trimmingCharacters(in: .whitespaces)
                outbound = parts.last?.trimmingCharacters(in: .whitespaces) ?? outbound
            } else {
                outbound = inside.trimmingCharacters(in: .whitespaces)
            }
        }

        let lowerOut = outbound.lowercased()
        let disposition: CapturedXrayFlowItem.RouteDisposition
        if !accepted || lowerOut.contains("block") {
            disposition = .block
        } else if lowerOut.contains("direct") {
            disposition = .direct
        } else if lowerOut.contains("dns") {
            disposition = .dns
        } else if lowerOut.contains("proxy") || lowerOut.hasPrefix("lb-") {
            disposition = .proxy
        } else {
            disposition = .other
        }

        return CapturedXrayFlowItem(
            id: UUID(),
            timestampText: timeToken,
            clientAddress: clientAddr,
            accepted: accepted,
            transportProto: transport,
            targetHost: host,
            targetPort: port,
            inboundTag: inbound,
            outboundTag: outbound,
            disposition: disposition,
            rawLine: line
        )
    }
}

// MARK: - 2. Built-In HTTP / HTTPS CONNECT Deep Packet Capture Proxy (`127.0.0.1:<capturePort>`)

private final class AtomicUpstreamPortBox: @unchecked Sendable {
    private let lock = NSLock()
    private var port: Int?

    init(_ initial: Int?) {
        self.port = initial
    }

    func get() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return port
    }

    func set(_ newPort: Int?) {
        lock.lock()
        port = newPort
        lock.unlock()
    }
}

public struct CapturedHTTPPacketRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public var method: String
    public var host: String
    public var port: Int
    public var urlOrPath: String
    public var httpVersion: String
    public var statusCode: Int?
    public var statusReason: String
    public var latencyMs: Int?
    public var uploadBytes: Int64
    public var downloadBytes: Int64
    public var upstreamLabel: String
    public var requestHeaders: [(String, String)]
    public var responseHeaders: [(String, String)]
    public var responseBodyPreview: String
    public var isCompleted: Bool

    public static func == (lhs: CapturedHTTPPacketRecord, rhs: CapturedHTTPPacketRecord) -> Bool {
        lhs.id == rhs.id
            && lhs.statusCode == rhs.statusCode
            && lhs.latencyMs == rhs.latencyMs
            && lhs.uploadBytes == rhs.uploadBytes
            && lhs.downloadBytes == rhs.downloadBytes
            && lhs.isCompleted == rhs.isCompleted
    }

    public var isHTTPSConnect: Bool {
        method.uppercased() == "CONNECT"
    }

    public var formattedTime: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f.string(from: startedAt)
    }

    public var curlCommand: String {
        if isHTTPSConnect {
            return "curl -I https://\(host)\(port == 443 ? "" : ":\(port)")/"
        }
        let fullURL = urlOrPath.lowercased().hasPrefix("http")
            ? urlOrPath
            : "http://\(host)\(port == 80 ? "" : ":\(port)")\(urlOrPath.hasPrefix("/") ? urlOrPath : "/\(urlOrPath)")"
        var parts = ["curl -i -X \(method)"]
        for (k, v) in requestHeaders where k.lowercased() != "proxy-connection" && k.lowercased() != "connection" {
            let escaped = v.replacingOccurrences(of: "'", with: "'\\''")
            parts.append("-H '\(k): \(escaped)'")
        }
        parts.append("'\(fullURL)'")
        return parts.joined(separator: " \\\n  ")
    }
}

@Observable
@MainActor
public final class MacPacketCaptureProxyService {
    public static let shared = MacPacketCaptureProxyService()

    public var isRunning: Bool = false
    public var listeningPort: Int = 10888
    public var hijackingSystemProxy: Bool = false
    public var records: [CapturedHTTPPacketRecord] = []
    public var lastError: String?

    private var serverFD: Int32 = -1
    private var acceptQueue: DispatchQueue?
    private let upstreamPortBox = AtomicUpstreamPortBox(nil)
    private var previousSocksPortBeforeHijack: Int?
    private var previousHttpPortBeforeHijack: Int?
    private var restoreSystemProxyOnStop: Bool = false

    private init() {}

    public func syncUpstreamXrayHttpPort(_ port: Int?) {
        upstreamPortBox.set(port)
    }

    public func start(
        port: Int,
        upstreamXrayHttpPort: Int?,
        hijackSystemProxy: Bool,
        wasSystemProxyActive: Bool,
        normalSocksPort: Int,
        normalHttpPort: Int,
        bypassDomains: [String]
    ) {
        stop(restoreNormalProxy: false)
        lastError = nil
        upstreamPortBox.set(upstreamXrayHttpPort)

        let fd = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else {
            lastError = tr("无法创建本地抓包监听套接字")
            return
        }

        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sPtr in
                Darwin.bind(fd, sPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(fd, 128) == 0 else {
            Darwin.close(fd)
            lastError = trFormat("抓包端口 %d 已被占用，请在内核调优中更换抓包端口。", port)
            return
        }

        self.serverFD = fd
        self.listeningPort = port
        self.isRunning = true

        if hijackSystemProxy {
            #if os(macOS)
            self.hijackingSystemProxy = true
            self.restoreSystemProxyOnStop = wasSystemProxyActive
            self.previousSocksPortBeforeHijack = normalSocksPort
            self.previousHttpPortBeforeHijack = normalHttpPort
            MacSystemProxyManager.applySystemProxy(
                socksPort: wasSystemProxyActive ? normalSocksPort : 0,
                httpPort: port,
                customBypassDomains: bypassDomains
            )
            #else
            self.hijackingSystemProxy = false
            self.restoreSystemProxyOnStop = false
            #endif
        } else {
            self.hijackingSystemProxy = false
            self.restoreSystemProxyOnStop = false
        }

        let listenFD = fd
        let portBox = self.upstreamPortBox
        let queue = DispatchQueue(label: "com.superray.mac.packetcapture.accept", qos: .utility, attributes: .concurrent)
        self.acceptQueue = queue

        queue.async { [weak self] in
            while true {
                var clientAddr = sockaddr_in()
                var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sPtr in
                        Darwin.accept(listenFD, sPtr, &addrLen)
                    }
                }
                if clientFD < 0 {
                    break
                }
                var noSig: Int32 = 1
                setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &noSig, socklen_t(MemoryLayout<Int32>.size))
                queue.async {
                    Self.handleCapturedClientConnection(
                        clientFD: clientFD,
                        upstreamXrayHttpPort: portBox.get(),
                        service: self
                    )
                }
            }
        }
    }

    public func stop(restoreNormalProxy: Bool = true, bypassDomains: [String] = []) {
        if serverFD >= 0 {
            let fd = serverFD
            serverFD = -1
            Darwin.shutdown(fd, SHUT_RDWR)
            Darwin.close(fd)
        }
        isRunning = false

        if hijackingSystemProxy && restoreNormalProxy {
            #if os(macOS)
            if restoreSystemProxyOnStop,
               let sPort = previousSocksPortBeforeHijack,
               let hPort = previousHttpPortBeforeHijack {
                MacSystemProxyManager.applySystemProxy(
                    socksPort: sPort,
                    httpPort: hPort,
                    customBypassDomains: bypassDomains
                )
            } else {
                MacSystemProxyManager.clearSystemProxy()
            }
            #endif
        }
        hijackingSystemProxy = false
    }

    public func clearRecords() {
        records.removeAll()
    }

    public func exportRecordsAsJSON() -> String {
        let arr: [[String: Any]] = records.map { r in
            [
                "time": r.formattedTime,
                "method": r.method,
                "host": r.host,
                "port": r.port,
                "target": r.urlOrPath,
                "status": r.statusCode ?? 0,
                "latencyMs": r.latencyMs ?? 0,
                "uploadBytes": r.uploadBytes,
                "downloadBytes": r.downloadBytes,
                "upstream": r.upstreamLabel,
                "requestHeaders": Dictionary(uniqueKeysWithValues: r.requestHeaders.enumerated().map { ("\($0.offset)_\($0.element.0)", $0.element.1) }),
                "curl": r.curlCommand,
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: arr, options: [.prettyPrinted, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return text
    }

    fileprivate func insertRecord(_ rec: CapturedHTTPPacketRecord) {
        records.insert(rec, at: 0)
        if records.count > 300 {
            records.removeLast(records.count - 300)
        }
    }

    fileprivate func updateRecordProgress(
        id: UUID,
        statusCode: Int?,
        statusReason: String?,
        latencyMs: Int?,
        responseHeaders: [(String, String)]?,
        bodyPreview: String?,
        upBytes: Int64,
        downBytes: Int64,
        completed: Bool
    ) {
        guard let idx = records.firstIndex(where: { $0.id == id }) else { return }
        if let statusCode { records[idx].statusCode = statusCode }
        if let statusReason { records[idx].statusReason = statusReason }
        if let latencyMs { records[idx].latencyMs = latencyMs }
        if let responseHeaders, !responseHeaders.isEmpty {
            records[idx].responseHeaders = responseHeaders
        }
        if let bodyPreview, !bodyPreview.isEmpty && records[idx].responseBodyPreview.isEmpty {
            records[idx].responseBodyPreview = bodyPreview
        }
        records[idx].uploadBytes = upBytes
        records[idx].downloadBytes = downBytes
        if completed {
            records[idx].isCompleted = true
        }
    }

    nonisolated private static func handleCapturedClientConnection(
        clientFD: Int32,
        upstreamXrayHttpPort: Int?,
        service: MacPacketCaptureProxyService?
    ) {
        defer { Darwin.close(clientFD) }
        let startTime = CFAbsoluteTimeGetCurrent()

        var reqData = Data()
        var buf = [UInt8](repeating: 0, count: 8192)
        let headerDelimiter = Data([13, 10, 13, 10])

        while reqData.count < 32_768 {
            let n = Darwin.recv(clientFD, &buf, buf.count, 0)
            if n <= 0 { return }
            reqData.append(buf, count: n)
            if reqData.range(of: headerDelimiter) != nil {
                break
            }
        }

        guard let delimRange = reqData.range(of: headerDelimiter),
              let headerText = String(data: reqData[..<delimRange.lowerBound], encoding: .utf8) else {
            return
        }

        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return }
        let reqParts = requestLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
        guard reqParts.count >= 2 else { return }

        let method = reqParts[0].uppercased()
        let rawTarget = reqParts[1]
        let httpVer = reqParts.count >= 3 ? reqParts[2] : "HTTP/1.1"

        var parsedHeaders: [(String, String)] = []
        var hostHeader = ""
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                parsedHeaders.append((k, v))
                if k.lowercased() == "host" {
                    hostHeader = v
                }
            }
        }

        var targetHost = ""
        var targetPort = method == "CONNECT" ? 443 : 80
        if method == "CONNECT" {
            let hp = rawTarget.split(separator: ":", maxSplits: 1).map(String.init)
            targetHost = hp.first ?? hostHeader
            if hp.count == 2, let p = Int(hp[1]) { targetPort = p }
        } else if let url = URL(string: rawTarget), let h = url.host {
            targetHost = h
            targetPort = url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
        } else if !hostHeader.isEmpty {
            let hp = hostHeader.split(separator: ":", maxSplits: 1).map(String.init)
            targetHost = hp[0]
            if hp.count == 2, let p = Int(hp[1]) { targetPort = p }
        }

        guard !targetHost.isEmpty else { return }

        let recordID = UUID()
        let upstreamDesc = (upstreamXrayHttpPort != nil)
            ? "Xray 127.0.0.1:\(upstreamXrayHttpPort!)"
            : "Direct \(targetHost):\(targetPort)"

        let initialRecord = CapturedHTTPPacketRecord(
            id: recordID,
            startedAt: Date(),
            method: method,
            host: targetHost,
            port: targetPort,
            urlOrPath: rawTarget,
            httpVersion: httpVer,
            statusCode: nil,
            statusReason: tr("连接中…"),
            latencyMs: nil,
            uploadBytes: Int64(reqData.count),
            downloadBytes: 0,
            upstreamLabel: upstreamDesc,
            requestHeaders: parsedHeaders,
            responseHeaders: [],
            responseBodyPreview: "",
            isCompleted: false
        )
        Task { @MainActor in
            service?.insertRecord(initialRecord)
        }

        let upHost = upstreamXrayHttpPort != nil ? "127.0.0.1" : targetHost
        let upPort = upstreamXrayHttpPort ?? targetPort

        guard let upFD = connectTCPSocket(host: upHost, port: upPort, timeoutSec: 8) else {
            let failMs = max(1, Int((CFAbsoluteTimeGetCurrent() - startTime) * 1000.0))
            Task { @MainActor in
                service?.updateRecordProgress(
                    id: recordID,
                    statusCode: 502,
                    statusReason: "Bad Gateway",
                    latencyMs: failMs,
                    responseHeaders: [],
                    bodyPreview: nil,
                    upBytes: Int64(reqData.count),
                    downBytes: 0,
                    completed: true
                )
            }
            return
        }
        defer { Darwin.close(upFD) }

        var totalUp = Int64(reqData.count)
        var totalDown: Int64 = 0
        var firstByteMs: Int?
        var parsedStatusCode: Int?
        var parsedReason: String?
        var parsedRespHeaders: [(String, String)] = []
        var parsedBodyPreview: String?

        if upstreamXrayHttpPort != nil {
            guard writeAll(fd: upFD, data: reqData) else { return }
            var respBuf = [UInt8](repeating: 0, count: 16384)
            let rn = Darwin.recv(upFD, &respBuf, respBuf.count, 0)
            if rn > 0 {
                firstByteMs = max(1, Int((CFAbsoluteTimeGetCurrent() - startTime) * 1000.0))
                let firstChunk = Data(bytes: respBuf, count: rn)
                totalDown += Int64(rn)
                let parsedResp = parseHTTPResponseHeaderAndPreview(from: firstChunk, extractBody: method != "CONNECT")
                parsedStatusCode = parsedResp.code
                parsedReason = parsedResp.reason
                parsedRespHeaders = parsedResp.headers
                parsedBodyPreview = parsedResp.bodySnippet
                _ = writeAll(fd: clientFD, data: firstChunk)
            }
        } else if method == "CONNECT" {
            firstByteMs = max(1, Int((CFAbsoluteTimeGetCurrent() - startTime) * 1000.0))
            let established = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
            parsedStatusCode = 200
            parsedReason = "Connection Established (TLS Tunnel)"
            guard writeAll(fd: clientFD, data: established) else { return }
        } else {
            let outboundReqData = rewriteProxyHTTPToOriginData(
                original: reqData,
                delimRange: delimRange,
                method: method,
                rawTarget: rawTarget,
                httpVer: httpVer,
                lines: lines
            )
            guard writeAll(fd: upFD, data: outboundReqData) else { return }
            var respBuf = [UInt8](repeating: 0, count: 16384)
            let rn = Darwin.recv(upFD, &respBuf, respBuf.count, 0)
            if rn > 0 {
                firstByteMs = max(1, Int((CFAbsoluteTimeGetCurrent() - startTime) * 1000.0))
                let firstChunk = Data(bytes: respBuf, count: rn)
                totalDown += Int64(rn)
                let parsedResp = parseHTTPResponseHeaderAndPreview(from: firstChunk, extractBody: true)
                parsedStatusCode = parsedResp.code
                parsedReason = parsedResp.reason
                parsedRespHeaders = parsedResp.headers
                parsedBodyPreview = parsedResp.bodySnippet
                _ = writeAll(fd: clientFD, data: firstChunk)
            }
        }

        // Immediately publish status code, TTFB latency & headers so Keep-Alive / TLS streams display instantly!
        let immediateStatus = parsedStatusCode ?? 200
        let immediateReason = parsedReason ?? "OK"
        let immediateMs = firstByteMs
        let immediateHeaders = parsedRespHeaders
        let immediateBody = parsedBodyPreview
        let snapUp = totalUp
        let snapDown = totalDown
        Task { @MainActor in
            service?.updateRecordProgress(
                id: recordID,
                statusCode: immediateStatus,
                statusReason: immediateReason,
                latencyMs: immediateMs,
                responseHeaders: immediateHeaders,
                bodyPreview: immediateBody,
                upBytes: snapUp,
                downBytes: snapDown,
                completed: false
            )
        }

        let relayTotals = relayBidirectional(
            clientFD: clientFD,
            upstreamFD: upFD,
            baseUp: totalUp,
            baseDown: totalDown
        ) { liveUp, liveDown in
            Task { @MainActor in
                service?.updateRecordProgress(
                    id: recordID,
                    statusCode: nil,
                    statusReason: nil,
                    latencyMs: nil,
                    responseHeaders: nil,
                    bodyPreview: nil,
                    upBytes: liveUp,
                    downBytes: liveDown,
                    completed: false
                )
            }
        }

        totalUp += relayTotals.up
        totalDown += relayTotals.down
        let finalMs = firstByteMs ?? max(1, Int((CFAbsoluteTimeGetCurrent() - startTime) * 1000.0))
        let endUp = totalUp
        let endDown = totalDown

        Task { @MainActor in
            service?.updateRecordProgress(
                id: recordID,
                statusCode: immediateStatus,
                statusReason: immediateReason,
                latencyMs: finalMs,
                responseHeaders: immediateHeaders,
                bodyPreview: immediateBody,
                upBytes: endUp,
                downBytes: endDown,
                completed: true
            )
        }
    }

    nonisolated private static func parseHTTPResponseHeaderAndPreview(
        from chunk: Data,
        extractBody: Bool
    ) -> (code: Int?, reason: String?, headers: [(String, String)], bodySnippet: String?) {
        let delim = Data([13, 10, 13, 10])
        let headerRange = chunk.range(of: delim)
        let slice = headerRange.map { chunk[..<$0.lowerBound] } ?? chunk.prefix(2048)
        guard let text = String(data: slice, encoding: .utf8) ?? String(data: slice, encoding: .isoLatin1) else {
            return (nil, nil, [], nil)
        }
        let lines = text.components(separatedBy: "\r\n")
        guard let statusLine = lines.first, statusLine.uppercased().hasPrefix("HTTP/") else {
            return (nil, nil, [], nil)
        }
        let parts = statusLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
        let code = parts.count >= 2 ? Int(parts[1]) : nil
        let reason = parts.count >= 3 ? parts[2] : nil
        var hdrs: [(String, String)] = []
        for l in lines.dropFirst() {
            if let colon = l.firstIndex(of: ":") {
                let k = String(l[..<colon]).trimmingCharacters(in: .whitespaces)
                let v = String(l[l.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                hdrs.append((k, v))
            }
        }
        var snippet: String? = nil
        if extractBody, let hr = headerRange, hr.upperBound < chunk.endIndex {
            let bodySlice = chunk[hr.upperBound...].prefix(4096)
            if let utf8 = String(data: bodySlice, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !utf8.isEmpty {
                snippet = utf8
            }
        }
        return (code, reason, hdrs, snippet)
    }

    nonisolated private static func rewriteProxyHTTPToOriginData(
        original: Data,
        delimRange: Range<Data.Index>,
        method: String,
        rawTarget: String,
        httpVer: String,
        lines: [String]
    ) -> Data {
        var relPath = rawTarget
        if let u = URL(string: rawTarget), u.host != nil {
            let p = u.path.isEmpty ? "/" : u.path
            relPath = u.query.map { "\(p)?\($0)" } ?? p
        }
        var outLines = ["\(method) \(relPath) \(httpVer)"]
        for line in lines.dropFirst() {
            if line.lowercased().hasPrefix("proxy-connection:") { continue }
            outLines.append(line)
        }
        var rebuilt = Data((outLines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        if delimRange.upperBound < original.endIndex {
            rebuilt.append(original[delimRange.upperBound...])
        }
        return rebuilt
    }

    nonisolated private static func connectTCPSocket(host: String, port: Int, timeoutSec: Int) -> Int32? {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP

        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, "\(port)", &hints, &res) == 0, let first = res else {
            return nil
        }
        defer { freeaddrinfo(first) }

        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let info = cursor {
            let fd = Darwin.socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
            if fd >= 0 {
                var noSig: Int32 = 1
                setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSig, socklen_t(MemoryLayout<Int32>.size))
                let flags = fcntl(fd, F_GETFL, 0)
                _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

                let rc = Darwin.connect(fd, info.pointee.ai_addr, info.pointee.ai_addrlen)
                if rc == 0 {
                    _ = fcntl(fd, F_SETFL, flags)
                    return fd
                } else if errno == EINPROGRESS {
                    var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                    let polled = Darwin.poll(&pfd, 1, Int32(timeoutSec * 1000))
                    if polled > 0 {
                        var soErr: Int32 = 0
                        var len = socklen_t(MemoryLayout<Int32>.size)
                        getsockopt(fd, SOL_SOCKET, SO_ERROR, &soErr, &len)
                        if soErr == 0 {
                            _ = fcntl(fd, F_SETFL, flags)
                            return fd
                        }
                    }
                }
                Darwin.close(fd)
            }
            cursor = info.pointee.ai_next
        }
        return nil
    }

    nonisolated private static func writeAll(fd: Int32, data: Data) -> Bool {
        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return true }
            var sent = 0
            while sent < data.count {
                let n = Darwin.send(fd, base.advanced(by: sent), data.count - sent, 0)
                if n <= 0 { return false }
                sent += n
            }
            return true
        }
    }

    nonisolated private static func relayBidirectional(
        clientFD: Int32,
        upstreamFD: Int32,
        baseUp: Int64,
        baseDown: Int64,
        onProgress: (Int64, Int64) -> Void
    ) -> (up: Int64, down: Int64) {
        var upTotal: Int64 = 0
        var downTotal: Int64 = 0
        var buf = [UInt8](repeating: 0, count: 16384)
        var fds = [
            pollfd(fd: clientFD, events: Int16(POLLIN), revents: 0),
            pollfd(fd: upstreamFD, events: Int16(POLLIN), revents: 0),
        ]
        var lastEmit = CFAbsoluteTimeGetCurrent()

        while true {
            fds[0].revents = 0
            fds[1].revents = 0
            let rc = Darwin.poll(&fds, 2, 15_000)
            if rc <= 0 { break }

            if (fds[0].revents & Int16(POLLIN | POLLHUP | POLLERR)) != 0 {
                let n = Darwin.recv(clientFD, &buf, buf.count, 0)
                if n <= 0 { break }
                upTotal += Int64(n)
                if !writeBuffer(fd: upstreamFD, buf: &buf, count: n) { break }
            }
            if (fds[1].revents & Int16(POLLIN | POLLHUP | POLLERR)) != 0 {
                let n = Darwin.recv(upstreamFD, &buf, buf.count, 0)
                if n <= 0 { break }
                downTotal += Int64(n)
                if !writeBuffer(fd: clientFD, buf: &buf, count: n) { break }
            }

            let now = CFAbsoluteTimeGetCurrent()
            if now - lastEmit >= 0.40 {
                lastEmit = now
                onProgress(baseUp + upTotal, baseDown + downTotal)
            }
        }
        return (upTotal, downTotal)
    }

    nonisolated private static func writeBuffer(fd: Int32, buf: inout [UInt8], count: Int) -> Bool {
        var offset = 0
        while offset < count {
            let n = buf.withUnsafeBytes { ptr in
                Darwin.send(fd, ptr.baseAddress!.advanced(by: offset), count - offset, 0)
            }
            if n <= 0 { return false }
            offset += n
        }
        return true
    }
}

// MARK: - 3. HTTP / Proxy Transaction & Bandwidth Benchmark Profiler

public struct MacHTTPProbeReport: Identifiable, Sendable {
    public let id = UUID()
    public let isProxyPath: Bool
    public let pathLabel: String
    public let statusCode: Int?
    public let protocolName: String
    public let remoteEndpoint: String
    public let serverHeaderSummary: String
    public let dnsMs: Int?
    public let tcpConnectMs: Int?
    public let tlsHandshakeMs: Int?
    public let ttfbMs: Int?
    public let totalMs: Int
    public let downloadedBytes: Int64
    public let throughputMbps: Double?
    public let headers: [(String, String)]
    public let bodySnippet: String
    public let errorText: String?
}

private final class URLMetricsCollectorDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    var metrics: URLSessionTaskMetrics?
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        self.metrics = metrics
    }
}

public enum MacHTTPBenchmarkInspector {
    public static func runProbe(
        urlString: String,
        useProxy: Bool,
        isTunnelConnected: Bool,
        usesKernelUtun: Bool,
        localHttpProxyPort: Int?,
        timeoutSec: TimeInterval = 14
    ) async -> MacHTTPProbeReport {
        let label = useProxy ? tr("代理隧道路径") : tr("物理直连路径")
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return MacHTTPProbeReport(
                isProxyPath: useProxy, pathLabel: label, statusCode: nil, protocolName: "—",
                remoteEndpoint: "—", serverHeaderSummary: "—",
                dnsMs: nil, tcpConnectMs: nil, tlsHandshakeMs: nil, ttfbMs: nil, totalMs: 0,
                downloadedBytes: 0, throughputMbps: nil, headers: [], bodySnippet: "",
                errorText: tr("请输入合法的 HTTP / HTTPS URL")
            )
        }

        if useProxy && !isTunnelConnected {
            return MacHTTPProbeReport(
                isProxyPath: true, pathLabel: label, statusCode: nil, protocolName: "—",
                remoteEndpoint: "—", serverHeaderSummary: "—",
                dnsMs: nil, tcpConnectMs: nil, tlsHandshakeMs: nil, ttfbMs: nil, totalMs: 0,
                downloadedBytes: 0, throughputMbps: nil, headers: [], bodySnippet: "",
                errorText: tr("当前未开启代理连接，请先开启节点连接后再测试代理隧道吞吐。")
            )
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.timeoutIntervalForRequest = timeoutSec
        cfg.timeoutIntervalForResource = max(timeoutSec, 28)

        if useProxy {
            if !usesKernelUtun, let hPort = localHttpProxyPort, hPort > 0 {
                cfg.connectionProxyDictionary = [
                    "HTTPEnable": 1,
                    "HTTPProxy": "127.0.0.1",
                    "HTTPPort": hPort,
                    "HTTPSEnable": 1,
                    "HTTPSProxy": "127.0.0.1",
                    "HTTPSPort": hPort,
                ]
            }
        } else {
            // Explicitly bypass macOS system proxy for pure physical direct comparison!
            cfg.connectionProxyDictionary = [:]
        }

        let collector = URLMetricsCollectorDelegate()
        let session = URLSession(configuration: cfg, delegate: collector, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        var req = URLRequest(url: url)
        req.setValue("SuperRay-MacPro-Diagnostic/1.0", forHTTPHeaderField: "User-Agent")

        let wallStart = CFAbsoluteTimeGetCurrent()
        do {
            let (data, resp) = try await session.data(for: req)
            let totalSec = max(0.001, CFAbsoluteTimeGetCurrent() - wallStart)
            let totalMs = max(1, Int(totalSec * 1000.0))
            let http = resp as? HTTPURLResponse

            let tx = collector.metrics?.transactionMetrics.last
            func msBetween(_ a: Date?, _ b: Date?) -> Int? {
                guard let a, let b else { return nil }
                let d = b.timeIntervalSince(a) * 1000.0
                return d >= 0 ? Int(round(d)) : nil
            }

            let dnsMs = msBetween(tx?.domainLookupStartDate, tx?.domainLookupEndDate)
            let tcpEnd = tx?.secureConnectionStartDate ?? tx?.connectEndDate
            let tcpMs = msBetween(tx?.connectStartDate, tcpEnd)
            let tlsMs = msBetween(tx?.secureConnectionStartDate, tx?.secureConnectionEndDate)
            let ttfbMs = msBetween(tx?.requestStartDate, tx?.responseStartDate)
            let proto = tx?.networkProtocolName ?? "http/1.1"
            let remote = [tx?.remoteAddress, tx?.remotePort.map(String.init)].compactMap { $0 }.joined(separator: ":")

            var hdrs: [(String, String)] = []
            var serverTag = ""
            var cfRay = ""
            if let fields = http?.allHeaderFields {
                for (k, v) in fields {
                    let ks = "\(k)"
                    let vs = "\(v)"
                    hdrs.append((ks, vs))
                    if ks.lowercased() == "server" { serverTag = vs }
                    if ks.lowercased() == "cf-ray" { cfRay = vs }
                }
                hdrs.sort { $0.0.lowercased() < $1.0.lowercased() }
            }
            let serverSummary = [serverTag, cfRay.isEmpty ? "" : "CF-Ray \(cfRay)"]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")

            let mbps: Double? = data.count >= 16_384
                ? (Double(data.count) * 8.0 / 1_000_000.0) / totalSec
                : nil

            let snippet = String(data: data.prefix(800), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            return MacHTTPProbeReport(
                isProxyPath: useProxy,
                pathLabel: label,
                statusCode: http?.statusCode,
                protocolName: proto.uppercased(),
                remoteEndpoint: remote.isEmpty ? (url.host ?? "—") : remote,
                serverHeaderSummary: serverSummary.isEmpty ? (url.host ?? "—") : serverSummary,
                dnsMs: dnsMs,
                tcpConnectMs: tcpMs,
                tlsHandshakeMs: tlsMs,
                ttfbMs: ttfbMs,
                totalMs: totalMs,
                downloadedBytes: Int64(data.count),
                throughputMbps: mbps,
                headers: hdrs,
                bodySnippet: snippet,
                errorText: nil
            )
        } catch {
            let totalMs = max(1, Int((CFAbsoluteTimeGetCurrent() - wallStart) * 1000.0))
            return MacHTTPProbeReport(
                isProxyPath: useProxy, pathLabel: label, statusCode: nil, protocolName: "—",
                remoteEndpoint: "—", serverHeaderSummary: "—",
                dnsMs: nil, tcpConnectMs: nil, tlsHandshakeMs: nil, ttfbMs: nil, totalMs: totalMs,
                downloadedBytes: 0, throughputMbps: nil, headers: [], bodySnippet: "",
                errorText: error.localizedDescription
            )
        }
    }
}

// MARK: - 4. Multi-Resolver DNS Comparison (A / AAAA / CNAME) & Poisoning Verdict

public enum MacDNSRecordQueryType: String, CaseIterable, Identifiable, Sendable {
    case a = "A"
    case aaaa = "AAAA"
    case cname = "CNAME"

    public var id: String { rawValue }

    public var wireCode: UInt16 {
        switch self {
        case .a: return 1
        case .aaaa: return 28
        case .cname: return 5
        }
    }
}

public struct MacDNSResolverResult: Identifiable, Sendable {
    public let id = UUID()
    public let resolverName: String
    public let protocolBadge: String
    public let latencyMs: Int
    public let records: [String]
    public let suspectedPoisoned: Bool
    public let errorText: String?
}

public enum MacMultiDNSInspector {
    private static let knownSinkholePrefixes: [String] = [
        "0.0.0.0", "127.0.0.", "198.18.", "198.19.", "::",
    ]

    public static func inspectDomain(
        _ rawDomain: String,
        recordType: MacDNSRecordQueryType = .a,
        localHttpProxyPort: Int?
    ) async -> [MacDNSResolverResult] {
        let domain = cleanHostname(rawDomain)
        guard !domain.isEmpty else { return [] }

        async let sysRes = querySystemGetAddrInfo(domain: domain, recordType: recordType)
        async let udpAliRes = queryRawUDPDNS(domain: domain, recordType: recordType, serverIP: "223.5.5.5", label: "阿里公共 DNS (223.5.5.5)")
        async let udpTencentRes = queryRawUDPDNS(domain: domain, recordType: recordType, serverIP: "119.29.29.29", label: "腾讯 DNSPod (119.29.29.29)")
        async let cfDohRes = queryDoHJSON(
            domain: domain,
            recordType: recordType,
            endpoint: "https://cloudflare-dns.com/dns-query",
            label: "Cloudflare DoH (1.1.1.1)",
            proxyHttpPort: localHttpProxyPort
        )
        async let googleDohRes = queryDoHJSON(
            domain: domain,
            recordType: recordType,
            endpoint: "https://dns.google/resolve",
            label: "Google DoH (8.8.8.8)",
            proxyHttpPort: localHttpProxyPort
        )

        return await [sysRes, udpAliRes, udpTencentRes, cfDohRes, googleDohRes]
    }

    public static func evaluateConsistencySummary(_ results: [MacDNSResolverResult]) -> (title: String, isWarning: Bool) {
        guard !results.isEmpty else { return ("", false) }
        if results.contains(where: \.suspectedPoisoned) {
            return (tr("检测到保留网段 / FakeIP 或空洞地址，当前域名存在虚拟映射或抢答污染特征"), true)
        }
        let nonEmptySets = results.map { Set($0.records) }.filter { !$0.isEmpty }
        guard nonEmptySets.count >= 2 else {
            return (tr("部分解析源超时或无记录，建议开启代理后对比加密 DoH 解析结果"), true)
        }
        let first = nonEmptySets[0]
        if nonEmptySets.allSatisfy({ !$0.isDisjoint(with: first) }) {
            return (tr("多源解析记录高度一致，未发现 DNS 劫持或污染异常"), false)
        }
        return (tr("国内外解析源返回不同边缘节点 IP（常见于全球 Anycast / CDN 智能就近调度）"), false)
    }

    public static func cleanHostname(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let u = URL(string: s), let h = u.host {
            s = h
        } else if let slash = s.firstIndex(of: "/") {
            s = String(s[..<slash])
        }
        if !s.hasPrefix("["), let colon = s.firstIndex(of: ":") {
            s = String(s[..<colon])
        }
        return s.lowercased()
    }

    private static func isSuspectedBogonOrFakeIP(_ ip: String) -> Bool {
        if ip == "::" || ip == "::1" { return true }
        return knownSinkholePrefixes.filter { $0 != "::" }.contains { ip.hasPrefix($0) }
    }

    private static func querySystemGetAddrInfo(
        domain: String,
        recordType: MacDNSRecordQueryType
    ) async -> MacDNSResolverResult {
        if recordType == .cname {
            return MacDNSResolverResult(
                resolverName: tr("系统默认 DNS"),
                protocolBadge: "System",
                latencyMs: 0,
                records: [],
                suspectedPoisoned: false,
                errorText: tr("系统 getaddrinfo 直接解析终端 IP（请参考下方 UDP/DoH 的 CNAME 链）")
            )
        }
        return await Task.detached(priority: .userInitiated) {
            let t0 = CFAbsoluteTimeGetCurrent()
            var hints = addrinfo()
            hints.ai_family = recordType == .a ? AF_INET : AF_INET6
            hints.ai_socktype = SOCK_STREAM
            var res: UnsafeMutablePointer<addrinfo>?
            let rc = getaddrinfo(domain, nil, &hints, &res)
            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000.0))
            guard rc == 0, let first = res else {
                let err = String(cString: gai_strerror(rc))
                return MacDNSResolverResult(
                    resolverName: tr("系统默认 DNS"),
                    protocolBadge: "System",
                    latencyMs: ms,
                    records: [],
                    suspectedPoisoned: false,
                    errorText: err
                )
            }
            defer { freeaddrinfo(first) }

            var ips: [String] = []
            var seen = Set<String>()
            var cur: UnsafeMutablePointer<addrinfo>? = first
            while let node = cur {
                var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(
                    node.pointee.ai_addr,
                    node.pointee.ai_addrlen,
                    &hostBuf,
                    socklen_t(hostBuf.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                ) == 0 {
                    let ip = String(cString: hostBuf)
                    if seen.insert(ip).inserted {
                        ips.append(ip)
                    }
                }
                cur = node.pointee.ai_next
            }
            let flagged = ips.contains { isSuspectedBogonOrFakeIP($0) }
            return MacDNSResolverResult(
                resolverName: tr("系统默认 DNS"),
                protocolBadge: "System",
                latencyMs: ms,
                records: ips,
                suspectedPoisoned: flagged,
                errorText: ips.isEmpty ? tr("无记录返回") : nil
            )
        }.value
    }

    private static func queryDoHJSON(
        domain: String,
        recordType: MacDNSRecordQueryType,
        endpoint: String,
        label: String,
        proxyHttpPort: Int?
    ) async -> MacDNSResolverResult {
        var comps = URLComponents(string: endpoint)
        comps?.queryItems = [
            URLQueryItem(name: "name", value: domain),
            URLQueryItem(name: "type", value: recordType.rawValue),
        ]
        guard let url = comps?.url else {
            return MacDNSResolverResult(resolverName: label, protocolBadge: "DoH", latencyMs: 0, records: [], suspectedPoisoned: false, errorText: "Invalid URL")
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        if let hPort = proxyHttpPort, hPort > 0 {
            cfg.connectionProxyDictionary = [
                "HTTPEnable": 1, "HTTPProxy": "127.0.0.1", "HTTPPort": hPort,
                "HTTPSEnable": 1, "HTTPSProxy": "127.0.0.1", "HTTPSPort": hPort,
            ]
        }
        let session = URLSession(configuration: cfg)
        defer { session.finishTasksAndInvalidate() }

        var req = URLRequest(url: url)
        req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        let t0 = CFAbsoluteTimeGetCurrent()
        do {
            let (data, _) = try await session.data(for: req)
            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000.0))
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return MacDNSResolverResult(resolverName: label, protocolBadge: "DoH", latencyMs: ms, records: [], suspectedPoisoned: false, errorText: "Malformed DoH JSON")
            }
            let targetCode = Int(recordType.wireCode)
            var answers: [String] = []
            if let arr = root["Answer"] as? [[String: Any]] {
                for item in arr {
                    let itemType = (item["type"] as? NSNumber)?.intValue ?? 0
                    if let d = item["data"] as? String {
                        if itemType == targetCode || recordType == .cname {
                            answers.append(d.hasSuffix(".") ? String(d.dropLast()) : d)
                        }
                    }
                }
            }
            return MacDNSResolverResult(
                resolverName: label,
                protocolBadge: proxyHttpPort != nil ? "DoH · Proxy" : "DoH",
                latencyMs: ms,
                records: answers,
                suspectedPoisoned: answers.contains { isSuspectedBogonOrFakeIP($0) },
                errorText: answers.isEmpty ? tr("无记录返回") : nil
            )
        } catch {
            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000.0))
            return MacDNSResolverResult(
                resolverName: label,
                protocolBadge: "DoH",
                latencyMs: ms,
                records: [],
                suspectedPoisoned: false,
                errorText: error.localizedDescription
            )
        }
    }

    /// Raw RFC-1035 UDP Port 53 DNS query supporting A (1), AAAA (28), and CNAME (5) with pointer decompression.
    private static func queryRawUDPDNS(
        domain: String,
        recordType: MacDNSRecordQueryType,
        serverIP: String,
        label: String
    ) async -> MacDNSResolverResult {
        await Task.detached(priority: .userInitiated) {
            let t0 = CFAbsoluteTimeGetCurrent()
            let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else {
                return MacDNSResolverResult(resolverName: label, protocolBadge: "UDP 53", latencyMs: 0, records: [], suspectedPoisoned: false, errorText: "Socket failed")
            }
            defer { Darwin.close(fd) }

            var tv = timeval(tv_sec: 3, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            let txID = UInt16.random(in: 1...65534)
            let qtype = recordType.wireCode
            var packet: [UInt8] = [
                UInt8(txID >> 8), UInt8(txID & 0xFF),
                0x01, 0x00,
                0x00, 0x01,
                0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            ]
            for part in domain.split(separator: ".") {
                let bytes = Array(part.utf8)
                guard !bytes.isEmpty && bytes.count < 64 else { continue }
                packet.append(UInt8(bytes.count))
                packet.append(contentsOf: bytes)
            }
            packet.append(0x00)
            packet.append(contentsOf: [UInt8(qtype >> 8), UInt8(qtype & 0xFF), 0x00, 0x01])

            var dst = sockaddr_in()
            dst.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            dst.sin_family = sa_family_t(AF_INET)
            dst.sin_port = in_port_t(UInt16(53).bigEndian)
            dst.sin_addr.s_addr = inet_addr(serverIP)

            let sent = packet.withUnsafeBytes { rawBuf in
                withUnsafePointer(to: &dst) { dstPtr in
                    dstPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sPtr in
                        Darwin.sendto(fd, rawBuf.baseAddress, packet.count, 0, sPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            guard sent == packet.count else {
                let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000.0))
                return MacDNSResolverResult(resolverName: label, protocolBadge: "UDP 53", latencyMs: ms, records: [], suspectedPoisoned: false, errorText: tr("UDP 发送失败"))
            }

            var resp = [UInt8](repeating: 0, count: 1500)
            let n = Darwin.recv(fd, &resp, resp.count, 0)
            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000.0))
            guard n >= 12 else {
                return MacDNSResolverResult(resolverName: label, protocolBadge: "UDP 53", latencyMs: ms, records: [], suspectedPoisoned: false, errorText: tr("请求超时"))
            }

            let anCount = (Int(resp[6]) << 8) | Int(resp[7])
            var cursor = 12
            cursor = skipDNSName(in: resp, limit: n, from: cursor) + 4

            var outRecords: [String] = []
            for _ in 0..<anCount {
                guard cursor < n else { break }
                cursor = skipDNSName(in: resp, limit: n, from: cursor)
                guard cursor + 10 <= n else { break }
                let rtype = (UInt16(resp[cursor]) << 8) | UInt16(resp[cursor + 1])
                let rdlen = (Int(resp[cursor + 8]) << 8) | Int(resp[cursor + 9])
                cursor += 10
                guard cursor + rdlen <= n else { break }

                if rtype == 1 && rdlen == 4 && recordType == .a {
                    let ip = "\(resp[cursor]).\(resp[cursor + 1]).\(resp[cursor + 2]).\(resp[cursor + 3])"
                    outRecords.append(ip)
                } else if rtype == 28 && rdlen == 16 && recordType == .aaaa {
                    var addr6 = in6_addr()
                    withUnsafeMutableBytes(of: &addr6) { dstBuf in
                        for b in 0..<16 { dstBuf[b] = resp[cursor + b] }
                    }
                    var strBuf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
                    if inet_ntop(AF_INET6, &addr6, &strBuf, socklen_t(strBuf.count)) != nil {
                        outRecords.append(String(cString: strBuf))
                    }
                } else if rtype == 5 && (recordType == .cname || outRecords.isEmpty) {
                    let cname = decodeDNSName(in: resp, limit: n, from: cursor)
                    if !cname.isEmpty && (recordType == .cname) {
                        outRecords.append(cname)
                    }
                }
                cursor += rdlen
            }

            return MacDNSResolverResult(
                resolverName: label,
                protocolBadge: "UDP 53 · Direct",
                latencyMs: ms,
                records: outRecords,
                suspectedPoisoned: outRecords.contains { isSuspectedBogonOrFakeIP($0) },
                errorText: outRecords.isEmpty ? tr("无记录返回") : nil
            )
        }.value
    }

    private static func skipDNSName(in buf: [UInt8], limit: Int, from start: Int) -> Int {
        var idx = start
        while idx < limit {
            let len = Int(buf[idx])
            if len == 0 {
                return idx + 1
            }
            if (len & 0xC0) == 0xC0 {
                return idx + 2
            }
            idx += len + 1
        }
        return limit
    }

    private static func decodeDNSName(in buf: [UInt8], limit: Int, from start: Int) -> String {
        var labels: [String] = []
        var idx = start
        var jumps = 0
        while idx < limit && jumps < 10 {
            let len = Int(buf[idx])
            if len == 0 { break }
            if (len & 0xC0) == 0xC0 {
                guard idx + 1 < limit else { break }
                let ptr = ((len & 0x3F) << 8) | Int(buf[idx + 1])
                idx = ptr
                jumps += 1
                continue
            }
            guard idx + 1 + len <= limit else { break }
            if let s = String(bytes: buf[(idx + 1)..<(idx + 1 + len)], encoding: .utf8) {
                labels.append(s)
            }
            idx += len + 1
        }
        return labels.joined(separator: ".")
    }
}

// MARK: - 5. Multi-Port Scanner, TCP Ping Jitter Analyzer & Structured Traceroute

public struct MacPortScanItem: Identifiable, Sendable {
    public let id = UUID()
    public let port: Int
    public let serviceHint: String
    public let isOpen: Bool
    public let rttMs: Int?
}

public struct MacTCPJitterSummary: Sendable {
    public let samplesMs: [Int?]
    public let minMs: Int?
    public let avgMs: Int?
    public let maxMs: Int?
    public let jitterMs: Int?
    public let packetLossPercent: Int
}

public struct MacTracerouteHop: Identifiable, Sendable {
    public let id = UUID()
    public let hopNumber: Int
    public let hostOrIP: String
    public let rttMs: Double?
    public let isTimeout: Bool
    public let rawLine: String
}

public enum MacPortAndRouteDiagnosticService {
    private static let wellKnownServices: [Int: String] = [
        22: "SSH", 53: "DNS", 80: "HTTP", 443: "HTTPS/TLS", 1080: "SOCKS",
        3306: "MySQL", 5432: "PostgreSQL", 6379: "Redis", 8080: "HTTP-Alt",
        8443: "HTTPS-Alt", 10808: "LAN-SOCKS", 10809: "Xray-SOCKS", 10810: "Xray-HTTP", 10888: "Capture-HTTP",
    ]

    public static func scanPorts(host: String, ports: [Int], timeoutSeconds: Int = 3) async -> [MacPortScanItem] {
        let cleanHost = MacMultiDNSInspector.cleanHostname(host)
        let uniquePorts = Array(Set(ports.filter { (1...65535).contains($0) })).sorted()
        guard !cleanHost.isEmpty, !uniquePorts.isEmpty else { return [] }

        return await withTaskGroup(of: MacPortScanItem.self) { group in
            for p in uniquePorts {
                group.addTask {
                    let ms = await measurePureTCPHandshake(
                        host: cleanHost,
                        port: p,
                        timeoutSeconds: timeoutSeconds
                    )
                    return MacPortScanItem(
                        port: p,
                        serviceHint: wellKnownServices[p] ?? "TCP",
                        isOpen: ms != nil,
                        rttMs: ms
                    )
                }
            }
            var out: [MacPortScanItem] = []
            for await item in group {
                out.append(item)
            }
            return out.sorted { $0.port < $1.port }
        }
    }

    public static func measureTCPJitter(host: String, port: Int, count: Int = 8) async -> MacTCPJitterSummary {
        let cleanHost = MacMultiDNSInspector.cleanHostname(host)
        var samples: [Int?] = []
        let runs = max(2, min(20, count))
        for i in 0..<runs {
            if Task.isCancelled { break }
            let ms = await measurePureTCPHandshake(host: cleanHost, port: port, timeoutSeconds: 3)
            samples.append(ms)
            if i + 1 < runs {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
        let valid = samples.compactMap { $0 }
        let loss = samples.isEmpty ? 100 : Int(round(Double(samples.count - valid.count) / Double(samples.count) * 100.0))
        guard !valid.isEmpty else {
            return MacTCPJitterSummary(samplesMs: samples, minMs: nil, avgMs: nil, maxMs: nil, jitterMs: nil, packetLossPercent: loss)
        }
        let minV = valid.min()!
        let maxV = valid.max()!
        let avgV = valid.reduce(0, +) / valid.count
        var diffSum = 0
        if valid.count >= 2 {
            for idx in 1..<valid.count {
                diffSum += abs(valid[idx] - valid[idx - 1])
            }
        }
        let jitter = valid.count >= 2 ? (diffSum / (valid.count - 1)) : 0
        return MacTCPJitterSummary(
            samplesMs: samples,
            minMs: minV,
            avgMs: avgV,
            maxMs: maxV,
            jitterMs: jitter,
            packetLossPercent: loss
        )
    }

    public static func measurePureTCPHandshake(host: String, port: Int, timeoutSeconds: Int) async -> Int? {
        await Task.detached(priority: .userInitiated) {
            var hints = addrinfo()
            hints.ai_family = AF_UNSPEC
            hints.ai_socktype = SOCK_STREAM
            hints.ai_protocol = IPPROTO_TCP
            var res: UnsafeMutablePointer<addrinfo>?
            guard getaddrinfo(host, "\(port)", &hints, &res) == 0, let first = res else {
                return nil
            }
            defer { freeaddrinfo(first) }

            var cur: UnsafeMutablePointer<addrinfo>? = first
            while let info = cur {
                let fd = Darwin.socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
                if fd >= 0 {
                    defer { Darwin.close(fd) }
                    let flags = fcntl(fd, F_GETFL, 0)
                    _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
                    let t0 = CFAbsoluteTimeGetCurrent()
                    let rc = Darwin.connect(fd, info.pointee.ai_addr, info.pointee.ai_addrlen)
                    if rc == 0 {
                        return max(1, Int(round((CFAbsoluteTimeGetCurrent() - t0) * 1000.0)))
                    } else if errno == EINPROGRESS {
                        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                        let polled = Darwin.poll(&pfd, 1, Int32(max(1, timeoutSeconds) * 1000))
                        if polled > 0 {
                            var soErr: Int32 = 0
                            var len = socklen_t(MemoryLayout<Int32>.size)
                            getsockopt(fd, SOL_SOCKET, SO_ERROR, &soErr, &len)
                            if soErr == 0 {
                                return max(1, Int(round((CFAbsoluteTimeGetCurrent() - t0) * 1000.0)))
                            }
                        }
                    }
                }
                cur = info.pointee.ai_next
            }
            return nil
        }.value
    }

    public static func runStructuredTraceroute(
        host: String,
        maxHops: Int = 16,
        onHop: @escaping @MainActor (MacTracerouteHop) -> Void
    ) async {
        let cleanHost = MacMultiDNSInspector.cleanHostname(host)
        guard !cleanHost.isEmpty else { return }
        #if os(macOS)
        let exe = URL(fileURLWithPath: "/usr/sbin/traceroute")
        guard FileManager.default.isExecutableFile(atPath: exe.path) else {
            await onHop(MacTracerouteHop(hopNumber: 0, hostOrIP: tr("当前系统未找到 /usr/sbin/traceroute 工具"), rttMs: nil, isTimeout: true, rawLine: ""))
            return
        }

        let proc = Process()
        proc.executableURL = exe
        proc.arguments = ["-n", "-q", "1", "-w", "1", "-m", "\(max(4, min(24, maxHops)))", cleanHost]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        do {
            try proc.run()
        } catch {
            await onHop(MacTracerouteHop(hopNumber: 0, hostOrIP: error.localizedDescription, rttMs: nil, isTimeout: true, rawLine: ""))
            return
        }

        let handle = pipe.fileHandleForReading
        await withTaskCancellationHandler {
            await Task.detached(priority: .utility) {
                var lineBuf = Data()
                while true {
                    if Task.isCancelled { break }
                    let chunk = handle.availableData
                    if chunk.isEmpty { break }
                    for b in chunk {
                        if b == 10 {
                            if let s = String(data: lineBuf, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                               let hop = parseTracerouteLine(s) {
                                await onHop(hop)
                            }
                            lineBuf.removeAll(keepingCapacity: true)
                        } else {
                            lineBuf.append(b)
                        }
                    }
                }
                if !lineBuf.isEmpty,
                   let tail = String(data: lineBuf, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   let hop = parseTracerouteLine(tail) {
                    await onHop(hop)
                }
                proc.waitUntilExit()
            }.value
        } onCancel: {
            if proc.isRunning {
                proc.terminate()
            }
        }
        #else
        let rtt = await measurePureTCPHandshake(host: cleanHost, port: 443, timeoutSeconds: 3)
        await onHop(
            MacTracerouteHop(
                hopNumber: 1,
                hostOrIP: cleanHost,
                rttMs: rtt.map(Double.init),
                isTimeout: rtt == nil,
                rawLine: cleanHost
            )
        )
        #endif
    }

    private static func parseTracerouteLine(_ line: String) -> MacTracerouteHop? {
        if line.lowercased().hasPrefix("traceroute to ") { return nil }
        let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let first = parts.first, let hopNum = Int(first), parts.count >= 2 else {
            return nil
        }
        if parts[1] == "*" {
            return MacTracerouteHop(hopNumber: hopNum, hostOrIP: "* * * (\(tr("节点不响应 ICMP")))", rttMs: nil, isTimeout: true, rawLine: line)
        }
        let ip = parts[1]
        var msVal: Double? = nil
        if let msIdx = parts.firstIndex(where: { $0.lowercased() == "ms" }), msIdx > 1 {
            msVal = Double(parts[msIdx - 1])
        }
        return MacTracerouteHop(hopNumber: hopNum, hostOrIP: ip, rttMs: msVal, isTimeout: false, rawLine: line)
    }
}

// MARK: - 6. Routing Rule Simulator, Local Port Self-Test & Hardware/utun NIC Matrix

public struct MacSimulatedRouteOutcome: Sendable {
    public let targetInput: String
    public let resolvedIPs: [String]
    public let finalAction: RouteAction
    public let matchedRuleSummary: String
    public let traceSteps: [String]
}

public struct MacLocalPortStatusRecord: Identifiable, Sendable {
    public let id: String
    public let serviceTitle: String
    public let listenAddress: String
    public let port: Int
    public let isListening: Bool
    public let rttMs: Int?
}

public struct MacLocalNICRecord: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let kindBadge: String
    public let ipv4: String
    public let ipv6: String
    public let isUpAndRunning: Bool
}

public enum MacRoutingAndInterfaceInspector {
    private static let commonAdDomainKeywords: [String] = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "adservice.google.", "app-measurement.com", "ads.twitter.com", "adsystem.com",
    ]

    public static func simulateRoutingDecision(
        target rawInput: String,
        routing: RoutingSettings
    ) async -> MacSimulatedRouteOutcome {
        let cleaned = MacMultiDNSInspector.cleanHostname(rawInput)
        guard !cleaned.isEmpty else {
            return MacSimulatedRouteOutcome(
                targetInput: rawInput,
                resolvedIPs: [],
                finalAction: .direct,
                matchedRuleSummary: tr("请输入域名或 IP 地址"),
                traceSteps: []
            )
        }

        var trace: [String] = []
        trace.append("\(tr("当前分流模式"))：\(routing.mode.title)")

        let isLiteralIP = isIPv4OrIPv6Literal(cleaned)
        var resolvedIPs: [String] = isLiteralIP ? [cleaned] : []
        if !isLiteralIP {
            let sys = await MacMultiDNSInspector.inspectDomain(cleaned, recordType: .a, localHttpProxyPort: nil).first
            if let recs = sys?.records, !recs.isEmpty {
                resolvedIPs = recs
                trace.append("\(tr("DNS 解析结果"))：\(recs.prefix(3).joined(separator: ", "))")
            }
        }

        if routing.mode == .directAll {
            trace.append(tr("命中「全部直连」全局策略 -> DIRECT"))
            return MacSimulatedRouteOutcome(
                targetInput: cleaned,
                resolvedIPs: resolvedIPs,
                finalAction: .direct,
                matchedRuleSummary: tr("全部直连模式（不经过代理）"),
                traceSteps: trace
            )
        }

        if routing.mode == .smart && routing.blockAds && !isLiteralIP {
            if commonAdDomainKeywords.contains(where: { cleaned.contains($0) }) {
                trace.append(tr("命中内置广告与追踪拦截库 (geosite:category-ads-all) -> BLOCK"))
                return MacSimulatedRouteOutcome(
                    targetInput: cleaned,
                    resolvedIPs: resolvedIPs,
                    finalAction: .block,
                    matchedRuleSummary: tr("广告与追踪拦截 (geosite:category-ads-all)"),
                    traceSteps: trace
                )
            }
        }

        if routing.bypassLAN && resolvedIPs.contains(where: { isPrivateLANIP($0) }) {
            trace.append(tr("目标属于私有局域网网段 (geoip:private) -> DIRECT"))
            return MacSimulatedRouteOutcome(
                targetInput: cleaned,
                resolvedIPs: resolvedIPs,
                finalAction: .direct,
                matchedRuleSummary: tr("内置规则：局域网私有网段直连 (geoip:private)"),
                traceSteps: trace
            )
        }

        if routing.mode == .globalProxy {
            trace.append(tr("命中「全局代理」默认出站 -> PROXY"))
            return MacSimulatedRouteOutcome(
                targetInput: cleaned,
                resolvedIPs: resolvedIPs,
                finalAction: .proxy,
                matchedRuleSummary: tr("全局代理模式（非局域网流量全部走代理）"),
                traceSteps: trace
            )
        }

        if routing.mode == .customRules || (routing.mode == .smart && routing.includeCustomRulesInSmartMode) {
            for rule in routing.customRules where rule.isEnabled {
                let tokens = rule.value
                    .components(separatedBy: CharacterSet(charactersIn: ",;\n"))
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    .filter { !$0.isEmpty }
                for tok in tokens {
                    var matched = false
                    switch rule.matchField {
                    case .domainFull:
                        matched = !isLiteralIP && cleaned == tok
                    case .domainSuffix:
                        let cleanTok = tok.hasPrefix(".") ? String(tok.dropFirst()) : tok
                        matched = !isLiteralIP && (cleaned == cleanTok || cleaned.hasSuffix(".\(cleanTok)"))
                    case .domainKeyword:
                        matched = !isLiteralIP && cleaned.contains(tok)
                    case .ipCIDR:
                        matched = resolvedIPs.contains { ipMatchesCIDR(ip: $0, cidrOrIP: tok) }
                    case .geoip:
                        let cleanCode = GeoIPRegionCatalog.canonicalCode(tok)
                        if tok == "private" || tok == "geoip:private" {
                            matched = resolvedIPs.contains { isPrivateLANIP($0) }
                        } else if cleanCode.count == 2 {
                            matched = resolvedIPs.contains { estimateGeoIPCountryCode(forIP: $0) == cleanCode }
                        }
                    case .geosite:
                        if tok.contains("ads") {
                            matched = commonAdDomainKeywords.contains { cleaned.contains($0) }
                        } else {
                            let bare = tok.replacingOccurrences(of: "geosite:", with: "")
                            matched = !isLiteralIP && (cleaned == "\(bare).com" || cleaned.hasSuffix(".\(bare).com") || cleaned.contains(bare))
                        }
                    }
                    if matched {
                        let summary = "\(tr("自定义规则"))「\(rule.name.isEmpty ? rule.matchField.title : rule.name)」(\(tok))"
                        trace.append("\(tr("命中")) \(summary) -> \(rule.action.title)")
                        return MacSimulatedRouteOutcome(
                            targetInput: cleaned,
                            resolvedIPs: resolvedIPs,
                            finalAction: rule.action,
                            matchedRuleSummary: summary,
                            traceSteps: trace
                        )
                    }
                }
            }
        }

        if routing.mode == .customRules || (routing.mode == .smart && routing.includeExternalRuleSetsInSmartMode) {
            func domainMatchesXrayToken(_ token: String) -> Bool {
                guard !isLiteralIP else { return false }
                let low = token.lowercased()
                if low.hasPrefix("full:") {
                    return cleaned == String(low.dropFirst(5))
                } else if low.hasPrefix("domain:") {
                    let suf = String(low.dropFirst(7))
                    return cleaned == suf || cleaned.hasSuffix(".\(suf)")
                } else if low.hasPrefix("keyword:") {
                    return cleaned.contains(String(low.dropFirst(8)))
                } else if low.hasPrefix("regexp:") {
                    let pat = String(token.dropFirst(7))
                    if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                        let range = NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
                        return regex.firstMatch(in: cleaned, range: range) != nil
                    }
                    return false
                } else if low.hasPrefix("geosite:") {
                    let cat = String(low.dropFirst(8))
                    if cat.contains("ads") {
                        return commonAdDomainKeywords.contains { cleaned.contains($0) }
                    }
                    return cleaned == "\(cat).com" || cleaned.hasSuffix(".\(cat).com") || cleaned.contains(cat)
                }
                return cleaned == low || cleaned.hasSuffix(".\(low)")
            }

            func ipMatchesXrayToken(_ token: String) -> Bool {
                let low = token.lowercased()
                if low.hasPrefix("geoip:") {
                    let code = GeoIPRegionCatalog.canonicalCode(String(low.dropFirst(6)))
                    if low == "geoip:private" {
                        return resolvedIPs.contains { isPrivateLANIP($0) }
                    } else if code.count == 2 {
                        return resolvedIPs.contains { estimateGeoIPCountryCode(forIP: $0) == code }
                    }
                    return false
                }
                return resolvedIPs.contains { ipMatchesCIDR(ip: $0, cidrOrIP: low) }
            }

            for ruleSet in routing.externalRuleSets where ruleSet.isEnabled {
                let effective = ThirdPartyRoutingImportService.resolveEffectiveBuckets(for: ruleSet)
                let buckets: [(RouteAction, [String], [String])] = [
                    (.block, effective.blockDomains, effective.blockIPs),
                    (.direct, effective.directDomains, effective.directIPs),
                    (.proxy, effective.proxyDomains, effective.proxyIPs),
                ]
                for (act, dList, ipList) in buckets {
                    if let hitDomain = dList.first(where: { domainMatchesXrayToken($0) }) {
                        let summary = "\(tr("第三方分流集"))「\(ruleSet.name)」(\(hitDomain))"
                        trace.append("\(tr("命中")) \(summary) -> \(act.title)")
                        return MacSimulatedRouteOutcome(
                            targetInput: cleaned,
                            resolvedIPs: resolvedIPs,
                            finalAction: act,
                            matchedRuleSummary: summary,
                            traceSteps: trace
                        )
                    }
                    if let hitIP = ipList.first(where: { ipMatchesXrayToken($0) }) {
                        let summary = "\(tr("第三方分流集"))「\(ruleSet.name)」(\(hitIP))"
                        trace.append("\(tr("命中")) \(summary) -> \(act.title)")
                        return MacSimulatedRouteOutcome(
                            targetInput: cleaned,
                            resolvedIPs: resolvedIPs,
                            finalAction: act,
                            matchedRuleSummary: summary,
                            traceSteps: trace
                        )
                    }
                }
            }
        }

        if routing.mode == .smart {
            let regions = routing.normalizedRegions
            if regions.isEmpty {
                let defaultAction: RouteAction = routing.regionPolicy == .directSelected ? .proxy : .direct
                trace.append(tr("智能分流当前未勾选特定国家/地区 -> 默认回退规则"))
                return MacSimulatedRouteOutcome(
                    targetInput: cleaned,
                    resolvedIPs: resolvedIPs,
                    finalAction: defaultAction,
                    matchedRuleSummary: "\(tr("智能 GeoIP 分流策略"))（\(defaultAction.title)）",
                    traceSteps: trace
                )
            } else {
                let regionDesc = regions.map { GeoIPRegionCatalog.displayName(for: $0) }.joined(separator: "、")
                let hitAction: RouteAction = routing.regionPolicy == .directSelected ? .direct : .proxy
                let missAction: RouteAction = routing.regionPolicy == .directSelected ? .proxy : .direct
                let detectedCodes = resolvedIPs.compactMap { estimateGeoIPCountryCode(forIP: $0) }
                let didHitSelectedRegion = detectedCodes.contains { regions.contains($0) }
                let finalAct = didHitSelectedRegion ? hitAction : missAction
                if let hitCode = detectedCodes.first {
                    trace.append("GeoIP: \(hitCode) (\(GeoIPRegionCatalog.displayName(for: hitCode)))")
                }
                trace.append("\(tr("智能 GeoIP 国家/地区池"))：[\(regionDesc)] -> \(finalAct.title)")
                return MacSimulatedRouteOutcome(
                    targetInput: cleaned,
                    resolvedIPs: resolvedIPs,
                    finalAction: finalAct,
                    matchedRuleSummary: "\(tr("智能 GeoIP 分流策略"))（\(regionDesc) \(hitAction.title) / \(tr("其余")) \(missAction.title)）",
                    traceSteps: trace
                )
            }
        }

        let fallback: RouteAction = .proxy
        trace.append("\(tr("未命中前置自定义规则，执行默认兜底出站")) -> \(fallback.title)")
        return MacSimulatedRouteOutcome(
            targetInput: cleaned,
            resolvedIPs: resolvedIPs,
            finalAction: fallback,
            matchedRuleSummary: tr("默认兜底代理出站"),
            traceSteps: trace
        )
    }

    private static func estimateGeoIPCountryCode(forIP ip: String) -> String? {
        let trimmed = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isPrivateLANIP(trimmed) else { return nil }

        // Common diagnostic & APNIC/ARIN/RIPE CIDR fast-paths for instant offline sandbox resolution
        let fastCIDRMap: [(cidr: String, code: String)] = [
            ("223.5.0.0/16", "CN"), ("223.6.0.0/16", "CN"), ("119.29.0.0/16", "CN"),
            ("114.114.0.0/16", "CN"), ("180.76.0.0/16", "CN"), ("36.0.0.0/8", "CN"),
            ("39.96.0.0/11", "CN"), ("42.80.0.0/12", "CN"), ("47.92.0.0/14", "CN"),
            ("58.16.0.0/12", "CN"), ("59.32.0.0/11", "CN"), ("60.0.0.0/11", "CN"),
            ("61.128.0.0/10", "CN"), ("101.0.0.0/10", "CN"), ("106.0.0.0/9", "CN"),
            ("110.0.0.0/7", "CN"), ("112.0.0.0/6", "CN"), ("116.0.0.0/6", "CN"),
            ("120.0.0.0/6", "CN"), ("124.0.0.0/7", "CN"), ("139.196.0.0/14", "CN"),
            ("175.0.0.0/8", "CN"), ("182.0.0.0/7", "CN"), ("183.0.0.0/8", "CN"),
            ("202.96.0.0/12", "CN"), ("211.136.0.0/13", "CN"), ("218.0.0.0/7", "CN"),
            ("220.160.0.0/11", "CN"), ("221.0.0.0/8", "CN"), ("222.0.0.0/8", "CN"),
            ("1.1.1.0/24", "US"), ("1.0.0.0/24", "US"), ("8.8.8.0/24", "US"),
            ("8.8.4.0/24", "US"), ("9.9.9.0/24", "US"), ("104.16.0.0/12", "US"),
            ("142.250.0.0/15", "US"), ("172.217.0.0/16", "US"), ("140.82.112.0/20", "US"),
            ("17.0.0.0/8", "US"), ("208.67.220.0/22", "US"),
            ("203.104.128.0/19", "JP"), ("210.130.0.0/16", "JP"),
            ("203.198.0.0/16", "HK"), ("218.102.0.0/15", "HK"),
            ("168.95.0.0/16", "TW"),
        ]
        for entry in fastCIDRMap where ipMatchesCIDR(ip: trimmed, cidrOrIP: entry.cidr) {
            return entry.code
        }
        return nil
    }

    public static func inspectLocalListeningPorts(
        socksPort: Int,
        httpPort: Int,
        lanPort: Int,
        lanEnabled: Bool,
        metricsPort: Int?,
        capturePort: Int,
        bindHost: String
    ) async -> [MacLocalPortStatusRecord] {
        var specs: [(id: String, title: String, host: String, port: Int)] = [
            ("socks", tr("SOCKS5 入站代理"), bindHost, socksPort),
            ("http", tr("HTTP / HTTPS 入站代理"), bindHost, httpPort),
            ("capture", tr("内置深度抓包代理"), "127.0.0.1", capturePort),
        ]
        if lanEnabled {
            specs.append(("lan", tr("局域网共享 SOCKS5"), "0.0.0.0", lanPort))
        }
        if let mp = metricsPort, mp > 0 {
            specs.append(("metrics", tr("本地遥测接口 (/debug/vars)"), "127.0.0.1", mp))
        }

        return await withTaskGroup(of: (Int, MacLocalPortStatusRecord).self) { group in
            for (idx, s) in specs.enumerated() {
                group.addTask {
                    let ms = await MacPortAndRouteDiagnosticService.measurePureTCPHandshake(
                        host: "127.0.0.1",
                        port: s.port,
                        timeoutSeconds: 1
                    )
                    return (
                        idx,
                        MacLocalPortStatusRecord(
                            id: s.id,
                            serviceTitle: tr(s.title),
                            listenAddress: "\(s.host):\(s.port)",
                            port: s.port,
                            isListening: ms != nil,
                            rttMs: ms
                        )
                    )
                }
            }
            var pairs: [(Int, MacLocalPortStatusRecord)] = []
            for await p in group { pairs.append(p) }
            return pairs.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    public static func enumerateLocalInterfaces() -> [MacLocalNICRecord] {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else {
            return []
        }
        defer { freeifaddrs(first) }

        struct Acc {
            var v4: [String] = []
            var v6: [String] = []
            var up: Bool = false
        }
        var map: [String: Acc] = [:]

        var cur: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cur {
            let name = String(cString: entry.pointee.ifa_name)
            let flags = Int32(entry.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0
            var acc = map[name] ?? Acc()
            if isUp { acc.up = true }

            if let addr = entry.pointee.ifa_addr {
                let fam = Int32(addr.pointee.sa_family)
                if fam == AF_INET || fam == AF_INET6 {
                    var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let len = fam == AF_INET
                        ? socklen_t(MemoryLayout<sockaddr_in>.size)
                        : socklen_t(MemoryLayout<sockaddr_in6>.size)
                    if getnameinfo(addr, len, &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: hostBuf)
                        if fam == AF_INET {
                            if !acc.v4.contains(ip) { acc.v4.append(ip) }
                        } else if !ip.lowercased().hasPrefix("fe80") {
                            let cleanV6 = ip.components(separatedBy: "%").first ?? ip
                            if !acc.v6.contains(cleanV6) { acc.v6.append(cleanV6) }
                        }
                    }
                }
            }
            map[name] = acc
            cur = entry.pointee.ifa_next
        }

        var records: [MacLocalNICRecord] = []
        for (name, acc) in map where !acc.v4.isEmpty || !acc.v6.isEmpty || name.hasPrefix("utun") {
            if name.hasPrefix("utun") && acc.v4.isEmpty && acc.v6.isEmpty { continue }
            let badge: String
            if name == "lo0" {
                badge = "Loopback"
            } else if name.hasPrefix("utun") {
                badge = "VPN / utun"
            } else if name.hasPrefix("en") {
                badge = "Wi-Fi / Ethernet"
            } else if name.hasPrefix("pdp_ip") {
                badge = "Cellular"
            } else if name.hasPrefix("bridge") {
                badge = "Bridge / VM"
            } else {
                badge = "Virtual NIC"
            }
            records.append(
                MacLocalNICRecord(
                    id: name,
                    name: name,
                    kindBadge: badge,
                    ipv4: acc.v4.joined(separator: ", "),
                    ipv6: acc.v6.first ?? "",
                    isUpAndRunning: acc.up
                )
            )
        }
        return records.sorted { lhs, rhs in
            if lhs.name.hasPrefix("en") != rhs.name.hasPrefix("en") {
                return lhs.name.hasPrefix("en")
            }
            if lhs.name.hasPrefix("utun") != rhs.name.hasPrefix("utun") {
                return lhs.name.hasPrefix("utun")
            }
            return lhs.name < rhs.name
        }
    }

    private static func isIPv4OrIPv6Literal(_ s: String) -> Bool {
        var v4 = in_addr()
        var v6 = in6_addr()
        return inet_pton(AF_INET, s, &v4) == 1 || inet_pton(AF_INET6, s, &v6) == 1
    }

    private static func isPrivateLANIP(_ ip: String) -> Bool {
        ip.hasPrefix("127.")
            || ip.hasPrefix("10.")
            || ip.hasPrefix("192.168.")
            || ip.hasPrefix("169.254.")
            || ip == "::1"
            || ipMatchesCIDR(ip: ip, cidrOrIP: "172.16.0.0/12")
    }

    private static func ipMatchesCIDR(ip: String, cidrOrIP: String) -> Bool {
        if ip == cidrOrIP { return true }
        let parts = cidrOrIP.split(separator: "/")
        guard parts.count == 2, let prefix = Int(parts[1]), (0...32).contains(prefix) else {
            return false
        }
        var ipAddr = in_addr()
        var netAddr = in_addr()
        guard inet_pton(AF_INET, ip, &ipAddr) == 1,
              inet_pton(AF_INET, String(parts[0]), &netAddr) == 1 else {
            return false
        }
        if prefix == 0 { return true }
        let mask: UInt32 = prefix == 32 ? 0xFFFF_FFFF : (~UInt32(0) << (32 - prefix))
        let ipU = UInt32(bigEndian: ipAddr.s_addr)
        let netU = UInt32(bigEndian: netAddr.s_addr)
        return (ipU & mask) == (netU & mask)
    }
}
