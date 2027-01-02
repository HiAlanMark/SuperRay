import Darwin
import Foundation
import LibXray
import Network

public enum LibXrayBridgeError: LocalizedError {
    case nullResponse
    case invalidUTF8
    case malformedEnvelope
    case coreFailure(String)

    public var errorDescription: String? {
        switch self {
        case .nullResponse:
            return "网络代理组件未返回响应数据。"
        case .invalidUTF8:
            return "响应数据编码无效。"
        case .malformedEnvelope:
            return "响应数据 JSON 格式无法解析。"
        case let .coreFailure(message):
            return message.isEmpty ? "隧道连接组件调用失败。" : message
        }
    }
}

public struct LibXrayPingOutcome: Sendable {
    public let success: Bool
    public let delayMs: Int?
    public let error: String?

    public init(success: Bool, delayMs: Int?, error: String?) {
        self.success = success
        self.delayMs = delayMs
        self.error = error
    }
}

private actor AsyncSerialGate {
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { cont in
            waiters.append(cont)
        }
    }

    func release() {
        if !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.resume()
        } else {
            busy = false
        }
    }
}

/// Thread-safe Swift bridge to `LibXray.xcframework` (`apiVersion = 3`)
/// featuring an isolated Xray-core HTTPS 443 `CONNECT` 2-pass warm-stream 1-RTT probe engine.
public enum LibXrayBridge {
    private static let invokeLock = NSLock()
    private static let probeGate = AsyncSerialGate()
    private static let apiVersion = 3

    private static var geodataAssetDirPath: String {
        SuperRayConstants.geodataDirectoryURL().path(percentEncoded: false)
    }

    // MARK: - macOS Isolated Worker Process (`--libxray-ping-worker`)

    #if os(macOS)
    private struct IsolatedWorkerPingRequest: Codable {
        let outboundJSONList: [String]
        let url: String
        let timeoutSeconds: Int
        let assetDir: String
    }

    private struct IsolatedWorkerPingReply: Codable {
        struct Item: Codable {
            let success: Bool
            let delayMs: Int?
            let error: String?
        }
        let items: [Item]
    }

