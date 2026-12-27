import Foundation

public enum SubscriptionImportError: LocalizedError {
    case invalidURL
    case emptyContent
    case httpFailure(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return tr("订阅链接不是有效的 HTTP/HTTPS 地址。")
        case .emptyContent:
            return tr("订阅返回内容为空，请检查链接或密钥。")
        case let .httpFailure(code):
            return trFormat("订阅请求失败（HTTP %d）。", code)
        }
    }
}

public struct SubscriptionFetchOutcome: Sendable {
    public let updatedSource: SubscriptionSource
    public let nodes: [ServerNode]
}

public enum SubscriptionService {
    /// Parses share links (`vless://`, `vmess://`, `trojan://`, `ss://`, `hysteria2://`, `wireguard://`,
    /// `tuic://`, `anytls://`, `ssh://`), OpenVPN `.ovpn` files, Base64 subscriptions, or full JSON into `[ServerNode]`.
    public static func parseImportContent(
        _ rawText: String,
        ageSecretKey: String? = nil,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackName: String = "导入配置"
    ) async throws -> [ServerNode] {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SubscriptionImportError.emptyContent
        }

        // 1. Direct OpenVPN `.ovpn` or WireGuard `.conf` file / text import
        if looksLikeOpenVPNConfig(trimmed) {
            let ovpnNode = try buildOpenVPNServerNode(
                rawOVPNText: trimmed,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackName: fallbackName
            )
            return [ovpnNode]
        }
        if looksLikeWireGuardConf(trimmed),
           let wgNode = try buildWireGuardConfServerNode(
               rawConfText: trimmed,
               subscriptionID: subscriptionID,
               groupName: groupName,
               fallbackName: fallbackName
           ) {
            return [wgNode]
        }

        let isAlreadyPlaintext = trimmed.hasPrefix("{")
            || trimmed.hasPrefix("[")
            || trimmed.contains("://")
        var decodedCandidate: String? = nil
        if !isAlreadyPlaintext {
            let compactB64 = trimmed.components(separatedBy: .whitespacesAndNewlines).joined()
            if let swiftB64 = decodeFlexibleBase64String(compactB64)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !swiftB64.isEmpty,
               (swiftB64.contains("://")
                || swiftB64.hasPrefix("{")
                || swiftB64.hasPrefix("[")
                || looksLikeOpenVPNConfig(swiftB64)
                || looksLikeWireGuardConf(swiftB64)
                || looksLikeClashProxiesYAML(swiftB64)) {
                decodedCandidate = swiftB64
            } else if let xrayDecoded = (try? await LibXrayBridge.decodeSubscriptionText(
                trimmed,
                ageSecretKey: ageSecretKey
            ))?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !xrayDecoded.isEmpty,
                      xrayDecoded != trimmed {
                let maybeNestedB64 = xrayDecoded.components(separatedBy: .whitespacesAndNewlines).joined()
                if !xrayDecoded.contains("://"),
                   !xrayDecoded.hasPrefix("{"),
                   let unwrapped = decodeFlexibleBase64String(maybeNestedB64)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   unwrapped.contains("://") || unwrapped.hasPrefix("{") {
                    decodedCandidate = unwrapped
                } else {
                    decodedCandidate = xrayDecoded
                }
            }
        }
        let plaintext = (decodedCandidate?.isEmpty == false) ? decodedCandidate! : trimmed

        if looksLikeOpenVPNConfig(plaintext) {
            let ovpnNode = try buildOpenVPNServerNode(
                rawOVPNText: plaintext,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackName: fallbackName
            )
            return [ovpnNode]
        }

        // 1b. Direct WireGuard `[Interface] / [Peer]` `.conf` file import
        if looksLikeWireGuardConf(plaintext),
           let wgNode = try buildWireGuardConfServerNode(
               rawConfText: plaintext,
               subscriptionID: subscriptionID,
               groupName: groupName,
               fallbackName: fallbackName
           ) {
            return [wgNode]
        }

        // 1c. Direct Clash / Clash.Meta (Mihomo) YAML `proxies:` subscription import
        if looksLikeClashProxiesYAML(plaintext) {
            let clashNodes = try parseClashProxiesYAML(
                plaintext,
                subscriptionID: subscriptionID,
                groupName: groupName
            )
            if !clashNodes.isEmpty {
                return clashNodes
            }
        }

        // 2. Direct SuperRay Multi-Engine JSON Envelope (`extraCore` / `torOnion` / `openVPN` / `appleIKEv2` / `appleCiscoIPSec` / `systemL2TP`)
        if plaintext.hasPrefix("{"),
           MultiEngineEnvelopeParser.detectEngine(from: plaintext) != .xray,
           let multiNode = try buildNodeFromMultiEngineJSON(
               plaintext,
               subscriptionID: subscriptionID,
               groupName: groupName,
               fallbackName: fallbackName
           ) {
            return [multiNode]
        }

        // 2b. Direct `sing-box` JSON subscription (`outbounds` / `endpoints` with `type` + `server` + `server_port`)
        if (plaintext.hasPrefix("{") || plaintext.hasPrefix("[")),
           let singBoxNodes = try parseSingBoxJSONIfPresent(
               plaintext,
               subscriptionID: subscriptionID,
               groupName: groupName
           ),
           !singBoxNodes.isEmpty {
            return singBoxNodes
        }

        // 3. Complete standalone Xray JSON configuration (with routing / inbounds / dns)
        if plaintext.hasPrefix("{"),
           let data = plaintext.data(using: .utf8),
           let rawJsonObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           rawJsonObj["outbounds"] is [[String: Any]],
           (rawJsonObj["routing"] != nil || rawJsonObj["inbounds"] != nil || rawJsonObj["dns"] != nil) {
            let jsonObj = LibXrayBridge.normalizeFullConfigForXray26(rawJsonObj)
            let prettyData = try JSONSerialization.data(
                withJSONObject: jsonObj,
                options: [.prettyPrinted, .withoutEscapingSlashes]
            )
            let prettyText = String(data: prettyData, encoding: .utf8) ?? plaintext
            let remarks = (jsonObj["remarks"] as? String)
                ?? (jsonObj["name"] as? String)
                ?? fallbackName
            return [
                ServerNode(
                    name: remarks,
                    kind: .rawFullConfig,
                    protocolName: "RAW JSON",
                    address: "完整拓扑配置",
                    port: 0,
                    transport: "TUN",
                    security: "CUSTOM",
                    jsonText: prettyText,
                    subscriptionID: subscriptionID,
                    groupName: groupName
                )
            ]
        }

        // 3b. Direct single Xray Outbound JSON object (`{ "protocol": "vless" | "masque" | ... }`)
        if plaintext.hasPrefix("{"),
           let data = plaintext.data(using: .utf8),
           let rawObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let rawProto = (rawObj["protocol"] as? String)?.lowercased(),
           !rawProto.isEmpty, rawProto != "freedom", rawProto != "blackhole", rawProto != "dns" {
            let outbound = LibXrayBridge.normalizeOutboundForXray26(rawObj)
            var node = try ServerNode.fromOutboundDictionary(
                outbound,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackIndex: 1
            )
            if let singleLink = try? await LibXrayBridge.convertOutboundsToShareLinks([outbound]),
               !singleLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                node.shareLink = singleLink.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let fallbackLink = makeFallbackXrayShareLink(forOutbound: outbound, name: node.name) {
                node.shareLink = fallbackLink
            }
            return [node]
        }

        // 4. Separate `tuic://`, `anytls://`, `ssh://` share links from Xray share links so mixed subscriptions import 100% cleanly
        let lines = plaintext
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var parsedNodes: [ServerNode] = []
        var xrayCandidateLines: [String] = []

        if !plaintext.hasPrefix("{") && !plaintext.hasPrefix("[") {
            for (idx, line) in lines.enumerated() {
                let lower = line.lowercased()
                if lower.hasPrefix("tuic://") || lower.hasPrefix("anytls://") || lower.hasPrefix("ssh://") || lower.hasPrefix("shadowtls://") {
                    if let extraNode = parseExtraCoreShareLink(
                        line,
                        subscriptionID: subscriptionID,
                        groupName: groupName,
                        fallbackIndex: idx + 1
                    ) {
                        parsedNodes.append(extraNode)
                    }
                } else if lower.hasPrefix("ss://"),
                          (lower.contains("shadow-tls") || lower.contains("shadowtls")),
                          let stlsNode = parseShadowTLSSSLink(
                              line,
                              subscriptionID: subscriptionID,
                              groupName: groupName,
                              fallbackIndex: idx + 1
                          ) {
                    parsedNodes.append(stlsNode)
                } else if let directOutboundNode = try? parseSupplementalXrayShareLink(
                    line,
                    subscriptionID: subscriptionID,
                    groupName: groupName,
                    fallbackIndex: idx + 1
                ) {
                    parsedNodes.append(directOutboundNode)
                } else {
                    xrayCandidateLines.append(line)
                }
            }
        } else {
            xrayCandidateLines = [plaintext]
        }