    /// Entry point for `SuperRay --libxray-ping-worker`.
    /// Immediately duplicates `STDOUT_FILENO` onto a private reply descriptor and redirects `fd 1` & `fd 2`
    /// to `/dev/null` so Xray/Go runtime `[Warning]` stdout logs can NEVER corrupt the JSON reply pipe!
    public static func runIsolatedWorkerFromStandardIO() {
        let replyFD = Darwin.dup(STDOUT_FILENO)
        let nullFD = Darwin.open("/dev/null", O_WRONLY)
        if nullFD >= 0 {
            _ = Darwin.dup2(nullFD, STDOUT_FILENO)
            _ = Darwin.dup2(nullFD, STDERR_FILENO)
            if nullFD > STDERR_FILENO {
                Darwin.close(nullFD)
            }
        }
        guard replyFD >= 0 else {
            Darwin.exit(1)
        }
        let replyHandle = FileHandle(fileDescriptor: replyFD, closeOnDealloc: true)

        let inputData = FileHandle.standardInput.readDataToEndOfFile()
        guard !inputData.isEmpty else {
            Darwin.exit(1)
        }

        // Mode A: High-precision Xray-core HTTP/HTTPS `CONNECT` 2-pass warm-stream batch probe
        if let probeReq = try? JSONDecoder().decode(IsolatedWorkerPingRequest.self, from: inputData) {
            let sem = DispatchSemaphore(value: 0)
            var outcomes: [LibXrayPingOutcome] = []
            Task.detached(priority: .userInitiated) {
                outcomes = await executeWarmXrayBatchAsync(
                    probeReq.outboundJSONList,
                    url: probeReq.url,
                    timeoutSeconds: probeReq.timeoutSeconds,
                    assetDir: probeReq.assetDir
                )
                sem.signal()
            }
            sem.wait()

            let reply = IsolatedWorkerPingReply(
                items: outcomes.map {
                    IsolatedWorkerPingReply.Item(success: $0.success, delayMs: $0.delayMs, error: $0.error)
                }
            )
            if let encoded = try? JSONEncoder().encode(reply) {
                try? replyHandle.write(contentsOf: encoded)
            }
            try? replyHandle.close()
            Darwin.exit(0)
        }

        // Mode B: Raw `CGoInvoke` JSON pass-through (`testXray`, `pingBatch`, etc.)
        guard let requestText = String(data: inputData, encoding: .utf8),
              !requestText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            Darwin.exit(1)
        }
        let rawReply: String = requestText.withCString { cString in
            let mutable = UnsafeMutablePointer(mutating: cString)
            guard let ptr = CGoInvoke(mutable) else {
                return #"{"success":false,"error":"null CGoInvoke response"}"#
            }
            defer { CGoFree(ptr) }
            return String(cString: ptr)
        }
        if let outData = rawReply.data(using: .utf8) {
            try? replyHandle.write(contentsOf: outData)
        }
        try? replyHandle.close()
        Darwin.exit(0)
    }

    private static var macIsolatedWorkerURL: URL? {
        guard let mainExec = Bundle.main.executableURL else { return nil }
        let helperURL = mainExec.deletingLastPathComponent().appendingPathComponent("SuperRayWorker")
        if FileManager.default.isExecutableFile(atPath: helperURL.path) {
            return helperURL
        }
        return mainExec
    }

    private static func runRawCGoInWorkerProcess(_ requestText: String) throws -> [String: Any] {
        guard let execURL = macIsolatedWorkerURL else {
            return try invokeRawTextSync(requestText)
        }
        let proc = Process()
        proc.executableURL = execURL
        proc.arguments = ["--libxray-ping-worker"]

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        proc.standardInput = stdinPipe
        proc.standardOutput = stdoutPipe
        proc.standardError = FileHandle.nullDevice

        try proc.run()
        if let reqData = requestText.data(using: .utf8) {
            try? stdinPipe.fileHandleForWriting.write(contentsOf: reqData)
        }
        try? stdinPipe.fileHandleForWriting.close()

        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard !outData.isEmpty,
              let envelope = try JSONSerialization.jsonObject(with: outData) as? [String: Any] else {
            throw LibXrayBridgeError.malformedEnvelope
        }
        let success = envelope["success"] as? Bool ?? false
        if !success {
            let errText = envelope["error"] as? String ?? "Unknown Xray worker error"
            throw LibXrayBridgeError.coreFailure(errText)
        }
        return (envelope["data"] as? [String: Any]) ?? [:]
    }

    private static func runWarmProbeInWorkerProcess(
        _ outboundJSONList: [String],
        url: String,
        timeoutSeconds: Int,
        assetDir: String
    ) throws -> [LibXrayPingOutcome] {
        guard let execURL = macIsolatedWorkerURL else {
            throw LibXrayBridgeError.nullResponse
        }
        let req = IsolatedWorkerPingRequest(
            outboundJSONList: outboundJSONList,
            url: url,
            timeoutSeconds: timeoutSeconds,
            assetDir: assetDir
        )
        let reqData = try JSONEncoder().encode(req)

        let proc = Process()
        proc.executableURL = execURL
        proc.arguments = ["--libxray-ping-worker"]

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        proc.standardInput = stdinPipe
        proc.standardOutput = stdoutPipe
        proc.standardError = FileHandle.nullDevice

        try proc.run()
        try? stdinPipe.fileHandleForWriting.write(contentsOf: reqData)
        try? stdinPipe.fileHandleForWriting.close()

        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard !outData.isEmpty,
              let reply = try? JSONDecoder().decode(IsolatedWorkerPingReply.self, from: outData) else {
            throw LibXrayBridgeError.malformedEnvelope
        }
        return reply.items.map {
            LibXrayPingOutcome(success: $0.success, delayMs: $0.delayMs, error: $0.error)
        }
    }
    #endif

    // MARK: - Core CGo Invoke Primitives

    public static func invokeSync(_ requestObject: [String: Any]) throws -> [String: Any] {
        let requestData = try JSONSerialization.data(withJSONObject: requestObject, options: [])
        guard let requestText = String(data: requestData, encoding: .utf8) else {
            throw LibXrayBridgeError.invalidUTF8
        }
        return try invokeRawTextSync(requestText)
    }

    public static func invokeRawTextSync(_ requestText: String) throws -> [String: Any] {
        invokeLock.lock()
        defer { invokeLock.unlock() }

        let rawString: String = try requestText.withCString { cString in
            let mutable = UnsafeMutablePointer(mutating: cString)
            guard let ptr = CGoInvoke(mutable) else {
                throw LibXrayBridgeError.nullResponse
            }
            defer { CGoFree(ptr) }
            return String(cString: ptr)
        }

        guard let data = rawString.data(using: .utf8),
              let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LibXrayBridgeError.malformedEnvelope
        }

        let success = envelope["success"] as? Bool ?? false
        if !success {
            let errText = envelope["error"] as? String ?? "Unknown Xray error"
            throw LibXrayBridgeError.coreFailure(errText)
        }
        return (envelope["data"] as? [String: Any]) ?? [:]
    }

    public static func invokeAsync(
        method: String,
        payload: [String: Any]? = nil,
        useIsolatedWorkerIfCoreBusy: Bool = false
    ) async throws -> [String: Any] {
        var req: [String: Any] = [
            "apiVersion": apiVersion,
            "method": method,
        ]
        if let payload {
            req["payload"] = payload
        }
        let data = try JSONSerialization.data(withJSONObject: req, options: [])
        guard let text = String(data: data, encoding: .utf8) else {
            throw LibXrayBridgeError.invalidUTF8
        }

        #if os(macOS)
        if useIsolatedWorkerIfCoreBusy {
            let runningInProcess = await isXrayRunning()
            if runningInProcess {
                return try await Task.detached(priority: .userInitiated) {
                    try runRawCGoInWorkerProcess(text)
                }.value
            }
        }
        #endif

        return try await Task.detached(priority: .userInitiated) {
            try invokeRawTextSync(text)
        }.value
    }

    // MARK: - High-Level Typed APIs

    public static func xrayVersion() async -> String {
        do {
            let data = try await invokeAsync(method: "xrayVersion")
            return (data["version"] as? String) ?? "Unknown"
        } catch {
            return "Unavailable"
        }
    }

    public static func isXrayRunning() async -> Bool {
        do {
            let data = try await invokeAsync(method: "getXrayState")
            return (data["running"] as? Bool) ?? false
        } catch {
            return false
        }
    }

    private static func extractIntArray(_ anyValue: Any?) -> [Int] {
        if let ints = anyValue as? [Int] {
            return ints
        }
        if let nums = anyValue as? [NSNumber] {
            return nums.map(\.intValue)
        }
        if let arr = anyValue as? [Any] {
            return arr.compactMap { elem in
                if let i = elem as? Int { return i }
                if let n = elem as? NSNumber { return n.intValue }
                return nil
            }
        }
        return []
    }

    public static func getFreePorts(count: Int, excluding: [Int] = []) async throws -> [Int] {
        var payload: [String: Any] = ["count": count]
        if !excluding.isEmpty {
            payload["excludePorts"] = excluding
        }
        let data = try await invokeAsync(method: "getFreePorts", payload: payload)
        return extractIntArray(data["ports"])
    }

    public static func decodeSubscriptionText(
        _ text: String,
        ageSecretKey: String? = nil
    ) async throws -> String {
        var payload: [String: Any] = ["text": text]
        if let key = ageSecretKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            payload["age"] = ["secretKey": key]
        }
        let data = try await invokeAsync(method: "decodeSubscriptionText", payload: payload)
        return (data["text"] as? String) ?? text
    }

    public static func convertShareLinksToOutbounds(
        _ text: String,
        ageSecretKey: String? = nil
    ) async throws -> [[String: Any]] {
        var payload: [String: Any] = ["text": text]
        if let key = ageSecretKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            payload["age"] = ["secretKey": key]
        }
        let data = try await invokeAsync(method: "convertShareLinksToXrayJson", payload: payload)
        guard let outbounds = data["outbounds"] as? [[String: Any]], !outbounds.isEmpty else {
            throw LibXrayBridgeError.coreFailure("未识别到有效的节点分享链接或配置。")
        }
        return outbounds
    }

    public static func convertOutboundsToShareLinks(_ outbounds: [[String: Any]]) async throws -> String {
        let root: [String: Any] = ["outbounds": outbounds]
        let jsonData = try JSONSerialization.data(withJSONObject: root, options: [])
        guard let xrayJson = String(data: jsonData, encoding: .utf8) else {
            throw LibXrayBridgeError.invalidUTF8
        }
        let data = try await invokeAsync(
            method: "convertXrayJsonToShareLinks",
            payload: ["xrayJson": xrayJson]
        )
        return (data["links"] as? String) ?? ""
    }

    public static func testXrayConfig(_ xrayJson: String) async throws {
        var effectiveJson = xrayJson
        if let rawData = xrayJson.data(using: .utf8),
           var root = (try? JSONSerialization.jsonObject(with: rawData)) as? [String: Any] {
            var env = (root["env"] as? [String: Any]) ?? [:]
            let assetPath = geodataAssetDirPath
            if env["xray.location.asset"] == nil && !assetPath.isEmpty {
                env["xray.location.asset"] = assetPath
            }
            if env["xray.location.cert"] == nil && !assetPath.isEmpty {
                env["xray.location.cert"] = assetPath
            }
            root["env"] = env
            if let patched = try? JSONSerialization.data(withJSONObject: root, options: [.withoutEscapingSlashes]),
               let patchedStr = String(data: patched, encoding: .utf8) {
                effectiveJson = patchedStr
            }
        }
        _ = try await invokeAsync(
            method: "testXray",
            payload: ["xrayJson": effectiveJson],
            useIsolatedWorkerIfCoreBusy: true
        )
    }

    // MARK: - Canonical Xray-core v26.12.31 Schema Normalizer

    /// Normalizes a single Xray outbound dictionary to strict `Xray-core v26.12.31` canonical schema:
    /// - Flattens removed `settings.vnext` (`vless`, `vmess`) and `settings.servers` (`trojan`, `shadowsocks`, `socks`, `http`) into flat `settings`.
    /// - Migrates legacy top-level `outbound.mux` into `settings.multiplex` (`maxInnerConns`, `xudpMaxInnerConns`, `xudpProxyUDP443`) for `vless`/`vmess`.
    /// - Migrates removed `outbound.proxySettings.tag` into `streamSettings.sockopt.dialerProxy`.
    /// - Migrates removed `h2`/`http`/`quic` transports to `xhttp` (`stream-one`) and removed `xtls` security to `tls` + `xtls-rprx-vision`.
    /// - Lifts `headers.Host` to `host` across `wsSettings`, `httpupgradeSettings`, and `xhttpSettings` (which reject `Host` inside `headers`).
    /// - Migrates legacy `kcpSettings.header` & `kcpSettings.seed` into `streamSettings.finalmask.udp` (`mkcp-legacy`).
    /// - Migrates legacy `hysteriaSettings.up` / `down` into `streamSettings.finalmask.quicParams` and `sudoku` -> `tsudoku`.
    public static func normalizeOutboundForXray26(_ rawOutbound: [String: Any]) -> [String: Any] {
        guard rawOutbound["superrayEngine"] == nil else { return rawOutbound }
        var out = rawOutbound
        var proto = ((out["protocol"] as? String) ?? "").lowercased()
        if proto == "hysteria2" {
            proto = "hysteria"
            out["protocol"] = "hysteria"
        }

        // Extract and strip legacy top-level `mux` (ignored in Xray v26.12.31; migrated to `settings.multiplex` on VLESS/VMess)
        let legacyMux = out["mux"] as? [String: Any]
        out.removeValue(forKey: "mux")

        // Extract and strip removed top-level `proxySettings` (`errors.PrintRemovedFeatureError` in Xray v26.12.31)
        var legacyDialerProxyTag: String?
        if let proxySettings = out["proxySettings"] as? [String: Any],
           let tag = (proxySettings["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !tag.isEmpty {
            legacyDialerProxyTag = tag
        }
        out.removeValue(forKey: "proxySettings")

        // Check if legacy `streamSettings.security == "xtls"` needs `xtls-rprx-vision` flow on VLESS
        let rawStreamSec = (((out["streamSettings"] as? [String: Any])?["security"] as? String) ?? "").lowercased()

        if var settings = out["settings"] as? [String: Any] {
            switch proto {
            case "vless":
                if let vnext = (settings["vnext"] as? [[String: Any]])?.first {
                    var flat: [String: Any] = [
                        "address": (vnext["address"] as? String) ?? "",
                        "port": (vnext["port"] as? NSNumber)?.intValue ?? 443,
                    ]
                    if let user = (vnext["users"] as? [[String: Any]])?.first {
                        flat["id"] = (user["id"] as? String) ?? ""
                        let enc = ((user["encryption"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        flat["encryption"] = enc.isEmpty ? "none" : enc
                        if let flow = user["flow"] as? String, !flow.isEmpty {
                            flat["flow"] = flow
                        }
                        if let level = (user["level"] as? NSNumber)?.intValue, level > 0 {
                            flat["level"] = level
                        }
                        if let email = user["email"] as? String, !email.isEmpty {
                            flat["email"] = email
                        }
                        if let rev = user["reverse"] as? [String: Any] {
                            flat["reverse"] = rev
                        }
                    }
                    for keepKey in ["multiplex", "reverse", "testpre", "testseed"] {
                        if flat[keepKey] == nil, let existing = settings[keepKey] {
                            flat[keepKey] = existing
                        }
                    }
                    settings = flat
                } else {
                    let enc = ((settings["encryption"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    settings["encryption"] = enc.isEmpty ? "none" : enc
                }
                if rawStreamSec == "xtls", ((settings["flow"] as? String) ?? "").isEmpty {
                    settings["flow"] = "xtls-rprx-vision"
                }
                if settings["multiplex"] == nil, let mux = legacyMux, (mux["enabled"] as? Bool) == true {
                    let flow = ((settings["flow"] as? String) ?? "").lowercased()
                    let isVision = flow.hasPrefix("xtls-rprx-vision")
                    var mp: [String: Any] = [:]
                    if !isVision, let c = (mux["concurrency"] as? NSNumber)?.intValue, c > 0 {
                        mp["maxInnerConns"] = min(128, c)
                    }
                    if let xc = (mux["xudpConcurrency"] as? NSNumber)?.intValue, xc > 0 {
                        mp["xudpMaxInnerConns"] = min(128, xc)
                    }
                    if let udp443 = mux["xudpProxyUDP443"] as? String, !udp443.isEmpty {
                        mp["xudpProxyUDP443"] = udp443
                    }
                    if !mp.isEmpty {
                        settings["multiplex"] = mp
                    }
                }

            case "vmess":
                if let vnext = (settings["vnext"] as? [[String: Any]])?.first {
                    var flat: [String: Any] = [
                        "address": (vnext["address"] as? String) ?? "",
                        "port": (vnext["port"] as? NSNumber)?.intValue ?? 443,
                    ]
                    if let user = (vnext["users"] as? [[String: Any]])?.first {
                        flat["id"] = (user["id"] as? String) ?? ""
                        flat["security"] = (user["security"] as? String) ?? "auto"
                        if let level = (user["level"] as? NSNumber)?.intValue, level > 0 {
                            flat["level"] = level
                        }
                        if let email = user["email"] as? String, !email.isEmpty {
                            flat["email"] = email
                        }
                        if let exp = user["experiments"] as? String, !exp.isEmpty {
                            flat["experiments"] = exp
                        }
                    }
                    if let existingMP = settings["multiplex"] {
                        flat["multiplex"] = existingMP
                    }
                    settings = flat
                }
                settings.removeValue(forKey: "alterId")
                if settings["multiplex"] == nil, let mux = legacyMux, (mux["enabled"] as? Bool) == true {
                    var mp: [String: Any] = [:]
                    if let c = (mux["concurrency"] as? NSNumber)?.intValue, c > 0 {
                        mp["maxInnerConns"] = min(128, c)
                    }
                    if let xc = (mux["xudpConcurrency"] as? NSNumber)?.intValue, xc > 0 {
                        mp["xudpMaxInnerConns"] = min(128, xc)
                    }
                    if let udp443 = mux["xudpProxyUDP443"] as? String, !udp443.isEmpty {
                        mp["xudpProxyUDP443"] = udp443
                    }
                    if !mp.isEmpty {
                        settings["multiplex"] = mp
                    }
                }

            case "trojan":
                if let srv = (settings["servers"] as? [[String: Any]])?.first {
                    var flat: [String: Any] = [
                        "address": (srv["address"] as? String) ?? "",
                        "port": (srv["port"] as? NSNumber)?.intValue ?? 443,
                        "password": (srv["password"] as? String) ?? "",
                    ]
                    if let level = (srv["level"] as? NSNumber)?.intValue, level > 0 {
                        flat["level"] = level
                    }
                    if let email = srv["email"] as? String, !email.isEmpty {
                        flat["email"] = email
                    }
                    settings = flat
                }
                settings.removeValue(forKey: "flow")

            case "shadowsocks":
                if let srv = (settings["servers"] as? [[String: Any]])?.first {
                    var flat: [String: Any] = [
                        "address": (srv["address"] as? String) ?? "",
                        "port": (srv["port"] as? NSNumber)?.intValue ?? 8388,
                        "method": (srv["method"] as? String) ?? "aes-256-gcm",
                        "password": (srv["password"] as? String) ?? "",
                    ]
                    if let level = (srv["level"] as? NSNumber)?.intValue, level > 0 {
                        flat["level"] = level
                    }
                    if let email = srv["email"] as? String, !email.isEmpty {
                        flat["email"] = email
                    }
                    settings = flat
                }
                settings.removeValue(forKey: "uot")
                settings.removeValue(forKey: "UoTVersion")
                settings.removeValue(forKey: "ivCheck")

            case "socks", "http":
                if let srv = (settings["servers"] as? [[String: Any]])?.first {
                    var flat: [String: Any] = [
                        "address": (srv["address"] as? String) ?? "127.0.0.1",
                        "port": (srv["port"] as? NSNumber)?.intValue ?? (proto == "socks" ? 1080 : 8080),
                    ]
                    if let usr = (srv["users"] as? [[String: Any]])?.first {
                        if let u = usr["user"] as? String, !u.isEmpty { flat["user"] = u }
                        if let p = usr["pass"] as? String, !p.isEmpty { flat["pass"] = p }
                    } else {
                        if let u = srv["user"] as? String, !u.isEmpty { flat["user"] = u }
                        if let p = srv["pass"] as? String, !p.isEmpty { flat["pass"] = p }
                    }
                    if proto == "http", let headers = srv["headers"] as? [String: Any], !headers.isEmpty {
                        flat["headers"] = headers
                    }
                    settings = flat
                }

            case "freedom":
                let outTag = ((out["tag"] as? String) ?? "").lowercased()
                if !outTag.contains("block") && settings["firewall"] == nil && settings["finalRules"] == nil {
                    settings["firewall"] = [["action": "allow"]]
                }

            default:
                break
            }
            out["settings"] = settings
        } else if proto == "freedom" {
            let outTag = ((out["tag"] as? String) ?? "").lowercased()
            if !outTag.contains("block") {
                out["settings"] = ["firewall": [["action": "allow"]]]
            }
        }

        var stream = (out["streamSettings"] as? [String: Any]) ?? [:]
        if let legacyTag = legacyDialerProxyTag {
            var sockopt = (stream["sockopt"] as? [String: Any]) ?? [:]
            if ((sockopt["dialerProxy"] as? String) ?? "").isEmpty {
                sockopt["dialerProxy"] = legacyTag
            }
            stream["sockopt"] = sockopt
        }

        // Trojan over public networks requires TLS/REALITY in Xray v26.12.31 (`validateOutboundTransportSecurity`)
        if proto == "trojan" {
            let curSec = ((stream["security"] as? String) ?? "").lowercased()
            let addr = (((out["settings"] as? [String: Any])?["address"] as? String) ?? "").lowercased()
            let isPrivate = addr == "127.0.0.1" || addr == "localhost" || addr == "::1"
                || addr.hasPrefix("10.") || addr.hasPrefix("192.168.")
            if (curSec.isEmpty || curSec == "none") && (!isPrivate || stream["tlsSettings"] != nil) {
                stream["security"] = "tls"
            }
        }

        if !stream.isEmpty {
            // Migrate removed `xtls` security -> `tls`
            if ((stream["security"] as? String) ?? "").lowercased() == "xtls" {
                stream["security"] = "tls"
                if stream["tlsSettings"] == nil, let xtlsCfg = stream["xtlsSettings"] as? [String: Any] {
                    stream["tlsSettings"] = xtlsCfg
                }
                stream.removeValue(forKey: "xtlsSettings")
            }

            // Migrate removed `h2`/`http`/`quic` transports -> `xhttp` (`stream-one`)
            let netType = ((stream["network"] as? String) ?? "").lowercased()
            if netType == "h2" || netType == "http" || netType == "h3" {
                stream["network"] = "xhttp"
                var xh = (stream["xhttpSettings"] as? [String: Any]) ?? [:]
                if xh["mode"] == nil { xh["mode"] = "stream-one" }
                if let legacyHTTP = stream["httpSettings"] as? [String: Any] {
                    if xh["path"] == nil, let p = legacyHTTP["path"] as? String, !p.isEmpty {
                        xh["path"] = p
                    }
                    if xh["host"] == nil {
                        if let hosts = legacyHTTP["host"] as? [String], let h0 = hosts.first, !h0.isEmpty {
                            xh["host"] = h0
                        } else if let h = legacyHTTP["host"] as? String, !h.isEmpty {
                            xh["host"] = h
                        }
                    }
                }
                stream.removeValue(forKey: "httpSettings")
                stream["xhttpSettings"] = xh
            } else if netType == "quic" {
                stream["network"] = "xhttp"
                var xh = (stream["xhttpSettings"] as? [String: Any]) ?? [:]
                if xh["mode"] == nil { xh["mode"] = "stream-one" }
                stream.removeValue(forKey: "quicSettings")
                stream["xhttpSettings"] = xh
                if ((stream["security"] as? String) ?? "").lowercased() == "tls" {
                    var tls = (stream["tlsSettings"] as? [String: Any]) ?? [:]
                    if tls["alpn"] == nil { tls["alpn"] = ["h3"] }
                    stream["tlsSettings"] = tls
                }
            } else if netType == "splithttp" {
                stream["network"] = "xhttp"
            }

            if stream["xhttpSettings"] == nil, let splitCfg = stream["splithttpSettings"] as? [String: Any] {
                stream["xhttpSettings"] = splitCfg
                stream.removeValue(forKey: "splithttpSettings")
            }

            if var tls = stream["tlsSettings"] as? [String: Any] {
                tls.removeValue(forKey: "allowInsecure")
                stream["tlsSettings"] = tls
            }

            if var reality = stream["realitySettings"] as? [String: Any] {
                if reality["password"] == nil, let pk = reality["publicKey"] as? String, !pk.isEmpty {
                    reality["password"] = pk
                }
                reality.removeValue(forKey: "publicKey")
                let fp = ((reality["fingerprint"] as? String) ?? "").lowercased()
                if fp.isEmpty || fp == "unsafe" || fp == "hellogolang" {
                    reality["fingerprint"] = "chrome"
                }
                if let spx = reality["spiderX"] as? String, !spx.isEmpty, !spx.hasPrefix("/") {
                    reality["spiderX"] = "/" + spx
                }
                if let sid = (reality["shortId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   sid.count % 2 == 1 {
                    reality["shortId"] = "0" + sid
                }
                stream["realitySettings"] = reality
            }

            // Lift `headers.Host` -> `host` across wsSettings, httpupgradeSettings, and xhttpSettings
            for settingsKey in ["wsSettings", "httpupgradeSettings", "xhttpSettings"] {
                if var sub = stream[settingsKey] as? [String: Any],
                   var headers = sub["headers"] as? [String: Any] {
                    var foundHost: String?
                    for k in Array(headers.keys) where k.lowercased() == "host" {
                        if foundHost == nil, let v = headers[k] as? String, !v.isEmpty {
                            foundHost = v
                        }
                        headers.removeValue(forKey: k)
                    }
                    if ((sub["host"] as? String) ?? "").isEmpty, let foundHost {
                        sub["host"] = foundHost
                    }
                    if headers.isEmpty {
                        sub.removeValue(forKey: "headers")
                    } else {
                        sub["headers"] = headers
                    }
                    stream[settingsKey] = sub
                }
            }

            // Migrate legacy `kcpSettings.header` & `kcpSettings.seed` -> `finalmask.udp` (`mkcp-legacy`) for Xray v26.12.31
            let effectiveNet = ((stream["network"] as? String) ?? "").lowercased()
            if effectiveNet == "kcp" || effectiveNet == "mkcp",
               var kcp = stream["kcpSettings"] as? [String: Any] {
                let rawSeed = (kcp["seed"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                var rawHeaderType: String?
                var rawHeaderDomain: String?
                if let hdr = kcp["header"] as? [String: Any],
                   let hType = (hdr["type"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                   !hType.isEmpty {
                    rawHeaderType = hType
                    rawHeaderDomain = (hdr["domain"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                kcp.removeValue(forKey: "seed")
                kcp.removeValue(forKey: "header")
                kcp.removeValue(forKey: "congestion")
                kcp.removeValue(forKey: "readBufferSize")
                kcp.removeValue(forKey: "writeBufferSize")
                stream["kcpSettings"] = kcp

                var fm = (stream["finalmask"] as? [String: Any]) ?? [:]
                var udpMasks = (fm["udp"] as? [[String: Any]]) ?? []
                let alreadyHasMKCPMask = udpMasks.contains {
                    let t = (($0["type"] as? String) ?? "").lowercased()
                    return t.hasPrefix("mkcp") || t.hasPrefix("header-")
                }
                if !alreadyHasMKCPMask && (rawSeed != nil || (rawHeaderType != nil && rawHeaderType != "none")) {
                    if let hType = rawHeaderType, hType != "none" {
                        let mappedHeader: String? = {
                            switch hType {
                            case "wechat-video", "wechat": return "wechat"
                            case "srtp", "utp", "dtls", "wireguard", "dns": return hType
                            default: return nil
                            }
                        }()
                        if let mappedHeader {
                            var hs: [String: Any] = ["header": mappedHeader]
                            if mappedHeader == "dns", let d = rawHeaderDomain, !d.isEmpty {
                                hs["value"] = d
                            }
                            udpMasks.append(["type": "mkcp-legacy", "settings": hs])
                        }
                    }
                    // Always append mKCP payload encryption (AES-128-GCM if seed set, or original checksum if empty)
                    var cs: [String: Any] = [:]
                    if let s = rawSeed, !s.isEmpty {
                        cs["value"] = s
                    }
                    udpMasks.append(["type": "mkcp-legacy", "settings": cs])
                    fm["udp"] = udpMasks
                    stream["finalmask"] = fm
                }
            }

            if var hy = stream["hysteriaSettings"] as? [String: Any] {
                if hy["version"] == nil {
                    hy["version"] = 2
                }
                let legacyUp = (hy["up"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let legacyDown = (hy["down"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                hy.removeValue(forKey: "up")
                hy.removeValue(forKey: "down")
                stream["hysteriaSettings"] = hy
                if !legacyUp.isEmpty || !legacyDown.isEmpty {
                    var fm = (stream["finalmask"] as? [String: Any]) ?? [:]
                    var qp = (fm["quicParams"] as? [String: Any]) ?? [:]
                    qp["congestion"] = (qp["congestion"] as? String) ?? "brutal"
                    if !legacyUp.isEmpty && qp["brutalUp"] == nil {
                        qp["brutalUp"] = normalizeBandwidthToken(legacyUp)
                    }
                    if !legacyDown.isEmpty && qp["brutalDown"] == nil {
                        qp["brutalDown"] = normalizeBandwidthToken(legacyDown)
                    }
                    fm["quicParams"] = qp
                    stream["finalmask"] = fm
                }
            }

            // Xray-core v26.12.31 (#7531) replaced legacy `sudoku` finalmask with unified `tsudoku` (TCP + UDP)
            // and requires non-empty `mode` on `udphop`.
            if var fm = stream["finalmask"] as? [String: Any] {
                var didUpgradeMask = false
                for maskKey in ["tcp", "udp"] {
                    if var masks = fm[maskKey] as? [[String: Any]] {
                        var maskListChanged = false
                        for idx in masks.indices {
                            let mType = ((masks[idx]["type"] as? String) ?? "").lowercased()
                            if mType == "sudoku" {
                                masks[idx]["type"] = "tsudoku"
                                maskListChanged = true
                                didUpgradeMask = true
                            } else if mType == "udphop" {
                                var ms = (masks[idx]["settings"] as? [String: Any]) ?? [:]
                                if ((ms["mode"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    ms["mode"] = "intervalLocal,intervalRemote"
                                    masks[idx]["settings"] = ms
                                    maskListChanged = true
                                    didUpgradeMask = true
                                }
                            }
                        }
                        if maskListChanged {
                            fm[maskKey] = masks
                        }
                    }
                }
                if didUpgradeMask {
                    stream["finalmask"] = fm
                }
            }
            out["streamSettings"] = stream
        }

        return out
    }

    public static func normalizeBandwidthToken(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.allSatisfy({ $0.isNumber || $0 == "." }) {
            return "\(trimmed)mbps"
        }
        return trimmed
    }

    public static func normalizeFullConfigForXray26(_ rawConfig: [String: Any]) -> [String: Any] {
        var root = rawConfig
        if let outs = root["outbounds"] as? [[String: Any]] {
            root["outbounds"] = outs.map { normalizeOutboundForXray26($0) }
        }
        return root
    }

    /// Normalizes a single outbound JSON (plus any referenced `chain-hop-<UUID>` helper outbounds) or full JSON config.
    public static func makeOfficialPingConfigJSON(
        from rawNodeJSON: String,
        isFullConfig: Bool = false,
        supplementalOutbounds: [[String: Any]] = []
    ) -> String? {
        guard let data = rawNodeJSON.data(using: .utf8),
              let jsonObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // Reject custom multi-engine wrapper envelopes (TUIC, AnyTLS, SSH, ShadowTLS, OpenVPN, Tor, IPSec)
        if jsonObj["superrayEngine"] != nil {
            return nil
        }

        if isFullConfig || jsonObj["outbounds"] != nil {
            let normalizedRoot = normalizeFullConfigForXray26(jsonObj)
            if var outbounds = normalizedRoot["outbounds"] as? [[String: Any]], !outbounds.isEmpty {
                for i in outbounds.indices {
                    if outbounds[i]["tag"] == nil {
                        let alias = (outbounds[i]["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        outbounds[i]["tag"] = (alias?.isEmpty == false) ? alias! : "proxy-\(i)"
                    }
                    outbounds[i].removeValue(forKey: "name")
                }
                var root = normalizedRoot
                root["outbounds"] = outbounds
                if let outData = try? JSONSerialization.data(withJSONObject: root, options: [.withoutEscapingSlashes]) {
                    return String(data: outData, encoding: .utf8)
                }
            }
            return rawNodeJSON
        }

        var sanitized = normalizeOutboundForXray26(jsonObj)
        let existingTag = (sanitized["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if existingTag.isEmpty {
            let legacyName = (sanitized["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            sanitized["tag"] = legacyName.isEmpty ? "proxy" : legacyName
        }
        sanitized.removeValue(forKey: "name")

        var combinedOutbounds: [[String: Any]] = [sanitized]
        if !supplementalOutbounds.isEmpty {
            combinedOutbounds.append(contentsOf: supplementalOutbounds.map { normalizeOutboundForXray26($0) })
        }
        let wrapper: [String: Any] = ["outbounds": combinedOutbounds]
        guard let outData = try? JSONSerialization.data(withJSONObject: wrapper, options: [.withoutEscapingSlashes]) else {
            return nil
        }
        return String(data: outData, encoding: .utf8)
    }

    // MARK: - Official Xray-core HTTPS 443 `CONNECT` 2-Pass Warm-Stream 1-RTT Probe Engine

    /// Measures real 1-RTT Xray proxy round-trip latency over Port 443 HTTPS (`https://www.gstatic.com/generate_204`,
    /// with automatic fallback to `https://cp.cloudflare.com/generate_204` if an exit node rate-limits Google):
    /// 1) Boots a real `Xray-core` instance routing local HTTP `CONNECT` proxy ports `p_i -> outbound_i`,
    /// 2) Pass 1 warms up the full Xray tunnel (VLESS/VMess/Trojan/SS/Hysteria2/Reality/WS) + TLS 1.3 / HTTP/2 session,
    /// 3) Pass 2 immediately sends a lightweight `GET` over that SAME live keep-alive stream to capture exact 1-RTT delay!
    public static func pingOutbounds(
        _ outboundJsonList: [String],
        url: String = "https://www.gstatic.com/generate_204",
        timeoutSeconds: Int = 5
    ) async throws -> [LibXrayPingOutcome] {
        guard !outboundJsonList.isEmpty else { return [] }
        let clampedTimeout = max(3, min(timeoutSeconds, 15))
        let assetDir = geodataAssetDirPath
        var allOutcomes: [LibXrayPingOutcome] = []
        let chunkSize = 5
        var start = 0

        while start < outboundJsonList.count {
            try Task.checkCancellation()
            let end = min(start + chunkSize, outboundJsonList.count)
            let slice = Array(outboundJsonList[start..<end])
            let runningInProcess = await isXrayRunning()

            #if os(macOS)
            if runningInProcess {
                if let workerOutcomes = try? await Task.detached(priority: .userInitiated, operation: {
                    try runWarmProbeInWorkerProcess(
                        slice,
                        url: url,
                        timeoutSeconds: clampedTimeout,
                        assetDir: assetDir
                    )
                }).value, workerOutcomes.count == slice.count {
                    allOutcomes.append(contentsOf: workerOutcomes)
                } else {
                    // Fallback to isolated raw pingBatch worker if needed
                    let configs: [[String: Any]] = slice.map { ["xrayJson": $0] }
                    let data = try await invokeAsync(
                        method: "pingBatch",
                        payload: ["configs": configs, "timeout": clampedTimeout, "url": url],
                        useIsolatedWorkerIfCoreBusy: true
                    )
                    allOutcomes.append(contentsOf: parsePingBatchData(data, expectedCount: slice.count))
                }
            } else {
                let chunkResult = await executeWarmXrayBatchAsync(
                    slice,
                    url: url,
                    timeoutSeconds: clampedTimeout,
                    assetDir: assetDir
                )
                allOutcomes.append(contentsOf: chunkResult)
            }
            #else
            if !runningInProcess {
                let chunkResult = await executeWarmXrayBatchAsync(
                    slice,
                    url: url,
                    timeoutSeconds: clampedTimeout,
                    assetDir: assetDir
                )
                allOutcomes.append(contentsOf: chunkResult)
            } else {
                let configs: [[String: Any]] = slice.map { ["xrayJson": $0] }
                let data = try await invokeAsync(
                    method: "pingBatch",
                    payload: ["configs": configs, "timeout": clampedTimeout, "url": url]
                )
                allOutcomes.append(contentsOf: parsePingBatchData(data, expectedCount: slice.count))
            }
            #endif

            start = end
        }
        return allOutcomes
    }

    private static func parsePingBatchData(_ data: [String: Any], expectedCount: Int) -> [LibXrayPingOutcome] {
        let results = (data["results"] as? [[String: Any]]) ?? []
        guard results.count == expectedCount else {
            return (0..<expectedCount).map { _ in
                LibXrayPingOutcome(success: false, delayMs: nil, error: "测速返回结果不匹配")
            }
        }
        return results.map { item in
            let ok = (item["success"] as? Bool) ?? false
            let rawDelay = (item["delay"] as? Int) ?? (item["delay"] as? NSNumber)?.intValue
            let err = item["error"] as? String
            if ok, let rawDelay, rawDelay > 0 && rawDelay < 10_000 {
                return LibXrayPingOutcome(success: true, delayMs: rawDelay, error: nil)
            }
            let message = (err?.isEmpty == false) ? err! : (rawDelay == 11_000 ? "测速超时" : "连接不可达")
            return LibXrayPingOutcome(success: false, delayMs: nil, error: message)
        }
    }

    /// Runs a multi-port `Xray-core` HTTP `CONNECT` proxy topology and probes all ports concurrently with 2-pass warm `URLSession`.
    private static func executeWarmXrayBatchAsync(
        _ sliceJSONs: [String],
        url: String,
        timeoutSeconds: Int,
        assetDir: String
    ) async -> [LibXrayPingOutcome] {
        var singleOutbounds: [(index: Int, dict: [String: Any])] = []
        var complexFallbackIndices: [Int] = []

        for (idx, raw) in sliceJSONs.enumerated() {
            if let data = raw.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let outs = obj["outbounds"] as? [[String: Any]],
               outs.count == 1,
               obj["inbounds"] == nil,
               obj["routing"] == nil {
                singleOutbounds.append((idx, outs[0]))
            } else {
                complexFallbackIndices.append(idx)
            }
        }

        var finalOutcomes = Array(
            repeating: LibXrayPingOutcome(success: false, delayMs: nil, error: "测速超时"),
            count: sliceJSONs.count
        )

        if !singleOutbounds.isEmpty {
            if let batchResults = await tryBootAndProbeOutboundGroup(
                items: singleOutbounds.map(\.dict),
                url: url,
                timeoutSeconds: timeoutSeconds,
                assetDir: assetDir
            ) {
                var unresolvedSlots: [Int] = []
                for (slot, res) in batchResults.enumerated() where slot < singleOutbounds.count {
                    finalOutcomes[singleOutbounds[slot].index] = res
                    if !res.success {
                        unresolvedSlots.append(slot)
                    }
                }
                // Automatic in-memory Go `pingBatch` fallback for any node where local loopback `URLSession` could not complete
                if !unresolvedSlots.isEmpty {
                    let fallbackJSONs = unresolvedSlots.map { sliceJSONs[singleOutbounds[$0].index] }
                    let cgoFallback = await runCGoPingBatchFallback(
                        jsons: fallbackJSONs,
                        url: url,
                        timeoutSeconds: timeoutSeconds
                    )
                    for (offset, slot) in unresolvedSlots.enumerated() where offset < cgoFallback.count {
                        if cgoFallback[offset].success {
                            finalOutcomes[singleOutbounds[slot].index] = cgoFallback[offset]
                        }
                    }
                }
            } else {
                // Fault isolation: if 1 malformed node prevented the 5-node topology from booting, test each node individually!
                for item in singleOutbounds {
                    if let singleRes = await tryBootAndProbeOutboundGroup(
                        items: [item.dict],
                        url: url,
                        timeoutSeconds: timeoutSeconds,
                        assetDir: assetDir
                    )?.first {
                        finalOutcomes[item.index] = singleRes
                    } else if let cgoRes = await runCGoPingBatchFallback(
                        jsons: [sliceJSONs[item.index]],
                        url: url,
                        timeoutSeconds: timeoutSeconds
                    ).first {
                        finalOutcomes[item.index] = cgoRes
                    }
                }
            }
        }

        if !complexFallbackIndices.isEmpty {
            let complexJSONs = complexFallbackIndices.map { sliceJSONs[$0] }
            let complexRes = await runCGoPingBatchFallback(
                jsons: complexJSONs,
                url: url,
                timeoutSeconds: timeoutSeconds
            )
            for (offset, origIdx) in complexFallbackIndices.enumerated() where offset < complexRes.count {
                finalOutcomes[origIdx] = complexRes[offset]
            }
        }

        return finalOutcomes
    }

    private static func tryBootAndProbeOutboundGroup(
        items: [[String: Any]],
        url: String,
        timeoutSeconds: Int,
        assetDir: String
    ) async -> [LibXrayPingOutcome]? {
        guard !items.isEmpty else { return [] }

        let portData = try? await Task.detached(priority: .userInitiated) {
            try invokeSync([
                "apiVersion": apiVersion,
                "method": "getFreePorts",
                "payload": ["count": items.count],
            ])
        }.value
        let ports = extractIntArray(portData?["ports"])
        guard ports.count == items.count else { return nil }

        var inbounds: [[String: Any]] = []
        var outbounds: [[String: Any]] = []
        var rules: [[String: Any]] = []

        for (slot, rawDict) in items.enumerated() {
            let inTag = "superray-probe-in-\(slot)"
            let outTag = "superray-probe-out-\(slot)"
            inbounds.append([
                "tag": inTag,
                "listen": "127.0.0.1",
                "port": ports[slot],
                "protocol": "http",
                "settings": [:],
                "sniffing": [
                    "enabled": true,
                    "destOverride": ["http", "tls", "quic"],
                ],
            ])
            var outDict = rawDict
            outDict["tag"] = outTag
            outDict.removeValue(forKey: "name")
            outbounds.append(outDict)
            rules.append([
                "type": "field",
                "inboundTag": [inTag],
                "outboundTag": outTag,
            ])
        }

        var topology: [String: Any] = [
            "log": ["loglevel": "none"],
            "inbounds": inbounds,
            "outbounds": outbounds,
            "routing": [
                "domainStrategy": "AsIs",
                "rules": rules,
            ],
        ]
        if !assetDir.isEmpty {
            topology["env"] = [
                "xray.location.asset": assetDir,
                "xray.location.cert": assetDir,
            ]
        }

        guard let cfgData = try? JSONSerialization.data(withJSONObject: topology, options: [.withoutEscapingSlashes]),
              let cfgString = String(data: cfgData, encoding: .utf8) else {
            return nil
        }

        await probeGate.acquire()

        let booted = await Task.detached(priority: .userInitiated) { () -> Bool in
            (try? invokeSync([
                "apiVersion": apiVersion,
                "method": "runXray",
                "payload": ["xrayJson": cfgString],
            ])) != nil
        }.value

        if !booted {
            await probeGate.release()
            return nil
        }

        // Wait briefly until local listener ports accept connections (typically < 10ms)
        await waitUntilPortsListening(ports: ports, maxWaitMs: 300)

        let results = await withTaskGroup(of: (Int, LibXrayPingOutcome).self) { group in
            for (slot, proxyPort) in ports.enumerated() {
                group.addTask {
                    let res = await probeURLSessionWarm2Pass(
                        httpProxyPort: proxyPort,
                        primaryURLString: url,
                        timeoutSeconds: timeoutSeconds
                    )
                    return (slot, res)
                }
            }
            var ordered = Array(
                repeating: LibXrayPingOutcome(success: false, delayMs: nil, error: "测速超时"),
                count: ports.count
            )
            for await (slot, outcome) in group where slot < ordered.count {
                ordered[slot] = outcome
            }
            return ordered
        }

        await Task.detached(priority: .userInitiated) {
            _ = try? invokeSync([
                "apiVersion": apiVersion,
                "method": "stopXray",
            ])
        }.value
        await probeGate.release()

        return results
    }

    private static func runCGoPingBatchFallback(
        jsons: [String],
        url: String,
        timeoutSeconds: Int
    ) async -> [LibXrayPingOutcome] {
        let configs: [[String: Any]] = jsons.map { ["xrayJson": $0] }
        let req: [String: Any] = [
            "apiVersion": apiVersion,
            "method": "pingBatch",
            "payload": [
                "configs": configs,
                "timeout": timeoutSeconds,
                "url": url,
            ],
        ]
        guard let data = try? await Task.detached(priority: .userInitiated, operation: {
            try invokeSync(req)
        }).value else {
            return jsons.map { _ in LibXrayPingOutcome(success: false, delayMs: nil, error: "连接不可达") }
        }
        return parsePingBatchData(data, expectedCount: jsons.count)
    }

    private static func waitUntilPortsListening(ports: [Int], maxWaitMs: Int) async {
        guard let firstPort = ports.first, (1...65535).contains(firstPort) else { return }
        let steps = max(1, maxWaitMs / 15)
        for _ in 0..<steps {
            let ready = await Task.detached(priority: .userInitiated) {
                isLoopbackPortReady(UInt16(firstPort))
            }.value
            if ready { return }
            try? await Task.sleep(nanoseconds: 15_000_000)
        }
    }

    private static func isLoopbackPortReady(_ port: UInt16) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)

        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return rc == 0
    }

    /// 2-Pass `URLSession` Warm Keep-Alive Probe (Works identically over Xray local HTTP `CONNECT` proxy port
    /// OR over iOS/iPadOS active `PacketTunnel` `utun` when `httpProxyPort == nil`!):
    /// - Pass 1 establishes the real Xray tunnel + TLS 1.3 / HTTP/2 session and verifies HTTP 2xx/3xx reachability
    ///   (automatically falling back to `https://cp.cloudflare.com/generate_204` if Google `gstatic` is blocked on that exit IP).
    /// - Pass 2 immediately sends a lightweight `GET` over that SAME live keep-alive stream to measure pure 1-RTT latency!
    public static func probeURLSessionWarm2Pass(
        httpProxyPort: Int?,
        primaryURLString: String,
        timeoutSeconds: Int
    ) async -> LibXrayPingOutcome {
        let cleanPrimary = primaryURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "https://www.gstatic.com/generate_204"
            : primaryURLString.trimmingCharacters(in: .whitespacesAndNewlines)

        var candidateURLs: [String] = [cleanPrimary]
        let cfFallback = "https://cp.cloudflare.com/generate_204"
        let gstaticHTTPS = "https://www.gstatic.com/generate_204"
        if cleanPrimary.lowercased() != gstaticHTTPS {
            candidateURLs.append(gstaticHTTPS)
        }
        if cleanPrimary.lowercased() != cfFallback && cleanPrimary.lowercased() != "https://cp.cloudflare.com/" {
            candidateURLs.append(cfFallback)
        }

        let timeout = TimeInterval(max(3, min(15, timeoutSeconds)))
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.waitsForConnectivity = false

        if let port = httpProxyPort, port > 0, let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) {
            // CRITICAL: On iOS, `connectionProxyDictionary["HTTPSProxy"]` is `CF_AVAILABLE(10_6, NA)` (ignored by iOS CFNetwork!).
            // `ProxyConfiguration(httpCONNECTProxy:)` (`Network.framework`) works natively on BOTH iOS 17–27 and macOS 14–27,
            // routing 100% of HTTPS 443 `CONNECT` traffic through our local Xray-core listener!
            let loopbackEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: nwPort)
            config.proxyConfigurations = [ProxyConfiguration(httpCONNECTProxy: loopbackEndpoint)]
        }

        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var lastErrorMsg = "连接不可达"

        for candidate in candidateURLs {
            guard let targetURL = URL(string: candidate) else { continue }
            var req = URLRequest(url: targetURL)
            req.httpMethod = "GET"
            req.timeoutInterval = timeout
            req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

            // Pass 1: Establish Xray tunnel + TLS 1.3 / HTTP/2 stream
            let tCold = DispatchTime.now().uptimeNanoseconds
            do {
                let (_, resp1) = try await session.data(for: req)
                let coldMs = max(1, Int((DispatchTime.now().uptimeNanoseconds - tCold) / 1_000_000))
                if let http1 = resp1 as? HTTPURLResponse, !(200..<400).contains(http1.statusCode) {
                    lastErrorMsg = "HTTP \(http1.statusCode)"
                    continue
                }

                // Pass 2: Measure pure 1-RTT latency over the live keep-alive Xray stream!
                let tWarm1 = DispatchTime.now().uptimeNanoseconds
                if let (_, resp2) = try? await session.data(for: req),
                   (resp2 as? HTTPURLResponse).map({ (200..<400).contains($0.statusCode) }) ?? true {
                    var bestWarmMs = max(1, Int((DispatchTime.now().uptimeNanoseconds - tWarm1) / 1_000_000))

                    // Quick 2nd warm sample to eliminate single-packet Wi-Fi jitter
                    let tWarm2 = DispatchTime.now().uptimeNanoseconds
                    if let (_, resp3) = try? await session.data(for: req),
                       (resp3 as? HTTPURLResponse).map({ (200..<400).contains($0.statusCode) }) ?? true {
                        let warm2Ms = max(1, Int((DispatchTime.now().uptimeNanoseconds - tWarm2) / 1_000_000))
                        bestWarmMs = min(bestWarmMs, warm2Ms)
                    }
                    return LibXrayPingOutcome(success: true, delayMs: min(coldMs, bestWarmMs), error: nil)
                }

                return LibXrayPingOutcome(success: true, delayMs: coldMs, error: nil)
            } catch {
                lastErrorMsg = error.localizedDescription
            }
        }

        return LibXrayPingOutcome(success: false, delayMs: nil, error: lastErrorMsg)
    }

    // MARK: - GeoData & Runtime Config Helpers

    public static func countGeoData(name: String, geoType: String, datDir: String) async -> Int? {
        let outputJSONURL = URL(fileURLWithPath: datDir, isDirectory: true)
            .appendingPathComponent("\(name).json")
        let existedBefore = FileManager.default.fileExists(atPath: outputJSONURL.path)
        do {
            let data = try await invokeAsync(
                method: "countGeoData",
                payload: [
                    "name": name,
                    "geoType": geoType,
                    "datDir": datDir,
                ]
            )
            defer {
                if !existedBefore {
                    try? FileManager.default.removeItem(at: outputJSONURL)
                }
            }
            if let categories = data["categoryCount"] as? Int, categories > 0 {
                return categories
            }
            if let rules = data["ruleCount"] as? Int, rules > 0 {
                return rules
            }
            if let list = data["categories"] as? [Any], !list.isEmpty {
                return list.count
            }
            if let codes = data["codes"] as? [Any], !codes.isEmpty {
                return codes.count
            }
            // libXray v26+ emits `<datDir>/<name>.json` with `{"codes":[{"code":"...","ruleCount":N},...]}`
            if let fileData = try? Data(contentsOf: outputJSONURL),
               let jsonObj = (try? JSONSerialization.jsonObject(with: fileData)) as? [String: Any] {
                if let codes = jsonObj["codes"] as? [Any], !codes.isEmpty {
                    return codes.count
                }
                if let categories = jsonObj["categories"] as? [Any], !categories.isEmpty {
                    return categories.count
                }
            }
            return nil
        } catch {
            if !existedBefore {
                try? FileManager.default.removeItem(at: outputJSONURL)
            }
            return nil
        }
    }

    public static func makeRunXrayInvokeText(xrayJson: String) throws -> String {
        let req: [String: Any] = [
            "apiVersion": apiVersion,
            "method": "runXray",
            "payload": ["xrayJson": xrayJson],
        ]
        let data = try JSONSerialization.data(
            withJSONObject: req,
            options: [.withoutEscapingSlashes]
        )
        guard let text = String(data: data, encoding: .utf8) else {
            throw LibXrayBridgeError.invalidUTF8
        }
        return text
    }
}