        // 5. Standard Xray share links / Base64 subscription / outbound list (with per-line fault isolation if a mixed subscription contains an unknown URI)
        if !xrayCandidateLines.isEmpty {
            let xrayText = xrayCandidateLines.joined(separator: "\n")
            var resolvedOutbounds: [[String: Any]] = []
            if let batchOutbounds = try? await LibXrayBridge.convertShareLinksToOutbounds(
                xrayText,
                ageSecretKey: ageSecretKey
            ) {
                resolvedOutbounds = batchOutbounds
            } else if xrayCandidateLines.count > 1 && !plaintext.hasPrefix("{") && !plaintext.hasPrefix("[") {
                for singleLine in xrayCandidateLines {
                    if let singleOuts = try? await LibXrayBridge.convertShareLinksToOutbounds(
                        singleLine,
                        ageSecretKey: ageSecretKey
                    ) {
                        resolvedOutbounds.append(contentsOf: singleOuts)
                    }
                }
            }

            if !resolvedOutbounds.isEmpty {
                for (idx, rawOutbound) in resolvedOutbounds.enumerated() {
                    let outbound = LibXrayBridge.normalizeOutboundForXray26(rawOutbound)
                    let proto = ((outbound["protocol"] as? String) ?? "").lowercased()
                    if proto == "freedom" || proto == "blackhole" || proto == "dns" {
                        continue
                    }
                    var node = try ServerNode.fromOutboundDictionary(
                        outbound,
                        subscriptionID: subscriptionID,
                        groupName: groupName,
                        fallbackIndex: parsedNodes.count + idx + 1
                    )
                    if let singleLink = try? await LibXrayBridge.convertOutboundsToShareLinks([outbound]),
                       !singleLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        node.shareLink = singleLink.trimmingCharacters(in: .whitespacesAndNewlines)
                    } else if let fallbackLink = makeFallbackXrayShareLink(forOutbound: outbound, name: node.name) {
                        node.shareLink = fallbackLink
                    }
                    parsedNodes.append(node)
                }
            } else if parsedNodes.isEmpty {
                // Surface the underlying LibXray error if nothing else matched
                _ = try await LibXrayBridge.convertShareLinksToOutbounds(
                    xrayText,
                    ageSecretKey: ageSecretKey
                )
            }
        }

        if parsedNodes.isEmpty {
            throw SubscriptionImportError.emptyContent
        }
        return parsedNodes
    }

    // MARK: - Multi-Engine Import Helpers (.ovpn / tuic:// / anytls:// / ssh:// / JSON Envelopes)

    public static func looksLikeOpenVPNConfig(_ text: String) -> Bool {
        guard !text.hasPrefix("{") && !text.hasPrefix("[") else { return false }
        let lower = text.lowercased()
        let hasRemote = lower.contains("\nremote ") || lower.hasPrefix("remote ")
        let hasOVPNMarker = lower.contains("<ca>")
            || lower.contains("dev tun")
            || lower.contains("\nclient")
            || lower.hasPrefix("client")
            || lower.contains("<tls-crypt>")
            || lower.contains("<tls-auth>")
        return hasRemote && hasOVPNMarker
    }

    public static func buildOpenVPNServerNode(
        rawOVPNText: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackName: String = "OpenVPN 节点"
    ) throws -> ServerNode {
        var spec = OpenVPNNodeSpec(rawOVPNText: rawOVPNText)
        let validated = try SuperOpenVPNRuntimeController.compileAndValidateProfile(
            spec: spec,
            profileName: fallbackName
        )
        spec.remoteHost = validated.host
        spec.remotePort = validated.port
        spec.transportProtocol = validated.proto

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let jsonData = try encoder.encode(spec)
        let jsonText = String(data: jsonData, encoding: .utf8) ?? "{}"
        let cleanTitle = (fallbackName == "导入配置" || fallbackName.isEmpty)
            ? "OpenVPN · \(validated.host)"
            : fallbackName

        return ServerNode(
            name: cleanTitle,
            kind: .outbound,
            protocolName: "OPENVPN",
            address: validated.host,
            port: validated.port,
            transport: validated.proto,
            security: "TLS",
            jsonText: jsonText,
            subscriptionID: subscriptionID,
            groupName: groupName
        )
    }

    public static func makeShareLink(forExtraCore spec: ExtraCoreNodeSpec, nodeName: String) -> String? {
        let host = spec.server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return nil }
        let bracketedHost = (host.contains(":") && !host.hasPrefix("[")) ? "[\(host)]" : host
        let encodedRemark = nodeName.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? nodeName
        let userAllowed = CharacterSet.urlUserAllowed.subtracting(CharacterSet(charactersIn: ":@/?#"))

        switch spec.proto {
        case .tuic:
            let u = spec.uuid.addingPercentEncoding(withAllowedCharacters: userAllowed) ?? spec.uuid
            let p = spec.password.addingPercentEncoding(withAllowedCharacters: userAllowed) ?? spec.password
            var query: [URLQueryItem] = [
                URLQueryItem(name: "congestion_control", value: spec.congestionControl.isEmpty ? "bbr" : spec.congestionControl),
                URLQueryItem(name: "udp_relay_mode", value: spec.udpRelayMode.isEmpty ? "native" : spec.udpRelayMode),
            ]
            if !spec.sni.isEmpty {
                query.append(URLQueryItem(name: "sni", value: spec.sni))
            }
            if !spec.alpn.isEmpty {
                query.append(URLQueryItem(name: "alpn", value: spec.alpn.joined(separator: ",")))
            }
            if spec.disableSNI {
                query.append(URLQueryItem(name: "disable_sni", value: "1"))
            }
            if spec.skipCertVerify {
                query.append(URLQueryItem(name: "allow_insecure", value: "1"))
            }
            if spec.zeroRTTHandshake {
                query.append(URLQueryItem(name: "reduce_rtt", value: "1"))
            }
            var comps = URLComponents()
            comps.queryItems = query
            let qs = comps.percentEncodedQuery.map { "?\($0)" } ?? ""
            return "tuic://\(u):\(p)@\(bracketedHost):\(spec.port)\(qs)#\(encodedRemark)"

        case .anytls:
            let p = spec.password.addingPercentEncoding(withAllowedCharacters: userAllowed) ?? spec.password
            var query: [URLQueryItem] = []
            if !spec.sni.isEmpty {
                query.append(URLQueryItem(name: "sni", value: spec.sni))
            }
            if !spec.utlsFingerprint.isEmpty {
                query.append(URLQueryItem(name: "fp", value: spec.utlsFingerprint))
            }
            let cleanALPN = spec.alpn.filter { !$0.isEmpty && $0.lowercased() != "h3" }
            if !cleanALPN.isEmpty {
                query.append(URLQueryItem(name: "alpn", value: cleanALPN.joined(separator: ",")))
            }
            if spec.skipCertVerify {
                query.append(URLQueryItem(name: "insecure", value: "1"))
            }
            if spec.minIdleSession > 0 {
                query.append(URLQueryItem(name: "min_idle_session", value: String(spec.minIdleSession)))
            }
            var comps = URLComponents()
            comps.queryItems = query.isEmpty ? nil : query
            let qs = comps.percentEncodedQuery.map { "?\($0)" } ?? ""
            return "anytls://\(p)@\(bracketedHost):\(spec.port)\(qs)#\(encodedRemark)"

        case .ssh:
            // Standard `ssh://` URI cannot carry a PEM private key safely; return nil when PEM key is used
            // so `SuperRayShareCodec` automatically uses the lossless encrypted `.superray` / `e=` package!
            guard spec.sshPrivateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            let u = spec.sshUser.addingPercentEncoding(withAllowedCharacters: userAllowed) ?? spec.sshUser
            if !spec.password.isEmpty {
                let p = spec.password.addingPercentEncoding(withAllowedCharacters: userAllowed) ?? spec.password
                return "ssh://\(u):\(p)@\(bracketedHost):\(spec.port)#\(encodedRemark)"
            }
            return "ssh://\(u)@\(bracketedHost):\(spec.port)#\(encodedRemark)"

        case .shadowtls:
            // Standard SIP002 + SIP003 `plugin=shadow-tls;host=...;passwd=...;version=3` URI
            guard !spec.innerSSPassword.isEmpty, !spec.password.isEmpty else { return nil }
            let method = spec.innerSSMethod.isEmpty ? "2022-blake3-aes-128-gcm" : spec.innerSSMethod
            let userInfoB64 = Data("\(method):\(spec.innerSSPassword)".utf8)
                .base64EncodedString()
                .replacingOccurrences(of: "=", with: "")
            let stlsSNI = spec.sni.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? host : spec.sni.trimmingCharacters(in: .whitespacesAndNewlines)
            let pluginRaw = "shadow-tls;host=\(stlsSNI);passwd=\(spec.password);version=\(max(1, min(3, spec.shadowTLSVersion)))"
            var comps = URLComponents()
            comps.queryItems = [URLQueryItem(name: "plugin", value: pluginRaw)]
            let qs = comps.percentEncodedQuery.map { "/?\($0)" } ?? ""
            return "ss://\(userInfoB64)@\(bracketedHost):\(spec.port)\(qs)#\(encodedRemark)"
        }
    }

    public static func parseExtraCoreShareLink(
        _ rawLine: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackIndex: Int = 1
    ) -> ServerNode? {
        guard let comps = URLComponents(string: rawLine),
              let scheme = comps.scheme?.lowercased(),
              let rawHost = comps.host, !rawHost.isEmpty else {
            return nil
        }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        guard !host.isEmpty else { return nil }

        let remark = (comps.percentEncodedFragment?.removingPercentEncoding ?? comps.fragment ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var params: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            params[item.name.lowercased()] = item.value ?? ""
        }

        let decodedUser = comps.percentEncodedUser?.removingPercentEncoding ?? comps.user ?? ""
        let decodedPass = comps.percentEncodedPassword?.removingPercentEncoding ?? comps.password ?? ""

        var spec: ExtraCoreNodeSpec
        let protocolTitle: String
        let transportTitle: String
        let securityTitle: String

        switch scheme {
        case "tuic":
            var uuid = decodedUser
            var pwd = decodedPass
            if pwd.isEmpty, let colon = uuid.firstIndex(of: ":") {
                pwd = String(uuid[uuid.index(after: colon)...])
                uuid = String(uuid[..<colon])
            }
            let port = comps.port ?? 443
            let sni = params["sni"] ?? params["peer"] ?? host
            let cc = params["congestion_control"] ?? "bbr"
            let udpMode = params["udp_relay_mode"] ?? "native"
            let alpnRaw = params["alpn"] ?? "h3"
            let alpnList = alpnRaw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let insecure = (params["allow_insecure"] == "1" || params["insecure"] == "1" || params["allow_insecure"] == "true")
            let zeroRTT = (params["zero_rtt_handshake"] == "1" || params["reduce_rtt"] == "1")
            let disableSNI = (params["disable_sni"] == "1" || params["disable_sni"] == "true")
            spec = ExtraCoreNodeSpec(
                proto: .tuic,
                server: host,
                port: port,
                uuid: uuid,
                password: pwd,
                congestionControl: cc,
                udpRelayMode: udpMode,
                zeroRTTHandshake: zeroRTT,
                sni: sni,
                disableSNI: disableSNI,
                alpn: alpnList.isEmpty ? ["h3"] : alpnList,
                skipCertVerify: insecure
            )
            protocolTitle = "TUIC V5"
            transportTitle = "QUIC"
            securityTitle = "TLS"

        case "anytls":
            let pwd = decodedPass.isEmpty ? decodedUser : decodedPass
            let port = comps.port ?? 443
            let sni = params["sni"] ?? params["peer"] ?? host
            let fp = params["fp"] ?? params["fingerprint"] ?? "chrome"
            let alpnRaw = params["alpn"] ?? ""
            let alpnList = alpnRaw
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && $0.lowercased() != "h3" }
            let insecure = (params["insecure"] == "1" || params["allow_insecure"] == "1" || params["insecure"] == "true")
            let minIdle = Int(params["min_idle_session"] ?? "0") ?? 0
            spec = ExtraCoreNodeSpec(
                proto: .anytls,
                server: host,
                port: port,
                password: pwd,
                sni: sni,
                alpn: alpnList,
                utlsFingerprint: fp,
                skipCertVerify: insecure,
                minIdleSession: minIdle
            )
            protocolTitle = "ANYTLS"
            transportTitle = "TCP"
            securityTitle = "TLS"

        case "ssh":
            let user = decodedUser.isEmpty ? "root" : decodedUser
            let port = comps.port ?? 22
            spec = ExtraCoreNodeSpec(
                proto: .ssh,
                server: host,
                port: port,
                password: decodedPass,
                sshUser: user
            )
            protocolTitle = "SSH"
            transportTitle = "SSH"
            securityTitle = "SSH-2"

        default:
            return nil
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let jsonData = try? encoder.encode(spec),
              let jsonText = String(data: jsonData, encoding: .utf8),
              let testCfg = try? spec.buildBridgeConfigJSON(listenPort: 24999),
              (try? SuperExtraCoreBridge.validateConfigJSON(testCfg)) != nil else {
            return nil
        }

        let finalName = remark.isEmpty ? "\(protocolTitle) · \(host) #\(fallbackIndex)" : remark
        return ServerNode(
            name: finalName,
            kind: .outbound,
            protocolName: protocolTitle,
            address: host,
            port: spec.port,
            transport: transportTitle,
            security: securityTitle,
            jsonText: jsonText,
            shareLink: rawLine,
            subscriptionID: subscriptionID,
            groupName: groupName
        )
    }

    public static func buildNodeFromMultiEngineJSON(
        _ jsonText: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackName: String = "自定义节点"
    ) throws -> ServerNode? {
        let engine = MultiEngineEnvelopeParser.detectEngine(from: jsonText)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]

        switch engine {
        case .xray:
            return nil

        case .extraCore:
            guard let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: jsonText) else {
                throw XrayCompilerError.invalidNodeJSON(tr("扩展协议参数格式错误"))
            }
            let testCfg = try spec.buildBridgeConfigJSON(listenPort: 24999)
            do {
                try SuperExtraCoreBridge.validateConfigJSON(testCfg)
            } catch {
                throw XrayCompilerError.invalidNodeJSON(error.localizedDescription)
            }
            let pretty = String(data: try encoder.encode(spec), encoding: .utf8) ?? jsonText
            let protoName = spec.proto.displayName.uppercased()
            let transport = spec.proto == .tuic ? "QUIC" : (spec.proto == .ssh ? "SSH" : "TCP")
            let sec = spec.proto == .ssh ? "SSH-2" : "TLS"
            let title = fallbackName.isEmpty ? "\(spec.proto.displayName) · \(spec.server)" : fallbackName
            return ServerNode(
                name: title,
                kind: .outbound,
                protocolName: protoName,
                address: spec.server,
                port: spec.port,
                transport: transport,
                security: sec,
                jsonText: pretty,
                shareLink: makeShareLink(forExtraCore: spec, nodeName: title),
                subscriptionID: subscriptionID,
                groupName: groupName
            )

        case .torOnion:
            guard let spec = MultiEngineEnvelopeParser.decodeTor(from: jsonText) else {
                throw XrayCompilerError.invalidNodeJSON(tr("洋葱路由配置解析失败"))
            }
            let pretty = String(data: try encoder.encode(spec), encoding: .utf8) ?? jsonText
            let title = fallbackName.isEmpty ? tr("Tor 洋葱路由 (.onion)") : fallbackName
            return ServerNode(
                name: title,
                kind: .outbound,
                protocolName: "TOR ONION",
                address: "tor-onion.network",
                port: 9050,
                transport: "ONION",
                security: "3-HOP",
                jsonText: pretty,
                subscriptionID: subscriptionID,
                groupName: groupName
            )

        case .openVPN:
            guard var spec = MultiEngineEnvelopeParser.decodeOpenVPN(from: jsonText) else {
                throw XrayCompilerError.invalidNodeJSON(tr("OpenVPN 配置解析失败"))
            }
            let validated = try SuperOpenVPNRuntimeController.compileAndValidateProfile(
                spec: spec,
                profileName: fallbackName
            )
            spec.remoteHost = validated.host
            spec.remotePort = validated.port
            spec.transportProtocol = validated.proto
            let pretty = String(data: try encoder.encode(spec), encoding: .utf8) ?? jsonText
            let title = fallbackName.isEmpty ? "OpenVPN · \(validated.host)" : fallbackName
            return ServerNode(
                name: title,
                kind: .outbound,
                protocolName: "OPENVPN",
                address: validated.host,
                port: validated.port,
                transport: validated.proto,
                security: "TLS",
                jsonText: pretty,
                subscriptionID: subscriptionID,
                groupName: groupName
            )

        case .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
            guard let spec = MultiEngineEnvelopeParser.decodeNativeSystemVPN(from: jsonText) else {
                throw XrayCompilerError.invalidNodeJSON("企业级 IPsec / L2TP 配置解析失败")
            }
            let cleanHost = spec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanHost.isEmpty else {
                throw XrayCompilerError.invalidNodeJSON("请填写有效的 VPN 服务器地址")
            }
            let pretty = String(data: try encoder.encode(spec), encoding: .utf8) ?? jsonText
            let protoName: String
            let portNum: Int
            switch engine {
            case .appleIKEv2:
                protoName = "IKEV2"
                portNum = 500
            case .appleCiscoIPSec:
                protoName = "CISCO IPSEC"
                portNum = 500
            default:
                protoName = "L2TP/IPSEC"
                portNum = 1701
            }
            let title = fallbackName.isEmpty ? "\(protoName) · \(cleanHost)" : fallbackName
            return ServerNode(
                name: title,
                kind: .outbound,
                protocolName: protoName,
                address: cleanHost,
                port: portNum,
                transport: "UDP",
                security: "IPSEC",
                jsonText: pretty,
                subscriptionID: subscriptionID,
                groupName: groupName
            )
        }
    }

    public static func fetchSubscription(_ source: SubscriptionSource) async throws -> SubscriptionFetchOutcome {
        guard let url = URL(string: source.url.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw SubscriptionImportError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        let ua = source.userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        request.setValue(
            ua.isEmpty ? "SuperRay/1.0" : ua,
            forHTTPHeaderField: "User-Agent"
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            throw SubscriptionImportError.httpFailure(httpResponse.statusCode)
        }

        guard let bodyText = String(data: data, encoding: .utf8), !bodyText.isEmpty else {
            throw SubscriptionImportError.emptyContent
        }

        var updated = source
        updated.lastUpdatedAt = Date()
        updated.lastError = nil

        if let httpResponse = response as? HTTPURLResponse {
            if let remoteTitle = extractRemoteSubscriptionTitle(from: httpResponse),
               !remoteTitle.isEmpty {
                let currentTrimmed = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let urlHost = url.host ?? ""
                if currentTrimmed.isEmpty
                    || currentTrimmed == urlHost
                    || currentTrimmed == tr("订阅源")
                    || currentTrimmed == tr("外部导入订阅") {
                    updated.name = remoteTitle
                }
            }
            if let intervalStr = httpResponse.value(forHTTPHeaderField: "Profile-Update-Interval")?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               let intervalHours = Int(intervalStr),
               (1...168).contains(intervalHours),
               updated.updateIntervalHours == 24 {
                updated.updateIntervalHours = intervalHours
            }
            if let userInfoHeader = httpResponse.value(forHTTPHeaderField: "Subscription-Userinfo") {
                let quota = parseSubscriptionUserInfo(userInfoHeader)
                if let used = quota.used { updated.usedTrafficBytes = used }
                if let total = quota.total { updated.totalTrafficBytes = total }
                if let expire = quota.expire { updated.expireDate = expire }
            }
        }

        let nodes = try await parseImportContent(
            bodyText,
            ageSecretKey: updated.ageSecretKey,
            subscriptionID: updated.id,
            groupName: updated.name,
            fallbackName: updated.name
        )

        return SubscriptionFetchOutcome(updatedSource: updated, nodes: nodes)
    }

    public static func isLikelyRemoteSubscriptionURL(_ rawText: String) -> Bool {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\n"), !trimmed.contains("\r") else { return false }
        let lower = trimmed.lowercased()
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://") else { return false }
        guard let comps = URLComponents(string: trimmed),
              let host = comps.host, !host.isEmpty else {
            return false
        }
        // A credentialed `http(s)://user:pass@host:port#remark` with empty/"/" path and no subscription query is a direct proxy node, NOT a subscription URL
        let hasUserAuth = !(comps.user ?? "").isEmpty || !(comps.password ?? "").isEmpty
        let pathIsBare = comps.path.isEmpty || comps.path == "/"
        if hasUserAuth && pathIsBare && (comps.queryItems ?? []).allSatisfy({
            let k = $0.name.lowercased()
            return k == "sni" || k == "peer" || k == "pcs" || k == "pinsha256" || k == "vcn"
        }) {
            return false
        }
        return true
    }

    private static func extractRemoteSubscriptionTitle(from response: HTTPURLResponse) -> String? {
        if let rawProfileTitle = response.value(forHTTPHeaderField: "Profile-Title")?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawProfileTitle.isEmpty {
            if rawProfileTitle.lowercased().hasPrefix("base64:") {
                let b64 = String(rawProfileTitle.dropFirst("base64:".count))
                if let decoded = decodeFlexibleBase64String(b64)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !decoded.isEmpty {
                    return decoded
                }
            }
            let unescaped = rawProfileTitle.removingPercentEncoding ?? rawProfileTitle
            if !unescaped.isEmpty { return unescaped }
        }
        if let cd = response.value(forHTTPHeaderField: "Content-Disposition") {
            if let range = cd.range(of: "filename*=UTF-8''", options: .caseInsensitive) {
                let tail = cd[range.upperBound...].split(separator: ";").first.map(String.init) ?? ""
                let clean = (tail.removingPercentEncoding ?? tail)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"' \t"))
                    .replacingOccurrences(of: ".yaml", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: ".yml", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: ".json", with: "", options: .caseInsensitive)
                if !clean.isEmpty { return clean }
            }
        }
        return nil
    }

    private static func parseSubscriptionUserInfo(_ header: String) -> (used: Int64?, total: Int64?, expire: Date?) {
        var upload: Int64 = 0
        var download: Int64 = 0
        var hasUsage = false
        var total: Int64?
        var expire: Date?

        let pairs = header.split(separator: ";")
        for pair in pairs {
            let kv = pair.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard kv.count == 2 else { continue }
            switch kv[0].lowercased() {
            case "upload":
                if let val = Int64(kv[1]) {
                    upload = val
                    hasUsage = true
                }
            case "download":
                if let val = Int64(kv[1]) {
                    download = val
                    hasUsage = true
                }
            case "total":
                if let val = Int64(kv[1]), val > 0 {
                    total = val
                }
            case "expire":
                if let ts = TimeInterval(kv[1]), ts > 0 {
                    expire = Date(timeIntervalSince1970: ts)
                }
            default:
                break
            }
        }
        return (hasUsage ? (upload + download) : nil, total, expire)
    }

    // MARK: - Supplemental Official Protocol Parsers & Exporters (V2RayN VMess, WireGuard URI/.conf, SOCKS5, HTTP, ShadowTLS SIP002)

    public static func decodeFlexibleBase64String(_ raw: String) -> String? {
        var clean = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = clean.count % 4
        if rem > 0 {
            clean += String(repeating: "=", count: 4 - rem)
        }
        guard let data = Data(base64Encoded: clean, options: [.ignoreUnknownCharacters]) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeFlexibleBase64Bytes(_ raw: String) -> Data? {
        var clean = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = clean.count % 4
        if rem > 0 {
            clean += String(repeating: "=", count: 4 - rem)
        }
        return Data(base64Encoded: clean, options: [.ignoreUnknownCharacters])
    }

    public static func looksLikeWireGuardConf(_ text: String) -> Bool {
        guard !text.hasPrefix("{") else { return false }
        let lower = text.lowercased()
        return lower.contains("[interface]") && lower.contains("[peer]") && lower.contains("privatekey") && lower.contains("publickey")
    }

    public static func buildWireGuardConfServerNode(
        rawConfText: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackName: String = "WireGuard 节点"
    ) throws -> ServerNode? {
        var section = ""
        var peerSectionIndex = 0
        var privateKey = ""
        var addresses: [String] = []
        var mtu = 1420
        var reserved: [Int] = []
        var peerPublicKey = ""
        var preSharedKey = ""
        var endpoint = ""
        var allowedIPs: [String] = []
        var keepAlive = 0

        for rawLine in rawConfText.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix(";") {
                continue
            }
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                section = trimmed.dropFirst().dropLast().lowercased()
                if section == "peer" {
                    peerSectionIndex += 1
                }
                continue
            }
            let kv = trimmed.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            let key = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
            var val = String(kv[1]).trimmingCharacters(in: .whitespaces)
            if let hashRange = val.range(of: " #") {
                val = String(val[..<hashRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            }

            if section == "interface" {
                switch key {
                case "privatekey":
                    privateKey = val
                case "address":
                    addresses.append(contentsOf: val.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
                case "mtu":
                    if let m = Int(val), (576...9000).contains(m) { mtu = m }
                case "reserved":
                    reserved = parseWireGuardReserved(val)
                default:
                    break
                }
            } else if section == "peer" && peerSectionIndex == 1 {
                switch key {
                case "publickey":
                    peerPublicKey = val
                case "presharedkey":
                    preSharedKey = val
                case "endpoint":
                    endpoint = val
                case "allowedips":
                    allowedIPs = val.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                case "persistentkeepalive":
                    if let ka = Int(val), ka > 0 { keepAlive = ka }
                default:
                    break
                }
            }
        }

        guard !privateKey.isEmpty, !peerPublicKey.isEmpty, !endpoint.isEmpty else {
            return nil
        }

        var peerDict: [String: Any] = [
            "publicKey": peerPublicKey,
            "endpoint": endpoint,
        ]
        if !preSharedKey.isEmpty { peerDict["preSharedKey"] = preSharedKey }
        if keepAlive > 0 { peerDict["keepAlive"] = keepAlive }
        if !allowedIPs.isEmpty { peerDict["allowedIPs"] = allowedIPs }

        var wgSettings: [String: Any] = [
            "secretKey": privateKey,
            "address": addresses.isEmpty ? ["172.16.0.2/32"] : addresses,
            "peers": [peerDict],
            "mtu": mtu,
        ]
        if reserved.count == 3 {
            wgSettings["reserved"] = reserved
        }

        let outbound: [String: Any] = [
            "tag": (fallbackName == "导入配置" || fallbackName.isEmpty) ? "proxy" : fallbackName,
            "protocol": "wireguard",
            "settings": wgSettings,
        ]
        var node = try ServerNode.fromOutboundDictionary(outbound, subscriptionID: subscriptionID, groupName: groupName)
        node.shareLink = makeFallbackXrayShareLink(forOutbound: outbound, name: node.name)
        return node
    }

    private static func parseWireGuardReserved(_ raw: String) -> [Int] {
        let nums = raw.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        if nums.count == 3 && nums.allSatisfy({ (0...255).contains($0) }) {
            return nums
        }
        if let b64 = decodeFlexibleBase64Bytes(raw), b64.count == 3 {
            return b64.map { Int($0) }
        }
        return []
    }

    public static func parseShadowTLSSSLink(
        _ rawLine: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackIndex: Int = 1
    ) -> ServerNode? {
        guard let comps = URLComponents(string: rawLine),
              comps.scheme?.lowercased() == "ss",
              let rawHost = comps.host, !rawHost.isEmpty else {
            return nil
        }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let port = comps.port ?? 443
        let remark = (comps.percentEncodedFragment?.removingPercentEncoding ?? comps.fragment ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Decode SIP002 userinfo (`base64(method:password)` or `method:password`)
        let rawUser = comps.percentEncodedUser?.removingPercentEncoding ?? comps.user ?? ""
        let rawPass = comps.percentEncodedPassword?.removingPercentEncoding ?? comps.password ?? ""
        var ssMethod = ""
        var ssPassword = ""
        if !rawPass.isEmpty {
            ssMethod = rawUser
            ssPassword = rawPass
        } else if let decoded = decodeFlexibleBase64String(rawUser), let colon = decoded.firstIndex(of: ":") {
            ssMethod = String(decoded[..<colon])
            ssPassword = String(decoded[decoded.index(after: colon)...])
        } else if let colon = rawUser.firstIndex(of: ":") {
            ssMethod = String(rawUser[..<colon])
            ssPassword = String(rawUser[rawUser.index(after: colon)...])
        }
        guard !ssMethod.isEmpty, !ssPassword.isEmpty else { return nil }

        var params: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            params[item.name.lowercased()] = item.value ?? ""
        }

        var stlsHost = ""
        var stlsPass = ""
        var stlsVer = 3

        if let pluginStr = params["plugin"], pluginStr.lowercased().contains("shadow-tls") || pluginStr.lowercased().contains("shadowtls") {
            for part in pluginStr.split(separator: ";") {
                let kv = part.split(separator: "=", maxSplits: 1)
                guard kv.count == 2 else { continue }
                let k = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
                let v = String(kv[1]).trimmingCharacters(in: .whitespaces)
                switch k {
                case "host", "sni": stlsHost = v
                case "passwd", "password": stlsPass = v
                case "version", "v": stlsVer = Int(v) ?? 3
                default: break
                }
            }
        } else if let shadowParam = params["shadow-tls"] ?? params["shadowtls"],
                  let jsonStr = decodeFlexibleBase64String(shadowParam),
                  let jsonData = jsonStr.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any] {
            stlsHost = (obj["host"] as? String) ?? (obj["sni"] as? String) ?? ""
            stlsPass = (obj["password"] as? String) ?? (obj["passwd"] as? String) ?? ""
            if let vStr = obj["version"] as? String, let vInt = Int(vStr) {
                stlsVer = vInt
            } else if let vNum = (obj["version"] as? NSNumber)?.intValue {
                stlsVer = vNum
            }
        }

        guard stlsVer == 1 || !stlsPass.isEmpty else { return nil }

        let allowInsecure = ["1", "true", "yes"].contains((params["insecure"] ?? params["allow_insecure"] ?? params["allowinsecure"] ?? "").lowercased())

        let spec = ExtraCoreNodeSpec(
            proto: .shadowtls,
            server: host,
            port: port,
            password: stlsPass,
            sni: stlsHost.isEmpty ? host : stlsHost,
            skipCertVerify: allowInsecure,
            shadowTLSVersion: max(1, min(3, stlsVer)),
            innerSSMethod: ssMethod,
            innerSSPassword: ssPassword
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let jsonData = try? encoder.encode(spec),
              let jsonText = String(data: jsonData, encoding: .utf8),
              let testCfg = try? spec.buildBridgeConfigJSON(listenPort: 24999),
              (try? SuperExtraCoreBridge.validateConfigJSON(testCfg)) != nil else {
            return nil
        }

        let finalName = remark.isEmpty ? "SHADOWTLS V\(spec.shadowTLSVersion) · \(host) #\(fallbackIndex)" : remark
        return ServerNode(
            name: finalName,
            kind: .outbound,
            protocolName: "SHADOWTLS V3",
            address: host,
            port: port,
            transport: "TCP",
            security: "TLS",
            jsonText: jsonText,
            shareLink: rawLine,
            subscriptionID: subscriptionID,
            groupName: groupName
        )
    }

    /// Parses standard share links omitted by Xray v26's built-in converter:
    /// - V2RayN Base64 JSON `vmess://<base64>`
    /// - `wireguard://` & `wg://`
    /// - `socks://`, `socks5://`, `socks5h://`
    /// - `http://user:pass@host:port` / `https://user:pass@host:port`
    public static func parseSupplementalXrayShareLink(
        _ rawLine: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组",
        fallbackIndex: Int = 1
    ) throws -> ServerNode? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // A. V2RayN Base64 JSON `vmess://<base64>` (no `@` before `?`/`#`)
        if lower.hasPrefix("vmess://") {
            let body = String(trimmed.dropFirst("vmess://".count))
            let headPart = body.split(whereSeparator: { $0 == "?" || $0 == "#" }).first.map(String.init) ?? body
            if !headPart.contains("@"),
               let jsonStr = decodeFlexibleBase64String(headPart),
               let jsonData = jsonStr.data(using: .utf8),
               let v2 = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any] {
                guard let outbound = buildOutboundFromV2RayNVMessJSON(v2) else { return nil }
                var node = try ServerNode.fromOutboundDictionary(
                    outbound,
                    subscriptionID: subscriptionID,
                    groupName: groupName,
                    fallbackIndex: fallbackIndex
                )
                node.shareLink = trimmed
                return node
            }
            return nil
        }

        // B. `wireguard://` & `wg://`
        if lower.hasPrefix("wireguard://") || lower.hasPrefix("wg://") {
            guard let comps = URLComponents(string: trimmed),
                  let rawHost = comps.host, !rawHost.isEmpty else {
                return nil
            }
            let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            let port = comps.port ?? 51820
            let privKey = (comps.percentEncodedUser?.removingPercentEncoding ?? comps.user ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var params: [String: String] = [:]
            for item in comps.queryItems ?? [] {
                params[item.name.lowercased()] = item.value ?? ""
            }
            let pubKey = (params["publickey"] ?? params["peer_public_key"] ?? params["pbk"] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !privKey.isEmpty, !pubKey.isEmpty else { return nil }

            let addrRaw = params["address"] ?? params["ip"] ?? "172.16.0.2/32"
            let addrs = addrRaw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let formattedHost = host.contains(":") ? "[\(host)]" : host

            var peer: [String: Any] = [
                "publicKey": pubKey,
                "endpoint": "\(formattedHost):\(port)",
            ]
            if let psk = params["presharedkey"] ?? params["psk"], !psk.isEmpty {
                peer["preSharedKey"] = psk
            }
            if let kaStr = params["keepalive"] ?? params["persistentkeepalive"], let ka = Int(kaStr), ka > 0 {
                peer["keepAlive"] = ka
            }
            if let allowedStr = params["allowedips"], !allowedStr.isEmpty {
                let allowed = allowedStr.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if !allowed.isEmpty { peer["allowedIPs"] = allowed }
            }

            let mtuVal = Int(params["mtu"] ?? "1420") ?? 1420
            var wgSettings: [String: Any] = [
                "secretKey": privKey,
                "address": addrs.isEmpty ? ["172.16.0.2/32"] : addrs,
                "peers": [peer],
                "mtu": max(576, min(9000, mtuVal)),
            ]
            if let resRaw = params["reserved"], !resRaw.isEmpty {
                let res = parseWireGuardReserved(resRaw)
                if res.count == 3 {
                    wgSettings["reserved"] = res
                }
            }

            let remark = (comps.percentEncodedFragment?.removingPercentEncoding ?? comps.fragment ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let outbound: [String: Any] = [
                "tag": remark.isEmpty ? "proxy" : remark,
                "protocol": "wireguard",
                "settings": wgSettings,
            ]
            var node = try ServerNode.fromOutboundDictionary(
                outbound,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackIndex: fallbackIndex
            )
            node.shareLink = trimmed
            return node
        }

        // B2. Official SIP002 (unpadded base64url / padded base64 / user:pass) & Legacy `ss://` (without shadow-tls plugin)
        if lower.hasPrefix("ss://"),
           !lower.contains("shadow-tls"),
           !lower.contains("shadowtls") {
            var normalizedSS = trimmed
            // Legacy full-base64 `ss://BASE64(method:password@host:port)#remark`
            let bodyAndFrag = String(trimmed.dropFirst("ss://".count))
            let parts = bodyAndFrag.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            let beforeFrag = String(parts[0])
            let fragSuffix = parts.count > 1 ? "#\(parts[1])" : ""
            if !beforeFrag.contains("@"),
               let decodedLegacy = decodeFlexibleBase64String(beforeFrag),
               decodedLegacy.contains("@") {
                normalizedSS = "ss://\(decodedLegacy)\(fragSuffix)"
            }

            if let comps = URLComponents(string: normalizedSS),
               let rawHost = comps.host, !rawHost.isEmpty,
               (comps.queryItems?.first(where: { $0.name.lowercased() == "plugin" }) == nil) {
                let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                let port = comps.port ?? 8388
                let rawUser = comps.percentEncodedUser?.removingPercentEncoding ?? comps.user ?? ""
                let rawPass = comps.percentEncodedPassword?.removingPercentEncoding ?? comps.password ?? ""
                var method = ""
                var password = ""
                if !rawPass.isEmpty {
                    method = rawUser
                    password = rawPass
                } else if let decoded = decodeFlexibleBase64String(rawUser),
                          let colon = decoded.firstIndex(of: ":") {
                    method = String(decoded[..<colon])
                    password = String(decoded[decoded.index(after: colon)...])
                } else if let colon = rawUser.firstIndex(of: ":") {
                    method = String(rawUser[..<colon])
                    password = String(rawUser[rawUser.index(after: colon)...])
                }

                if !method.isEmpty && !password.isEmpty {
                    var settings: [String: Any] = [
                        "address": host,
                        "port": port,
                        "method": method,
                        "password": password,
                    ]
                    if let qItems = comps.queryItems {
                        for qi in qItems where qi.name.lowercased() == "uot" {
                            let v = (qi.value ?? "").lowercased()
                            if v == "1" || v == "true" || v == "2" {
                                settings["uot"] = true
                                settings["UoTVersion"] = (v == "1") ? 1 : 2
                            }
                        }
                    }
                    let remark = (comps.percentEncodedFragment?.removingPercentEncoding ?? comps.fragment ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let outbound: [String: Any] = [
                        "tag": remark.isEmpty ? "proxy" : remark,
                        "protocol": "shadowsocks",
                        "settings": settings,
                    ]
                    var node = try ServerNode.fromOutboundDictionary(
                        outbound,
                        subscriptionID: subscriptionID,
                        groupName: groupName,
                        fallbackIndex: fallbackIndex
                    )
                    node.shareLink = trimmed
                    return node
                }
            }
        }

        // B3. Official Hysteria 2 URI Specification (`hysteria2://` & `hy2://`)
        if lower.hasPrefix("hysteria2://") || lower.hasPrefix("hy2://") {
            guard let comps = URLComponents(string: trimmed),
                  let rawHost = comps.host, !rawHost.isEmpty else {
                return nil
            }
            let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            let port = comps.port ?? 443
            let rawUser = comps.percentEncodedUser?.removingPercentEncoding ?? comps.user ?? ""
            let rawPass = comps.percentEncodedPassword?.removingPercentEncoding ?? comps.password ?? ""
            let auth = rawPass.isEmpty ? rawUser : "\(rawUser):\(rawPass)"

            var params: [String: String] = [:]
            for item in comps.queryItems ?? [] {
                params[item.name.lowercased()] = item.value ?? ""
            }

            let sni = (params["sni"] ?? params["peer"] ?? host).trimmingCharacters(in: .whitespacesAndNewlines)
            var tlsDict: [String: Any] = [
                "serverName": sni.isEmpty ? host : sni,
            ]
            if let alpnStr = params["alpn"], !alpnStr.isEmpty {
                let alpns = alpnStr.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                tlsDict["alpn"] = alpns.isEmpty ? ["h3"] : alpns
            } else {
                tlsDict["alpn"] = ["h3"]
            }
            if let pin = (params["pinsha256"] ?? params["pcs"])?.trimmingCharacters(in: .whitespacesAndNewlines), !pin.isEmpty {
                let cleanPin = pin.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "").lowercased()
                tlsDict["pinnedPeerCertSha256"] = cleanPin
            }
            if let vcn = params["vcn"]?.trimmingCharacters(in: .whitespacesAndNewlines), !vcn.isEmpty {
                tlsDict["verifyPeerCertByName"] = vcn
            }

            var finalmask: [String: Any] = [:]
            let upRaw = LibXrayBridge.normalizeBandwidthToken(params["upmbps"] ?? params["up"] ?? "")
            let downRaw = LibXrayBridge.normalizeBandwidthToken(params["downmbps"] ?? params["down"] ?? "")
            if !upRaw.isEmpty || !downRaw.isEmpty {
                var qp: [String: Any] = ["congestion": "brutal"]
                if !upRaw.isEmpty { qp["brutalUp"] = upRaw }
                if !downRaw.isEmpty { qp["brutalDown"] = downRaw }
                finalmask["quicParams"] = qp
            }

            var udpMasks: [[String: Any]] = []
            if (params["obfs"] ?? "").lowercased() == "salamander",
               let obfsPw = params["obfs-password"], !obfsPw.isEmpty {
                udpMasks.append([
                    "type": "salamander",
                    "settings": ["password": obfsPw],
                ])
            }
            let hopPorts = (params["mport"] ?? params["ports"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !hopPorts.isEmpty {
                udpMasks.append([
                    "type": "udphop",
                    "settings": [
                        "remotePorts": hopPorts,
                        "interval": "30",
                        "mode": "intervalLocal,intervalRemote",
                    ],
                ])
            }
            if !udpMasks.isEmpty {
                finalmask["udp"] = udpMasks
            }

            var stream: [String: Any] = [
                "network": "hysteria",
                "security": "tls",
                "hysteriaSettings": [
                    "version": 2,
                    "auth": auth,
                ],
                "tlsSettings": tlsDict,
            ]
            if !finalmask.isEmpty {
                stream["finalmask"] = finalmask
            }

            let remark = (comps.percentEncodedFragment?.removingPercentEncoding ?? comps.fragment ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let outbound: [String: Any] = [
                "tag": remark.isEmpty ? "proxy" : remark,
                "protocol": "hysteria",
                "settings": [
                    "address": host,
                    "port": port,
                    "version": 2,
                ],
                "streamSettings": stream,
            ]
            var node = try ServerNode.fromOutboundDictionary(
                outbound,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackIndex: fallbackIndex
            )
            node.shareLink = trimmed
            return node
        }

        // C. `socks://`, `socks5://`, `socks5h://`, and credentialed `http://user:pass@host:port` / `https://user:pass@host:port`
        let isSocks = lower.hasPrefix("socks://") || lower.hasPrefix("socks5://") || lower.hasPrefix("socks5h://")
        let isCredentialedHTTP = (lower.hasPrefix("http://") || lower.hasPrefix("https://")) && trimmed.contains("@") && (URLComponents(string: trimmed)?.path.isEmpty != false || URLComponents(string: trimmed)?.path == "/")
        if isSocks || isCredentialedHTTP {
            guard let comps = URLComponents(string: trimmed),
                  let rawHost = comps.host, !rawHost.isEmpty else {
                return nil
            }
            let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            let isHTTPS = lower.hasPrefix("https://")
            let defaultPort = isSocks ? 1080 : (isHTTPS ? 443 : 8080)
            let port = comps.port ?? defaultPort

            var user = comps.percentEncodedUser?.removingPercentEncoding ?? comps.user ?? ""
            var pass = comps.percentEncodedPassword?.removingPercentEncoding ?? comps.password ?? ""
            // V2RayN `socks://base64(user:pass)@host:port` format
            if isSocks && pass.isEmpty && !user.isEmpty,
               let decoded = decodeFlexibleBase64String(user),
               let colon = decoded.firstIndex(of: ":") {
                user = String(decoded[..<colon])
                pass = String(decoded[decoded.index(after: colon)...])
            }

            var settings: [String: Any] = [
                "address": host,
                "port": port,
            ]
            if !user.isEmpty || !pass.isEmpty {
                settings["user"] = user
                settings["pass"] = pass
            }

            let remark = (comps.percentEncodedFragment?.removingPercentEncoding ?? comps.fragment ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var outbound: [String: Any] = [
                "tag": remark.isEmpty ? "proxy" : remark,
                "protocol": isSocks ? "socks" : "http",
                "settings": settings,
            ]
            if isHTTPS {
                var params: [String: String] = [:]
                for item in comps.queryItems ?? [] {
                    params[item.name.lowercased()] = item.value ?? ""
                }
                let sni = (params["sni"] ?? params["peer"] ?? host).trimmingCharacters(in: .whitespacesAndNewlines)
                var tlsDict: [String: Any] = ["serverName": sni.isEmpty ? host : sni]
                if let pcs = (params["pcs"] ?? params["pinsha256"])?.trimmingCharacters(in: .whitespacesAndNewlines), !pcs.isEmpty {
                    tlsDict["pinnedPeerCertSha256"] = pcs
                }
                if let vcn = params["vcn"]?.trimmingCharacters(in: .whitespacesAndNewlines), !vcn.isEmpty {
                    tlsDict["verifyPeerCertByName"] = vcn
                }
                outbound["streamSettings"] = [
                    "network": "tcp",
                    "security": "tls",
                    "tlsSettings": tlsDict,
                ]
            }

            var node = try ServerNode.fromOutboundDictionary(
                outbound,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackIndex: fallbackIndex
            )
            node.shareLink = trimmed
            return node
        }

        return nil
    }

    private static func buildOutboundFromV2RayNVMessJSON(_ v2: [String: Any]) -> [String: Any]? {
        let host = ((v2["add"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let id = ((v2["id"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let port: Int = {
            if let pInt = (v2["port"] as? NSNumber)?.intValue { return pInt }
            if let pStr = v2["port"] as? String, let p = Int(pStr.trimmingCharacters(in: .whitespaces)) { return p }
            return 443
        }()
        guard !host.isEmpty, !id.isEmpty, (1...65535).contains(port) else { return nil }

        let cipher = ((v2["scy"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let remark = ((v2["ps"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawNet = ((v2["net"] as? String) ?? "tcp").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let headerType = ((v2["type"] as? String) ?? "none").trimmingCharacters(in: .whitespacesAndNewlines)
        let hostHeader = ((v2["host"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let path = ((v2["path"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tlsField = ((v2["tls"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sni = ((v2["sni"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let alpnRaw = ((v2["alpn"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let fp = ((v2["fp"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        var stream: [String: Any] = [:]
        switch rawNet {
        case "ws":
            stream["network"] = "ws"
            var ws: [String: Any] = ["path": path.isEmpty ? "/" : path]
            if !hostHeader.isEmpty { ws["host"] = hostHeader }
            stream["wsSettings"] = ws
        case "grpc":
            stream["network"] = "grpc"
            let svc = (v2["serviceName"] as? String) ?? path
            var grpc: [String: Any] = [
                "serviceName": svc,
                "multiMode": (headerType.lowercased() == "multi"),
            ]
            if !hostHeader.isEmpty { grpc["authority"] = hostHeader }
            stream["grpcSettings"] = grpc
        case "xhttp", "splithttp":
            stream["network"] = "xhttp"
            var xh: [String: Any] = [
                "path": path.isEmpty ? "/" : path,
                "mode": headerType == "none" || headerType.isEmpty ? "auto" : headerType,
            ]
            if !hostHeader.isEmpty { xh["host"] = hostHeader }
            stream["xhttpSettings"] = xh
        case "httpupgrade":
            stream["network"] = "httpupgrade"
            var hu: [String: Any] = ["path": path.isEmpty ? "/" : path]
            if !hostHeader.isEmpty { hu["host"] = hostHeader }
            stream["httpupgradeSettings"] = hu
        case "kcp", "mkcp":
            stream["network"] = "kcp"
            var kcp: [String: Any] = [
                "header": ["type": headerType.isEmpty ? "none" : headerType],
            ]
            if !path.isEmpty { kcp["seed"] = path }
            stream["kcpSettings"] = kcp
        default:
            stream["network"] = "tcp"
            if headerType.lowercased() == "http" {
                var req: [String: Any] = ["path": [path.isEmpty ? "/" : path]]
                if !hostHeader.isEmpty {
                    let hosts = hostHeader.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                    req["headers"] = ["Host": hosts]
                }
                stream["tcpSettings"] = ["header": ["type": "http", "request": req]]
            }
        }

        if tlsField == "tls" {
            stream["security"] = "tls"
            var tlsDict: [String: Any] = [
                "serverName": !sni.isEmpty ? sni : (!hostHeader.isEmpty ? hostHeader : host),
            ]
            if !fp.isEmpty { tlsDict["fingerprint"] = fp }
            let alpns = alpnRaw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !alpns.isEmpty { tlsDict["alpn"] = alpns }
            if let pcs = ((v2["pcs"] as? String) ?? (v2["pinSHA256"] as? String))?.trimmingCharacters(in: .whitespacesAndNewlines), !pcs.isEmpty {
                tlsDict["pinnedPeerCertSha256"] = pcs
            }
            if let vcn = (v2["vcn"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !vcn.isEmpty {
                tlsDict["verifyPeerCertByName"] = vcn
            }
            stream["tlsSettings"] = tlsDict
        } else {
            stream["security"] = "none"
        }

        return [
            "tag": remark.isEmpty ? "proxy" : remark,
            "protocol": "vmess",
            "settings": [
                "address": host,
                "port": port,
                "id": id,
                "security": cipher.isEmpty ? "auto" : cipher,
            ],
            "streamSettings": stream,
        ]
    }

    public static func makeFallbackXrayShareLink(forOutbound rawOutbound: [String: Any], name: String) -> String? {
        let outbound = LibXrayBridge.normalizeOutboundForXray26(rawOutbound)
        let proto = ((outbound["protocol"] as? String) ?? "").lowercased()
        guard let settings = outbound["settings"] as? [String: Any] else { return nil }
        let encodedRemark = name.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? name
        let userAllowed = CharacterSet.urlUserAllowed.subtracting(CharacterSet(charactersIn: ":@/?#"))

        switch proto {
        case "wireguard":
            let priv = ((settings["secretKey"] as? String) ?? "").addingPercentEncoding(withAllowedCharacters: userAllowed) ?? ""
            guard !priv.isEmpty,
                  let peer = (settings["peers"] as? [[String: Any]])?.first,
                  let endpoint = peer["endpoint"] as? String,
                  let pub = peer["publicKey"] as? String, !pub.isEmpty else {
                return nil
            }
            var query: [URLQueryItem] = [URLQueryItem(name: "publickey", value: pub)]
            if let addrs = settings["address"] as? [String], !addrs.isEmpty {
                query.append(URLQueryItem(name: "address", value: addrs.joined(separator: ",")))
            }
            if let psk = peer["preSharedKey"] as? String, !psk.isEmpty {
                query.append(URLQueryItem(name: "presharedkey", value: psk))
            }
            if let res = settings["reserved"] as? [Int], res.count == 3 {
                query.append(URLQueryItem(name: "reserved", value: res.map(String.init).joined(separator: ",")))
            }
            if let mtu = (settings["mtu"] as? NSNumber)?.intValue, mtu > 0 {
                query.append(URLQueryItem(name: "mtu", value: String(mtu)))
            }
            var comps = URLComponents()
            comps.queryItems = query
            let qs = comps.percentEncodedQuery.map { "?\($0)" } ?? ""
            return "wireguard://\(priv)@\(endpoint)\(qs)#\(encodedRemark)"

        case "hysteria", "hysteria2":
            let host = ((settings["address"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let port = (settings["port"] as? NSNumber)?.intValue ?? 443
            guard !host.isEmpty else { return nil }
            let stream = (outbound["streamSettings"] as? [String: Any]) ?? [:]
            let hy = (stream["hysteriaSettings"] as? [String: Any]) ?? [:]
            let auth = ((hy["auth"] as? String) ?? "").addingPercentEncoding(withAllowedCharacters: userAllowed) ?? ""
            let tls = (stream["tlsSettings"] as? [String: Any]) ?? [:]
            var query: [URLQueryItem] = []
            if let sni = tls["serverName"] as? String, !sni.isEmpty {
                query.append(URLQueryItem(name: "sni", value: sni))
            }
            if let pcs = tls["pinnedPeerCertSha256"] as? String, !pcs.isEmpty {
                query.append(URLQueryItem(name: "pinSHA256", value: pcs))
            }
            if let fm = stream["finalmask"] as? [String: Any],
               let udpArr = fm["udp"] as? [[String: Any]] {
                for mask in udpArr {
                    let t = ((mask["type"] as? String) ?? "").lowercased()
                    let ms = (mask["settings"] as? [String: Any]) ?? [:]
                    if t == "salamander", let pw = ms["password"] as? String, !pw.isEmpty {
                        query.append(URLQueryItem(name: "obfs", value: "salamander"))
                        query.append(URLQueryItem(name: "obfs-password", value: pw))
                    } else if t == "udphop", let rp = ms["remotePorts"] as? String, !rp.isEmpty {
                        query.append(URLQueryItem(name: "mport", value: rp))
                    }
                }
            }
            let bracketed = (host.contains(":") && !host.hasPrefix("[")) ? "[\(host)]" : host
            var comps = URLComponents()
            comps.queryItems = query.isEmpty ? nil : query
            let qs = comps.percentEncodedQuery.map { "/?\($0)" } ?? "/"
            return "hysteria2://\(auth)@\(bracketed):\(port)\(qs)#\(encodedRemark)"

        case "socks", "http":
            let host = ((settings["address"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let port = (settings["port"] as? NSNumber)?.intValue ?? (proto == "socks" ? 1080 : 8080)
            guard !host.isEmpty else { return nil }
            let bracketed = (host.contains(":") && !host.hasPrefix("[")) ? "[\(host)]" : host
            let user = ((settings["user"] as? String) ?? "").addingPercentEncoding(withAllowedCharacters: userAllowed) ?? ""
            let pass = ((settings["pass"] as? String) ?? "").addingPercentEncoding(withAllowedCharacters: userAllowed) ?? ""
            let authPrefix = (!user.isEmpty || !pass.isEmpty) ? "\(user):\(pass)@" : ""
            let isTLS = (((outbound["streamSettings"] as? [String: Any])?["security"] as? String) ?? "").lowercased() == "tls"
            let scheme = proto == "socks" ? "socks5" : (isTLS ? "https" : "http")
            return "\(scheme)://\(authPrefix)\(bracketed):\(port)#\(encodedRemark)"

        default:
            return nil
        }
    }

    // MARK: - Universal Subscription Auto-Adapters (Clash / Mihomo YAML `proxies:` & `sing-box` JSON `outbounds:`)

    public static func looksLikeClashProxiesYAML(_ text: String) -> Bool {
        guard !text.hasPrefix("{") && !text.hasPrefix("[") else { return false }
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") || line.isEmpty { continue }
            if line == "proxies:" || line.hasPrefix("proxies: ") || line.hasPrefix("proxies:[") {
                return true
            }
        }
        return false
    }

    public static func parseSingBoxJSONIfPresent(
        _ jsonText: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组"
    ) throws -> [ServerNode]? {
        guard let data = jsonText.data(using: .utf8),
              let rawAny = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }

        var items: [[String: Any]] = []
        if let dict = rawAny as? [String: Any] {
            // Only match sing-box schemas (entries have `"type"` without Xray's `"protocol"`)
            if dict["protocol"] != nil || dict["superrayEngine"] != nil { return nil }
            if let outs = dict["outbounds"] as? [[String: Any]] {
                items.append(contentsOf: outs)
            }
            if let eps = dict["endpoints"] as? [[String: Any]] {
                items.append(contentsOf: eps)
            }
            if items.isEmpty, dict["type"] is String, (dict["server"] is String || dict["peers"] != nil) {
                items.append(dict)
            }
        } else if let arr = rawAny as? [[String: Any]] {
            guard arr.contains(where: { $0["type"] is String && $0["protocol"] == nil && ($0["server"] is String || $0["peers"] != nil) }) else {
                return nil
            }
            items = arr
        }

        guard !items.isEmpty,
              items.contains(where: { $0["type"] is String && $0["protocol"] == nil }) else {
            return nil
        }

        var byTag: [String: [String: Any]] = [:]
        for item in items {
            if let tag = item["tag"] as? String, !tag.isEmpty {
                byTag[tag] = item
            }
        }

        let ignoredTypes: Set<String> = ["direct", "block", "dns", "selector", "urltest", "url-test", "fallback", "load-balance"]
        var builtNodes: [ServerNode] = []
        for (idx, item) in items.enumerated() {
            let typeName = ((item["type"] as? String) ?? "").lowercased()
            if typeName.isEmpty || ignoredTypes.contains(typeName) || typeName == "shadowtls" {
                continue
            }
            if let node = try convertUnifiedProxyMapToNode(
                item,
                isSingBox: true,
                detourLookup: byTag,
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackIndex: idx + 1
            ) {
                builtNodes.append(node)
            }
        }
        return builtNodes.isEmpty ? nil : builtNodes
    }

    public static func parseClashProxiesYAML(
        _ yamlText: String,
        subscriptionID: UUID? = nil,
        groupName: String = "默认分组"
    ) throws -> [ServerNode] {
        let proxyDicts = extractClashProxyDictionaries(from: yamlText)
        var results: [ServerNode] = []
        for (idx, dict) in proxyDicts.enumerated() {
            if let node = try convertUnifiedProxyMapToNode(
                dict,
                isSingBox: false,
                detourLookup: [:],
                subscriptionID: subscriptionID,
                groupName: groupName,
                fallbackIndex: idx + 1
            ) {
                results.append(node)
            }
        }
        return results
    }

    private static func convertUnifiedProxyMapToNode(
        _ raw: [String: Any],
        isSingBox: Bool,
        detourLookup: [String: [String: Any]],
        subscriptionID: UUID?,
        groupName: String,
        fallbackIndex: Int
    ) throws -> ServerNode? {
        func str(_ keys: String...) -> String {
            for k in keys {
                if let s = raw[k] as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
                if let n = raw[k] as? NSNumber { return n.stringValue }
            }
            return ""
        }
        func intVal(_ keys: String..., fallback: Int) -> Int {
            for k in keys {
                if let i = (raw[k] as? NSNumber)?.intValue, i > 0 { return i }
                if let s = raw[k] as? String, let i = Int(s.trimmingCharacters(in: .whitespaces)), i > 0 { return i }
            }
            return fallback
        }
        func boolVal(_ keys: String...) -> Bool {
            for k in keys {
                if let b = raw[k] as? Bool { return b }
                if let n = raw[k] as? NSNumber { return n.boolValue }
                if let s = (raw[k] as? String)?.lowercased() {
                    if s == "true" || s == "1" || s == "yes" { return true }
                    if s == "false" || s == "0" || s == "no" { return false }
                }
            }
            return false
        }

        let typeName = str("type").lowercased()
        let name = str("name", "tag").isEmpty ? "\(typeName.uppercased()) #\(fallbackIndex)" : str("name", "tag")
        var host = str("server")
        var port = intVal("server_port", "port", fallback: 443)

        let tlsObj = raw["tls"] as? [String: Any]
        let tlsEnabled = (tlsObj != nil) ? ((tlsObj?["enabled"] as? Bool) ?? true) : boolVal("tls")
        let sni: String = {
            if let ts = tlsObj?["server_name"] as? String, !ts.isEmpty { return ts }
            let s = str("servername", "sni")
            return s.isEmpty ? host : s
        }()
        let utlsFP: String = {
            if let u = tlsObj?["utls"] as? [String: Any], let fp = u["fingerprint"] as? String, !fp.isEmpty { return fp }
            return str("client-fingerprint", "fingerprint")
        }()
        let skipVerify: Bool = {
            if let ins = tlsObj?["insecure"] as? Bool { return ins }
            return boolVal("skip-cert-verify", "insecure")
        }()
        let alpnList: [String] = {
            if let arr = (tlsObj?["alpn"] as? [String]) ?? (raw["alpn"] as? [String]) { return arr }
            if let s = (tlsObj?["alpn"] as? String) ?? (raw["alpn"] as? String), !s.isEmpty {
                return s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            }
            return []
        }()

        // 1. ExtraCore Protocols (`tuic`, `anytls`, `ssh`, or `ss`/`shadowsocks` over `shadow-tls` / `shadowtls` detour)
        if typeName == "tuic" {
            let uuid = str("uuid")
            let pw = str("password", "token")
            guard !host.isEmpty, !uuid.isEmpty else { return nil }
            let spec = ExtraCoreNodeSpec(
                proto: .tuic,
                server: host,
                port: port,
                uuid: uuid,
                password: pw,
                congestionControl: str("congestion_control", "congestion-controller").isEmpty ? "bbr" : str("congestion_control", "congestion-controller"),
                udpRelayMode: str("udp_relay_mode", "udp-relay-mode").isEmpty ? "native" : str("udp_relay_mode", "udp-relay-mode"),
                zeroRTTHandshake: boolVal("zero_rtt_handshake", "reduce-rtt"),
                sni: sni,
                disableSNI: (tlsObj?["disable_sni"] as? Bool) ?? boolVal("disable-sni"),
                alpn: alpnList.isEmpty ? ["h3"] : alpnList,
                skipCertVerify: skipVerify
            )
            let json = try MultiEngineEnvelopeParser.encodePrettyJSON(spec)
            return try buildNodeFromMultiEngineJSON(json, subscriptionID: subscriptionID, groupName: groupName, fallbackName: name)
        }

        if typeName == "anytls" {
            let pw = str("password")
            guard !host.isEmpty, !pw.isEmpty else { return nil }
            let spec = ExtraCoreNodeSpec(
                proto: .anytls,
                server: host,
                port: port,
                password: pw,
                sni: sni,
                disableSNI: (tlsObj?["disable_sni"] as? Bool) ?? boolVal("disable-sni"),
                alpn: alpnList,
                utlsFingerprint: utlsFP.isEmpty ? "chrome" : utlsFP,
                skipCertVerify: skipVerify,
                minIdleSession: intVal("min_idle_session", "min-idle-session", fallback: 0)
            )
            let json = try MultiEngineEnvelopeParser.encodePrettyJSON(spec)
            return try buildNodeFromMultiEngineJSON(json, subscriptionID: subscriptionID, groupName: groupName, fallbackName: name)
        }

        if typeName == "ssh" {
            guard !host.isEmpty else { return nil }
            let spec = ExtraCoreNodeSpec(
                proto: .ssh,
                server: host,
                port: intVal("server_port", "port", fallback: 22),
                password: str("password"),
                sshUser: str("user", "username").isEmpty ? "root" : str("user", "username"),
                sshPrivateKeyPEM: str("private_key", "private-key"),
                sshPrivateKeyPassphrase: str("private_key_passphrase", "private-key-passphrase"),
                sshClientVersion: str("client_version", "client-version")
            )
            let json = try MultiEngineEnvelopeParser.encodePrettyJSON(spec)
            return try buildNodeFromMultiEngineJSON(json, subscriptionID: subscriptionID, groupName: groupName, fallbackName: name)
        }

        if typeName == "ss" || typeName == "shadowsocks" {
            let method = str("cipher", "method").isEmpty ? "aes-256-gcm" : str("cipher", "method")
            let pw = str("password")
            // Check if wrapped in ShadowTLS (Clash `plugin: shadow-tls` or sing-box `detour: <shadowtls-tag>`)
            let pluginName = str("plugin").lowercased()
            if pluginName.contains("shadow-tls") || pluginName.contains("shadowtls"),
               let pOpts = raw["plugin-opts"] as? [String: Any] {
                let stlsHost = (pOpts["host"] as? String) ?? sni
                let stlsPass = (pOpts["password"] as? String) ?? ""
                let stlsVer = (pOpts["version"] as? NSNumber)?.intValue ?? Int((pOpts["version"] as? String) ?? "3") ?? 3
                let spec = ExtraCoreNodeSpec(
                    proto: .shadowtls,
                    server: host,
                    port: port,
                    password: stlsPass,
                    sni: stlsHost,
                    utlsFingerprint: utlsFP.isEmpty ? "chrome" : utlsFP,
                    skipCertVerify: skipVerify,
                    shadowTLSVersion: max(1, min(3, stlsVer)),
                    innerSSMethod: method,
                    innerSSPassword: pw
                )
                let json = try MultiEngineEnvelopeParser.encodePrettyJSON(spec)
                return try buildNodeFromMultiEngineJSON(json, subscriptionID: subscriptionID, groupName: groupName, fallbackName: name)
            }
            let detourTag = str("detour")
            if !detourTag.isEmpty,
               let stlsDict = detourLookup[detourTag],
               ((stlsDict["type"] as? String) ?? "").lowercased() == "shadowtls" {
                let stlsHost = (stlsDict["server"] as? String) ?? host
                let stlsPort = (stlsDict["server_port"] as? NSNumber)?.intValue ?? port
                let stlsPass = (stlsDict["password"] as? String) ?? ""
                let stlsVer = (stlsDict["version"] as? NSNumber)?.intValue ?? 3
                let stlsTLS = stlsDict["tls"] as? [String: Any]
                let stlsSNI = (stlsTLS?["server_name"] as? String) ?? stlsHost
                let stlsInsecure = (stlsTLS?["insecure"] as? Bool) ?? false
                let spec = ExtraCoreNodeSpec(
                    proto: .shadowtls,
                    server: stlsHost,
                    port: stlsPort,
                    password: stlsPass,
                    sni: stlsSNI,
                    skipCertVerify: stlsInsecure,
                    shadowTLSVersion: max(1, min(3, stlsVer)),
                    innerSSMethod: method,
                    innerSSPassword: pw
                )
                let json = try MultiEngineEnvelopeParser.encodePrettyJSON(spec)
                return try buildNodeFromMultiEngineJSON(json, subscriptionID: subscriptionID, groupName: groupName, fallbackName: name)
            }

            guard !host.isEmpty else { return nil }
            var settings: [String: Any] = [
                "address": host,
                "port": port,
                "method": method,
                "password": pw,
            ]
            if boolVal("udp-over-tcp", "udp_over_tcp") || (raw["udp_over_tcp"] is [String: Any]) {
                settings["uot"] = true
                settings["UoTVersion"] = 2
            }
            let outbound: [String: Any] = ["tag": name, "protocol": "shadowsocks", "settings": settings]
            var node = try ServerNode.fromOutboundDictionary(outbound, subscriptionID: subscriptionID, groupName: groupName, fallbackIndex: fallbackIndex)
            node.name = name
            node.shareLink = (try? LibXrayBridge.invokeSync(["apiVersion": 3, "method": "convertXrayJsonToShareLinks", "payload": ["xrayJson": "{\"outbounds\":[\(node.jsonText)]}"]])["links"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return node
        }

        // 2. Hysteria2 (`hysteria2` / `hy2`)
        if typeName == "hysteria2" || typeName == "hy2" {
            guard !host.isEmpty else { return nil }
            let pw = str("password")
            var tlsDict: [String: Any] = ["serverName": sni, "alpn": alpnList.isEmpty ? ["h3"] : alpnList]
            let pin = str("fingerprint")
            if pin.replacingOccurrences(of: ":", with: "").count == 64 {
                tlsDict["pinnedPeerCertSha256"] = pin.replacingOccurrences(of: ":", with: "").lowercased()
            }
            var fm: [String: Any] = [:]
            let upRaw = LibXrayBridge.normalizeBandwidthToken(str("up", "up_mbps"))
            let downRaw = LibXrayBridge.normalizeBandwidthToken(str("down", "down_mbps"))
            if !upRaw.isEmpty || !downRaw.isEmpty {
                var qp: [String: Any] = ["congestion": "brutal"]
                if !upRaw.isEmpty { qp["brutalUp"] = upRaw }
                if !downRaw.isEmpty { qp["brutalDown"] = downRaw }
                fm["quicParams"] = qp
            }
            var udpMasks: [[String: Any]] = []
            if let obfsObj = raw["obfs"] as? [String: Any], ((obfsObj["type"] as? String) ?? "").lowercased() == "salamander",
               let opw = obfsObj["password"] as? String, !opw.isEmpty {
                udpMasks.append(["type": "salamander", "settings": ["password": opw]])
            } else if str("obfs").lowercased() == "salamander", !str("obfs-password").isEmpty {
                udpMasks.append(["type": "salamander", "settings": ["password": str("obfs-password")]])
            }
            let hop = str("ports", "mport")
            if !hop.isEmpty {
                udpMasks.append(["type": "udphop", "settings": ["remotePorts": hop, "interval": "30", "mode": "intervalLocal,intervalRemote"]])
            }
            if !udpMasks.isEmpty { fm["udp"] = udpMasks }

            var stream: [String: Any] = [
                "network": "hysteria",
                "security": "tls",
                "hysteriaSettings": ["version": 2, "auth": pw],
                "tlsSettings": tlsDict,
            ]
            if !fm.isEmpty { stream["finalmask"] = fm }
            let outbound: [String: Any] = [
                "tag": name,
                "protocol": "hysteria",
                "settings": ["address": host, "port": port, "version": 2],
                "streamSettings": stream,
            ]
            var node = try ServerNode.fromOutboundDictionary(outbound, subscriptionID: subscriptionID, groupName: groupName, fallbackIndex: fallbackIndex)
            node.name = name
            node.shareLink = makeFallbackXrayShareLink(forOutbound: outbound, name: name)
            return node
        }

        // 3. WireGuard (`wireguard`)
        if typeName == "wireguard" {
            let priv = str("private_key", "private-key")
            var pub = str("peer_public_key", "public-key")
            var psk = str("pre_shared_key", "pre-shared-key")
            var reserved = (raw["reserved"] as? [Int]) ?? parseWireGuardReserved(str("reserved"))
            if let firstPeer = (raw["peers"] as? [[String: Any]])?.first {
                if host.isEmpty { host = (firstPeer["server"] as? String) ?? (firstPeer["address"] as? String) ?? "" }
                if let pp = (firstPeer["server_port"] as? NSNumber)?.intValue ?? (firstPeer["port"] as? NSNumber)?.intValue { port = pp }
                if pub.isEmpty { pub = (firstPeer["public_key"] as? String) ?? (firstPeer["public-key"] as? String) ?? "" }
                if psk.isEmpty { psk = (firstPeer["pre_shared_key"] as? String) ?? (firstPeer["pre-shared-key"] as? String) ?? "" }
                if reserved.isEmpty, let pr = firstPeer["reserved"] as? [Int] { reserved = pr }
            }
            guard !host.isEmpty, !priv.isEmpty, !pub.isEmpty else { return nil }
            var addrs: [String] = []
            if let arr = (raw["local_address"] as? [String]) ?? (raw["address"] as? [String]) {
                addrs = arr
            } else {
                let ip4 = str("ip")
                let ip6 = str("ipv6")
                if !ip4.isEmpty { addrs.append(ip4.contains("/") ? ip4 : "\(ip4)/32") }
                if !ip6.isEmpty { addrs.append(ip6.contains("/") ? ip6 : "\(ip6)/128") }
            }
            let endpointHost = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
            var peer: [String: Any] = ["publicKey": pub, "endpoint": "\(endpointHost):\(port)"]
            if !psk.isEmpty { peer["preSharedKey"] = psk }
            var wgSettings: [String: Any] = [
                "secretKey": priv,
                "address": addrs.isEmpty ? ["172.16.0.2/32"] : addrs,
                "peers": [peer],
                "mtu": intVal("mtu", fallback: 1420),
            ]
            if reserved.count == 3 { wgSettings["reserved"] = reserved }
            let outbound: [String: Any] = ["tag": name, "protocol": "wireguard", "settings": wgSettings]
            var node = try ServerNode.fromOutboundDictionary(outbound, subscriptionID: subscriptionID, groupName: groupName, fallbackIndex: fallbackIndex)
            node.name = name
            node.shareLink = makeFallbackXrayShareLink(forOutbound: outbound, name: name)
            return node
        }

        // 4. SOCKS5 & HTTP(S)
        if typeName == "socks5" || typeName == "socks" || typeName == "http" {
            guard !host.isEmpty else { return nil }
            let isSocks = typeName.hasPrefix("socks")
            var settings: [String: Any] = [
                "address": host,
                "port": intVal("server_port", "port", fallback: isSocks ? 1080 : (tlsEnabled ? 443 : 8080)),
            ]
            let u = str("username", "user")
            let p = str("password", "pass")
            if !u.isEmpty || !p.isEmpty {
                settings["user"] = u
                settings["pass"] = p
            }
            var outbound: [String: Any] = [
                "tag": name,
                "protocol": isSocks ? "socks" : "http",
                "settings": settings,
            ]
            if !isSocks && tlsEnabled {
                outbound["streamSettings"] = ["network": "tcp", "security": "tls", "tlsSettings": ["serverName": sni]]
            }
            var node = try ServerNode.fromOutboundDictionary(outbound, subscriptionID: subscriptionID, groupName: groupName, fallbackIndex: fallbackIndex)
            node.name = name
            node.shareLink = makeFallbackXrayShareLink(forOutbound: outbound, name: name)
            return node
        }

        // 5. VLESS, VMess, Trojan (with TCP / WS / gRPC / HTTPUpgrade / XHTTP + Reality / TLS)
        if typeName == "vless" || typeName == "vmess" || typeName == "trojan" {
            guard !host.isEmpty else { return nil }
            let transportObj = raw["transport"] as? [String: Any]
            let rawNet = ((transportObj?["type"] as? String) ?? str("network")).lowercased()

            var stream: [String: Any] = [:]
            switch rawNet {
            case "ws":
                let wsOpts = (raw["ws-opts"] as? [String: Any]) ?? transportObj ?? [:]
                let path = (wsOpts["path"] as? String) ?? "/"
                let headers = wsOpts["headers"] as? [String: Any]
                let wsHost = (headers?["Host"] as? String) ?? (headers?["host"] as? String) ?? ""
                if boolVal("v2ray-http-upgrade") {
                    stream["network"] = "httpupgrade"
                    var hu: [String: Any] = ["path": path]
                    if !wsHost.isEmpty { hu["host"] = wsHost }
                    stream["httpupgradeSettings"] = hu
                } else {
                    stream["network"] = "ws"
                    var ws: [String: Any] = ["path": path]
                    if !wsHost.isEmpty { ws["host"] = wsHost }
                    stream["wsSettings"] = ws
                }
            case "httpupgrade":
                let huOpts = transportObj ?? (raw["ws-opts"] as? [String: Any]) ?? [:]
                stream["network"] = "httpupgrade"
                var hu: [String: Any] = ["path": (huOpts["path"] as? String) ?? "/"]
                if let h = huOpts["host"] as? String, !h.isEmpty { hu["host"] = h }
                stream["httpupgradeSettings"] = hu
            case "grpc":
                let gOpts = (raw["grpc-opts"] as? [String: Any]) ?? transportObj ?? [:]
                let svc = (gOpts["grpc-service-name"] as? String) ?? (gOpts["service_name"] as? String) ?? ""
                stream["network"] = "grpc"
                stream["grpcSettings"] = ["serviceName": svc, "multiMode": false]
            case "xhttp", "splithttp":
                let xOpts = (raw["xhttp-opts"] as? [String: Any]) ?? transportObj ?? [:]
                stream["network"] = "xhttp"
                var xh: [String: Any] = ["path": (xOpts["path"] as? String) ?? "/", "mode": (xOpts["mode"] as? String) ?? "auto"]
                if let h = xOpts["host"] as? String, !h.isEmpty { xh["host"] = h }
                stream["xhttpSettings"] = xh
            default:
                stream["network"] = "tcp"
            }

            let realityObj = (tlsObj?["reality"] as? [String: Any]) ?? (raw["reality-opts"] as? [String: Any])
            let realityPubKey = (realityObj?["public_key"] as? String) ?? (realityObj?["public-key"] as? String) ?? ""
            if !realityPubKey.isEmpty {
                stream["security"] = "reality"
                stream["realitySettings"] = [
                    "serverName": sni,
                    "fingerprint": utlsFP.isEmpty ? "chrome" : utlsFP,
                    "password": realityPubKey,
                    "shortId": (realityObj?["short_id"] as? String) ?? (realityObj?["short-id"] as? String) ?? "",
                    "spiderX": "/",
                ]
            } else if tlsEnabled || typeName == "trojan" {
                stream["security"] = "tls"
                var tlsDict: [String: Any] = ["serverName": sni]
                if !utlsFP.isEmpty { tlsDict["fingerprint"] = utlsFP }
                if !alpnList.isEmpty { tlsDict["alpn"] = alpnList }
                stream["tlsSettings"] = tlsDict
            } else {
                stream["security"] = "none"
            }

            var settings: [String: Any] = ["address": host, "port": port]
            if typeName == "vless" {
                let id = str("uuid")
                guard !id.isEmpty else { return nil }
                settings["id"] = id
                settings["encryption"] = "none"
                let flow = str("flow")
                if !flow.isEmpty { settings["flow"] = flow }
            } else if typeName == "vmess" {
                let id = str("uuid")
                guard !id.isEmpty else { return nil }
                settings["id"] = id
                settings["security"] = str("cipher", "security").isEmpty ? "auto" : str("cipher", "security")
            } else {
                let pw = str("password")
                guard !pw.isEmpty else { return nil }
                settings["password"] = pw
            }

            let outbound: [String: Any] = [
                "tag": name,
                "protocol": typeName,
                "settings": settings,
                "streamSettings": stream,
            ]
            var node = try ServerNode.fromOutboundDictionary(outbound, subscriptionID: subscriptionID, groupName: groupName, fallbackIndex: fallbackIndex)
            node.name = name
            return node
        }

        return nil
    }

    // Lightweight zero-dependency Clash `proxies:` YAML parser (supports both inline `- { ... }` flow maps and indented block maps)
    private static func extractClashProxyDictionaries(from yamlText: String) -> [[String: Any]] {
        let lines = yamlText.components(separatedBy: .newlines)
        var inProxies = false
        var proxiesBaseIndent: Int? = nil
        var blockLines: [[(indent: Int, content: String)]] = []
        var flowResults: [[String: Any]] = []
        var currentBlock: [(indent: Int, content: String)] = []

        func stripYAMLComment(_ s: String) -> String {
            var inSingle = false
            var inDouble = false
            var prev: Character = "\0"
            var idx = s.startIndex
            while idx < s.endIndex {
                let ch = s[idx]
                if ch == "'" && !inDouble { inSingle.toggle() }
                else if ch == "\"" && !inSingle && prev != "\\" { inDouble.toggle() }
                else if ch == "#" && !inSingle && !inDouble && (prev == " " || prev == "\t" || idx == s.startIndex) {
                    return String(s[..<idx]).trimmingCharacters(in: .whitespaces)
                }
                prev = ch
                idx = s.index(after: idx)
            }
            return s.trimmingCharacters(in: .whitespaces)
        }

        for rawLine in lines {
            let trimmed = stripYAMLComment(rawLine)
            if trimmed.isEmpty { continue }
            let indent = rawLine.prefix(while: { $0 == " " || $0 == "\t" }).count

            if !inProxies {
                if indent == 0 && (trimmed == "proxies:" || trimmed.hasPrefix("proxies:")) {
                    inProxies = true
                }
                continue
            }

            if indent == 0 && !trimmed.hasPrefix("-") {
                break // Reached next top-level section (e.g. `proxy-groups:` or `rules:`)
            }

            if trimmed.hasPrefix("-") {
                if proxiesBaseIndent == nil || indent <= (proxiesBaseIndent ?? indent) {
                    proxiesBaseIndent = indent
                    if !currentBlock.isEmpty {
                        blockLines.append(currentBlock)
                        currentBlock = []
                    }
                    let afterDash = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
                    if afterDash.hasPrefix("{") && afterDash.hasSuffix("}") {
                        if let dict = parseYAMLFlowValue(afterDash) as? [String: Any] {
                            flowResults.append(dict)
                        }
                    } else if !afterDash.isEmpty {
                        currentBlock.append((indent + 2, afterDash))
                    }
                    continue
                }
            }
            if !currentBlock.isEmpty || proxiesBaseIndent != nil {
                currentBlock.append((indent, trimmed))
            }
        }
        if !currentBlock.isEmpty {
            blockLines.append(currentBlock)
        }

        var allResults = flowResults
        for blk in blockLines {
            var idx = 0
            let parsed = parseYAMLBlockMap(blk, index: &idx, minIndent: blk.first?.indent ?? 0)
            if !parsed.isEmpty {
                allResults.append(parsed)
            }
        }
        return allResults
    }

    private static func parseYAMLBlockMap(
        _ lines: [(indent: Int, content: String)],
        index: inout Int,
        minIndent: Int
    ) -> [String: Any] {
        var result: [String: Any] = [:]
        while index < lines.count {
            let (indent, line) = lines[index]
            if indent < minIndent { break }
            if line.hasPrefix("-") { break }
            guard let colon = line.firstIndex(of: ":") else {
                index += 1
                continue
            }
            let key = unquoteYAMLScalar(String(line[..<colon]))
            let rawVal = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            index += 1
            if rawVal.isEmpty {
                if index < lines.count && lines[index].indent > indent {
                    if lines[index].content.hasPrefix("-") {
                        var arr: [String] = []
                        let listIndent = lines[index].indent
                        while index < lines.count && lines[index].indent >= listIndent && lines[index].content.hasPrefix("-") {
                            let item = String(lines[index].content.dropFirst()).trimmingCharacters(in: .whitespaces)
                            arr.append(unquoteYAMLScalar(item))
                            index += 1
                        }
                        result[key] = arr
                    } else {
                        result[key] = parseYAMLBlockMap(lines, index: &index, minIndent: lines[index].indent)
                    }
                }
            } else {
                result[key] = parseYAMLFlowValue(rawVal)
            }
        }
        return result
    }

    private static func parseYAMLFlowValue(_ raw: String) -> Any {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("{") && s.hasSuffix("}") {
            let inner = String(s.dropFirst().dropLast())
            var dict: [String: Any] = [:]
            for piece in splitTopLevelYAML(inner, separator: ",") {
                guard let colon = findTopLevelColon(piece) else { continue }
                let k = unquoteYAMLScalar(String(piece[..<colon]))
                let v = String(piece[piece.index(after: colon)...])
                if !k.isEmpty {
                    dict[k] = parseYAMLFlowValue(v)
                }
            }
            return dict
        }
        if s.hasPrefix("[") && s.hasSuffix("]") {
            let inner = String(s.dropFirst().dropLast())
            return splitTopLevelYAML(inner, separator: ",")
                .map { unquoteYAMLScalar($0) }
                .filter { !$0.isEmpty }
        }
        let unquoted = unquoteYAMLScalar(s)
        if s == "true" || s == "True" { return true }
        if s == "false" || s == "False" { return false }
        if !s.hasPrefix("\"") && !s.hasPrefix("'"), let iv = Int(unquoted) { return iv }
        return unquoted
    }

    private static func splitTopLevelYAML(_ s: String, separator: Character) -> [String] {
        var parts: [String] = []
        var cur = ""
        var depth = 0
        var inSingle = false
        var inDouble = false
        var prev: Character = "\0"
        for ch in s {
            if ch == "'" && !inDouble { inSingle.toggle() }
            else if ch == "\"" && !inSingle && prev != "\\" { inDouble.toggle() }
            else if !inSingle && !inDouble {
                if ch == "{" || ch == "[" { depth += 1 }
                else if ch == "}" || ch == "]" { depth = max(0, depth - 1) }
                else if ch == separator && depth == 0 {
                    parts.append(cur.trimmingCharacters(in: .whitespaces))
                    cur = ""
                    prev = ch
                    continue
                }
            }
            cur.append(ch)
            prev = ch
        }
        let tail = cur.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { parts.append(tail) }
        return parts
    }

    private static func findTopLevelColon(_ s: String) -> String.Index? {
        var inSingle = false
        var inDouble = false
        var prev: Character = "\0"
        var idx = s.startIndex
        while idx < s.endIndex {
            let ch = s[idx]
            if ch == "'" && !inDouble { inSingle.toggle() }
            else if ch == "\"" && !inSingle && prev != "\\" { inDouble.toggle() }
            else if ch == ":" && !inSingle && !inDouble {
                return idx
            }
            prev = ch
            idx = s.index(after: idx)
        }
        return nil
    }

    private static func unquoteYAMLScalar(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count >= 2 && ((t.hasPrefix("\"") && t.hasSuffix("\"")) || (t.hasPrefix("'") && t.hasSuffix("'"))) {
            return String(t.dropFirst().dropLast())
        }
        return t
    }
}
