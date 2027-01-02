import CTorAPI
import Darwin
import Foundation
import NetworkExtension
import SuperExtraCore

// MARK: - Unified Multi-Kernel Protocol Identification

public enum SuperRayEngineKind: String, Codable, CaseIterable, Sendable {
    /// Primary MPL-2.0 Xray-core v26.12.31 (VLESS, VMess, Trojan, SS/SS-2022, Hysteria2, WireGuard, MASQUE, SOCKS5, HTTP, Multi-Hop Chain)
    case xray
    /// Embedded SuperRay Native Extended Protocol Core (TUIC v5, AnyTLS, SSH Tunnel, ShadowTLS v3)
    case extraCore
    /// Embedded official Tor 0.4.9.18 Onion Routing Core (.onion Hidden Services & 3-Hop Onion Circuits)
    case torOnion
    /// Embedded SuperRay Native OpenVPN L3 Core (.ovpn UDP/TCP + TLS-Auth/TLS-Crypt)
    case openVPN
    /// Apple XNU Kernel Native IKEv2 (NEVPNManager / NEVPNProtocolIKEv2)
    case appleIKEv2
    /// Apple XNU Kernel Native Cisco IPsec (NEVPNManager / NEVPNProtocolIPSec)
    case appleCiscoIPSec
    /// Apple System L2TP over IPsec (.mobileconfig Provisioning & System VPN Trigger)
    case systemL2TP

    public var badgeLabel: String {
        switch self {
        case .xray: return "Standard"
        case .extraCore: return "Extended"
        case .torOnion: return "Tor Onion"
        case .openVPN: return "OpenVPN"
        case .appleIKEv2: return "IKEv2"
        case .appleCiscoIPSec: return "Cisco IPsec"
        case .systemL2TP: return "L2TP/IPsec"
        }
    }

    public var dedicatedKernelDisplayName: String {
        switch self {
        case .xray: return "主流代理协议"
        case .extraCore: return "扩展传输协议"
        case .torOnion: return "Tor 洋葱路由"
        case .openVPN: return "OpenVPN 隧道"
        case .appleIKEv2, .appleCiscoIPSec: return "系统级 IPsec"
        case .systemL2TP: return "系统标准 VPN"
        }
    }

    /// Protocols that expose or compile into an Xray-compatible outbound / local SOCKS5 bridge,
    /// supporting GeoIP split-routing and multi-node load balancing.
    public var supportsXrayRoutingAndBalancer: Bool {
        switch self {
        case .xray, .extraCore:
            return true
        case .torOnion, .openVPN, .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
            return false
        }
    }
}

// MARK: - 1. SuperExtraCore Specifications (TUIC v5 / AnyTLS / SSH Tunnel / ShadowTLS v3)

public enum ExtraCoreProtocolKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case tuic
    case anytls
    case ssh
    case shadowtls

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tuic: return "TUIC v5"
        case .anytls: return "AnyTLS"
        case .ssh: return "SSH"
        case .shadowtls: return "ShadowTLS"
        }
    }

    public var defaultPort: Int {
        switch self {
        case .tuic, .anytls, .shadowtls: return 443
        case .ssh: return 22
        }
    }
}

public struct ExtraCoreNodeSpec: Codable, Equatable, Sendable {
    public var superrayEngine: SuperRayEngineKind = .extraCore
    public var proto: ExtraCoreProtocolKind
    public var server: String
    public var port: Int

    // TUIC v5 / Common Credentials
    public var uuid: String
    public var password: String
    public var congestionControl: String
    public var udpRelayMode: String
    public var zeroRTTHandshake: Bool

    // TLS / AnyTLS / ShadowTLS Options
    public var sni: String
    public var disableSNI: Bool
    public var alpn: [String]
    public var utlsFingerprint: String
    public var skipCertVerify: Bool
    public var minIdleSession: Int

    // SSH Options
    public var sshUser: String
    public var sshPrivateKeyPEM: String
    public var sshPrivateKeyPassphrase: String
    public var sshClientVersion: String

    // ShadowTLS v1/v2/v3 Inner Shadowsocks Options
    public var shadowTLSVersion: Int
    public var innerSSMethod: String
    public var innerSSPassword: String

    // Official Extended Protocol Options (Backward-Compatible Defaults)
    public var tuicHeartbeat: String
    public var idleSessionCheckInterval: String
    public var idleSessionTimeout: String
    public var paddingScheme: [String]
    public var sshHostKeys: [String]
    public var sshHostKeyAlgorithms: [String]

    public init(
        proto: ExtraCoreProtocolKind = .tuic,
        server: String = "",
        port: Int = 443,
        uuid: String = "",
        password: String = "",
        congestionControl: String = "bbr",
        udpRelayMode: String = "native",
        zeroRTTHandshake: Bool = false,
        sni: String = "",
        disableSNI: Bool = false,
        alpn: [String]? = nil,
        utlsFingerprint: String = "chrome",
        skipCertVerify: Bool = false,
        minIdleSession: Int = 0,
        sshUser: String = "root",
        sshPrivateKeyPEM: String = "",
        sshPrivateKeyPassphrase: String = "",
        sshClientVersion: String = "",
        shadowTLSVersion: Int = 3,
        innerSSMethod: String = "2022-blake3-aes-128-gcm",
        innerSSPassword: String = "",
        tuicHeartbeat: String = "",
        idleSessionCheckInterval: String = "",
        idleSessionTimeout: String = "",
        paddingScheme: [String] = [],
        sshHostKeys: [String] = [],
        sshHostKeyAlgorithms: [String] = []
    ) {
        self.superrayEngine = .extraCore
        self.proto = proto
        self.server = server
        self.port = port
        self.uuid = uuid
        self.password = password
        self.congestionControl = congestionControl
        self.udpRelayMode = udpRelayMode
        self.zeroRTTHandshake = zeroRTTHandshake
        self.sni = sni
        self.disableSNI = disableSNI
        self.alpn = alpn ?? (proto == .tuic ? ["h3"] : [])
        self.utlsFingerprint = utlsFingerprint
        self.skipCertVerify = skipCertVerify
        self.minIdleSession = minIdleSession
        self.sshUser = sshUser
        self.sshPrivateKeyPEM = sshPrivateKeyPEM
        self.sshPrivateKeyPassphrase = sshPrivateKeyPassphrase
        self.sshClientVersion = sshClientVersion
        self.shadowTLSVersion = shadowTLSVersion
        self.innerSSMethod = innerSSMethod
        self.innerSSPassword = innerSSPassword
        self.tuicHeartbeat = tuicHeartbeat
        self.idleSessionCheckInterval = idleSessionCheckInterval
        self.idleSessionTimeout = idleSessionTimeout
        self.paddingScheme = paddingScheme
        self.sshHostKeys = sshHostKeys
        self.sshHostKeyAlgorithms = sshHostKeyAlgorithms
    }

    private enum CodingKeys: String, CodingKey {
        case superrayEngine, proto, server, port, uuid, password
        case congestionControl, udpRelayMode, zeroRTTHandshake
        case sni, disableSNI, alpn, utlsFingerprint, skipCertVerify, minIdleSession
        case sshUser, sshPrivateKeyPEM, sshPrivateKeyPassphrase, sshClientVersion
        case shadowTLSVersion, innerSSMethod, innerSSPassword
        case tuicHeartbeat, idleSessionCheckInterval, idleSessionTimeout, paddingScheme
        case sshHostKeys, sshHostKeyAlgorithms
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.superrayEngine = (try? c.decode(SuperRayEngineKind.self, forKey: .superrayEngine)) ?? .extraCore
        let decodedProto = (try? c.decode(ExtraCoreProtocolKind.self, forKey: .proto)) ?? .tuic
        self.proto = decodedProto
        self.server = (try? c.decode(String.self, forKey: .server)) ?? ""
        self.port = (try? c.decode(Int.self, forKey: .port)) ?? decodedProto.defaultPort
        self.uuid = (try? c.decode(String.self, forKey: .uuid)) ?? ""
        self.password = (try? c.decode(String.self, forKey: .password)) ?? ""
        self.congestionControl = (try? c.decode(String.self, forKey: .congestionControl)) ?? "bbr"
        self.udpRelayMode = (try? c.decode(String.self, forKey: .udpRelayMode)) ?? "native"
        self.zeroRTTHandshake = (try? c.decode(Bool.self, forKey: .zeroRTTHandshake)) ?? false
        self.sni = (try? c.decode(String.self, forKey: .sni)) ?? ""
        self.disableSNI = (try? c.decode(Bool.self, forKey: .disableSNI)) ?? false
        self.alpn = (try? c.decode([String].self, forKey: .alpn)) ?? (decodedProto == .tuic ? ["h3"] : [])
        self.utlsFingerprint = (try? c.decode(String.self, forKey: .utlsFingerprint)) ?? "chrome"
        self.skipCertVerify = (try? c.decode(Bool.self, forKey: .skipCertVerify)) ?? false
        self.minIdleSession = (try? c.decode(Int.self, forKey: .minIdleSession)) ?? 0
        self.sshUser = (try? c.decode(String.self, forKey: .sshUser)) ?? "root"
        self.sshPrivateKeyPEM = (try? c.decode(String.self, forKey: .sshPrivateKeyPEM)) ?? ""
        self.sshPrivateKeyPassphrase = (try? c.decode(String.self, forKey: .sshPrivateKeyPassphrase)) ?? ""
        self.sshClientVersion = (try? c.decode(String.self, forKey: .sshClientVersion)) ?? ""
        self.shadowTLSVersion = (try? c.decode(Int.self, forKey: .shadowTLSVersion)) ?? 3
        self.innerSSMethod = (try? c.decode(String.self, forKey: .innerSSMethod)) ?? "2022-blake3-aes-128-gcm"
        self.innerSSPassword = (try? c.decode(String.self, forKey: .innerSSPassword)) ?? ""
        self.tuicHeartbeat = (try? c.decode(String.self, forKey: .tuicHeartbeat)) ?? ""
        self.idleSessionCheckInterval = (try? c.decode(String.self, forKey: .idleSessionCheckInterval)) ?? ""
        self.idleSessionTimeout = (try? c.decode(String.self, forKey: .idleSessionTimeout)) ?? ""
        self.paddingScheme = (try? c.decode([String].self, forKey: .paddingScheme)) ?? []
        self.sshHostKeys = (try? c.decode([String].self, forKey: .sshHostKeys)) ?? []
        self.sshHostKeyAlgorithms = (try? c.decode([String].self, forKey: .sshHostKeyAlgorithms)) ?? []
    }

    public func buildExtendedOutbounds(primaryTag: String = "proxy") -> [[String: Any]] {
        let cleanServer = server.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSNI = sni.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cleanServer : sni.trimmingCharacters(in: .whitespacesAndNewlines)

        switch proto {
        case .tuic:
            var tlsObj: [String: Any] = [
                "enabled": true,
                "server_name": cleanSNI,
                "disable_sni": disableSNI,
                "insecure": skipCertVerify,
            ]
            let cleanALPN = alpn.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !cleanALPN.isEmpty {
                tlsObj["alpn"] = cleanALPN
            }
            var out: [String: Any] = [
                "type": "tuic",
                "tag": primaryTag,
                "server": cleanServer,
                "server_port": port,
                "uuid": uuid.trimmingCharacters(in: .whitespacesAndNewlines),
                "password": password,
                "congestion_control": congestionControl.isEmpty ? "bbr" : congestionControl,
                "udp_relay_mode": udpRelayMode.isEmpty ? "native" : udpRelayMode,
                "zero_rtt_handshake": zeroRTTHandshake,
                "tls": tlsObj,
            ]
            let hb = tuicHeartbeat.trimmingCharacters(in: .whitespacesAndNewlines)
            if !hb.isEmpty {
                out["heartbeat"] = hb
            }
            return [out]

        case .anytls:
            var tlsObj: [String: Any] = [
                "enabled": true,
                "server_name": cleanSNI,
                "disable_sni": disableSNI,
                "insecure": skipCertVerify,
            ]
            // AnyTLS operates strictly over TCP+TLS; filter out stale QUIC-only "h3" ALPN tokens
            let cleanALPN = alpn
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.lowercased() != "h3" }
            if !cleanALPN.isEmpty {
                tlsObj["alpn"] = cleanALPN
            }
            if !utlsFingerprint.isEmpty {
                tlsObj["utls"] = [
                    "enabled": true,
                    "fingerprint": utlsFingerprint,
                ]
            }
            var out: [String: Any] = [
                "type": "anytls",
                "tag": primaryTag,
                "server": cleanServer,
                "server_port": port,
                "password": password,
                "tls": tlsObj,
            ]
            if minIdleSession > 0 {
                out["min_idle_session"] = minIdleSession
            }
            let checkInt = idleSessionCheckInterval.trimmingCharacters(in: .whitespacesAndNewlines)
            if !checkInt.isEmpty {
                out["idle_session_check_interval"] = checkInt
            }
            let idleTo = idleSessionTimeout.trimmingCharacters(in: .whitespacesAndNewlines)
            if !idleTo.isEmpty {
                out["idle_session_timeout"] = idleTo
            }
            let cleanPad = paddingScheme.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !cleanPad.isEmpty {
                out["padding_scheme"] = cleanPad
            }
            return [out]

        case .ssh:
            var out: [String: Any] = [
                "type": "ssh",
                "tag": primaryTag,
                "server": cleanServer,
                "server_port": port > 0 ? port : 22,
                "user": sshUser.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "root" : sshUser.trimmingCharacters(in: .whitespacesAndNewlines),
            ]
            if !password.isEmpty {
                out["password"] = password
            }
            let cleanKey = sshPrivateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanKey.isEmpty {
                out["private_key"] = cleanKey
                if !sshPrivateKeyPassphrase.isEmpty {
                    out["private_key_passphrase"] = sshPrivateKeyPassphrase
                }
            }
            let cleanVer = sshClientVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanVer.isEmpty {
                out["client_version"] = cleanVer
            }
            let cleanHostKeys = sshHostKeys.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !cleanHostKeys.isEmpty {
                out["host_key"] = cleanHostKeys
            }
            let cleanAlgos = sshHostKeyAlgorithms.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !cleanAlgos.isEmpty {
                out["host_key_algorithms"] = cleanAlgos
            }
            return [out]

        case .shadowtls:
            let detourTag = "\(primaryTag)-stls-detour"
            var tlsObj: [String: Any] = [
                "enabled": true,
                "server_name": cleanSNI,
                "disable_sni": disableSNI,
                "insecure": skipCertVerify,
            ]
            let cleanALPN = alpn
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.lowercased() != "h3" }
            if !cleanALPN.isEmpty {
                tlsObj["alpn"] = cleanALPN
            }
            if !utlsFingerprint.isEmpty {
                tlsObj["utls"] = [
                    "enabled": true,
                    "fingerprint": utlsFingerprint,
                ]
            }
            let innerSS: [String: Any] = [
                "type": "shadowsocks",
                "tag": primaryTag,
                "detour": detourTag,
                "method": innerSSMethod.isEmpty ? "2022-blake3-aes-128-gcm" : innerSSMethod,
                "password": innerSSPassword,
            ]
            let outerSTLS: [String: Any] = [
                "type": "shadowtls",
                "tag": detourTag,
                "server": cleanServer,
                "server_port": port,
                "version": max(1, min(3, shadowTLSVersion)),
                "password": password,
                "tls": tlsObj,
            ]
            return [innerSS, outerSTLS]
        }
    }

    public func buildBridgeConfigJSON(listenPort: Int) throws -> String {
        let root: [String: Any] = [
            "log": ["disabled": true],
            "inbounds": [
                [
                    "type": "mixed",
                    "tag": "in-bridge",
                    "listen": SuperRayConstants.proxyHost,
                    "listen_port": listenPort,
                ],
            ],
            "outbounds": buildExtendedOutbounds(primaryTag: "proxy"),
        ]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.withoutEscapingSlashes])
        guard let str = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "SuperExtraCore", code: -1)
        }
        return str
    }

    public func buildPingOutboundsFragmentJSON() throws -> String {
        let list = buildExtendedOutbounds(primaryTag: "proxy")
        let pieces: [String] = try list.map { item in
            let d = try JSONSerialization.data(withJSONObject: item, options: [.withoutEscapingSlashes])
            return String(data: d, encoding: .utf8) ?? "{}"
        }
        return pieces.joined(separator: ",")
    }
}

// MARK: - 2. Tor Onion Routing Specification (Tor 0.4.9.18 Embedded Core + Multi-Hop Chain)

public struct TorOnionNodeSpec: Codable, Equatable, Sendable {
    public var superrayEngine: SuperRayEngineKind = .torOnion
    /// Optional 2-letter ISO country codes for Tor Exit Nodes (e.g. ["CH", "NL", "DE"]). Empty = automatic global exit.
    public var exitCountryCodes: [String]
    public var strictExitNodes: Bool
    /// Optional existing SuperRay proxy node ID used as `Socks5Proxy` front bridge to reach Tor Guards in restricted networks!
    public var frontProxyNodeID: UUID?
    /// Optional custom Tor `Bridge` lines (e.g. vanilla/obfs bridge endpoints).
    public var customBridges: [String]
    /// Enables `IsolateDestAddr` per target host on Tor's SOCKS port so different websites never share the same circuit.
    public var isolateDestinationAddress: Bool
    /// Enables `AutomapHostsOnResolve 1` for seamless `*.onion` v3 Hidden Service resolution.
    public var enableOnionDNSMapping: Bool

    public init(
        exitCountryCodes: [String] = [],
        strictExitNodes: Bool = false,
        frontProxyNodeID: UUID? = nil,
        customBridges: [String] = [],
        isolateDestinationAddress: Bool = true,
        enableOnionDNSMapping: Bool = true
    ) {
        self.superrayEngine = .torOnion
        self.exitCountryCodes = exitCountryCodes
        self.strictExitNodes = strictExitNodes
        self.frontProxyNodeID = frontProxyNodeID
        self.customBridges = customBridges
        self.isolateDestinationAddress = isolateDestinationAddress
        self.enableOnionDNSMapping = enableOnionDNSMapping
    }
}

// MARK: - 3. OpenVPN Specification (SuperRay Native OpenVPN L3 Core)

public struct OpenVPNNodeSpec: Codable, Equatable, Sendable {
    public var superrayEngine: SuperRayEngineKind = .openVPN
    /// Either a complete imported `.ovpn` file text OR synthesized from the visual fields below.
    public var useRawOVPNText: Bool
    public var rawOVPNContent: String
    public var remoteHost: String
    public var remotePort: Int
    /// `"udp"` or `"tcp"`
    public var transportProtocol: String
    public var cipher: String
    public var digest: String
    public var username: String
    public var password: String
    public var caCertPEM: String
    public var clientCertPEM: String
    public var clientKeyPEM: String
    public var clientKeyPassphrase: String
    /// `"none"`, `"tls-auth"`, `"tls-crypt"`, `"tls-crypt-v2"`
    public var tlsWrapDirective: String
    public var tlsWrapKeyPEM: String
    /// `"1"`, `"0"`, or `"bidirectional"` (used for `tls-auth`)
    public var keyDirection: String

    public init(
        useRawOVPNText: Bool = false,
        rawOVPNContent: String = "",
        remoteHost: String = "",
        remotePort: Int = 1194,
        transportProtocol: String = "udp",
        cipher: String = "AES-256-GCM",
        digest: String = "SHA256",
        username: String = "",
        password: String = "",
        caCertPEM: String = "",
        clientCertPEM: String = "",
        clientKeyPEM: String = "",
        clientKeyPassphrase: String = "",
        tlsWrapDirective: String = "none",
        tlsWrapKeyPEM: String = "",
        keyDirection: String = "1"
    ) {
        self.superrayEngine = .openVPN
        self.useRawOVPNText = useRawOVPNText
        self.rawOVPNContent = rawOVPNContent
        self.remoteHost = remoteHost
        self.remotePort = remotePort
        self.transportProtocol = transportProtocol
        self.cipher = cipher
        self.digest = digest
        self.username = username
        self.password = password
        self.caCertPEM = caCertPEM
        self.clientCertPEM = clientCertPEM
        self.clientKeyPEM = clientKeyPEM
        self.clientKeyPassphrase = clientKeyPassphrase
        self.tlsWrapDirective = tlsWrapDirective
        self.tlsWrapKeyPEM = tlsWrapKeyPEM
        self.keyDirection = keyDirection
    }

    private enum CodingKeys: String, CodingKey {
        case superrayEngine, useRawOVPNText, rawOVPNContent
        case remoteHost, remotePort, transportProtocol
        case cipher, digest, username, password
        case caCertPEM, clientCertPEM, clientKeyPEM, clientKeyPassphrase
        case tlsWrapDirective, tlsWrapKeyPEM, keyDirection
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.superrayEngine = (try? c.decode(SuperRayEngineKind.self, forKey: .superrayEngine)) ?? .openVPN
        let rawContent = (try? c.decode(String.self, forKey: .rawOVPNContent)) ?? ""
        self.rawOVPNContent = rawContent
        self.useRawOVPNText = (try? c.decode(Bool.self, forKey: .useRawOVPNText))
            ?? !rawContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        self.remoteHost = (try? c.decode(String.self, forKey: .remoteHost)) ?? ""
        self.remotePort = (try? c.decode(Int.self, forKey: .remotePort)) ?? 1194
        self.transportProtocol = (try? c.decode(String.self, forKey: .transportProtocol)) ?? "udp"
        self.cipher = (try? c.decode(String.self, forKey: .cipher)) ?? "AES-256-GCM"
        self.digest = (try? c.decode(String.self, forKey: .digest)) ?? "SHA256"
        self.username = (try? c.decode(String.self, forKey: .username)) ?? ""
        self.password = (try? c.decode(String.self, forKey: .password)) ?? ""
        self.caCertPEM = (try? c.decode(String.self, forKey: .caCertPEM)) ?? ""
        self.clientCertPEM = (try? c.decode(String.self, forKey: .clientCertPEM)) ?? ""
        self.clientKeyPEM = (try? c.decode(String.self, forKey: .clientKeyPEM)) ?? ""
        self.clientKeyPassphrase = (try? c.decode(String.self, forKey: .clientKeyPassphrase)) ?? ""
        self.tlsWrapDirective = (try? c.decode(String.self, forKey: .tlsWrapDirective)) ?? "none"
        self.tlsWrapKeyPEM = (try? c.decode(String.self, forKey: .tlsWrapKeyPEM)) ?? ""
        self.keyDirection = (try? c.decode(String.self, forKey: .keyDirection)) ?? "1"
    }

    public init(rawOVPNText: String) {
        self.init(
            useRawOVPNText: !rawOVPNText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            rawOVPNContent: rawOVPNText
        )
        self.hydrateFieldsFromRawOVPNIfNeeded()
    }

    public var rawOVPNText: String {
        get { rawOVPNContent }
        set {
            rawOVPNContent = newValue
            useRawOVPNText = !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Hydrates form fields (`<ca>`, `<cert>`, `<key>`, `<tls-auth>`, `<tls-crypt>`, `<tls-crypt-v2>`, `cipher`, `auth`, `key-direction`, `remote`, `proto`)
    /// from `rawOVPNContent` so switching between `.ovpn` text mode and Visual Form mode never loses certificates or parameters.
    public mutating func hydrateFieldsFromRawOVPNIfNeeded() {
        let text = rawOVPNContent
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        func extractBlock(_ tag: String) -> String? {
            let open = "<\(tag)>"
            let close = "</\(tag)>"
            guard let r1 = text.range(of: open, options: .caseInsensitive),
                  let r2 = text.range(of: close, options: .caseInsensitive, range: r1.upperBound..<text.endIndex) else {
                return nil
            }
            let inner = String(text[r1.upperBound..<r2.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            return inner.isEmpty ? nil : inner
        }

        if caCertPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let ca = extractBlock("ca") {
            caCertPEM = ca
        }
        if clientCertPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let cert = extractBlock("cert") {
            clientCertPEM = cert
        }
        if clientKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let key = extractBlock("key") {
            clientKeyPEM = key
        }
        if tlsWrapKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let tc2 = extractBlock("tls-crypt-v2") {
                tlsWrapDirective = "tls-crypt-v2"
                tlsWrapKeyPEM = tc2
            } else if let tc = extractBlock("tls-crypt") {
                tlsWrapDirective = "tls-crypt"
                tlsWrapKeyPEM = tc
            } else if let ta = extractBlock("tls-auth") {
                tlsWrapDirective = "tls-auth"
                tlsWrapKeyPEM = ta
            }
        }
        if username.isEmpty, let authBlock = extractBlock("auth-user-pass") {
            let authLines = authBlock.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if authLines.count >= 1 { username = authLines[0] }
            if authLines.count >= 2 && password.isEmpty { password = authLines[1] }
        }

        var inTag = false
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(";") { continue }
            if line.hasPrefix("<") && !line.hasPrefix("</") { inTag = true; continue }
            if line.hasPrefix("</") { inTag = false; continue }
            if inTag { continue }

            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let directive = parts.first?.lowercased() else { continue }
            switch directive {
            case "remote":
                if remoteHost.isEmpty && parts.count >= 2 {
                    remoteHost = parts[1]
                    if parts.count >= 3, let p = Int(parts[2]), p > 0 { remotePort = p }
                    if parts.count >= 4 {
                        transportProtocol = parts[3].lowercased().hasPrefix("tcp") ? "tcp" : "udp"
                    }
                }
            case "proto":
                if parts.count >= 2 {
                    transportProtocol = parts[1].lowercased().hasPrefix("tcp") ? "tcp" : "udp"
                }
            case "cipher":
                if parts.count >= 2 {
                    cipher = parts[1].uppercased()
                }
            case "data-ciphers":
                if parts.count >= 2 {
                    let firstCipher = parts[1].split(separator: ":").first.map(String.init) ?? ""
                    if !firstCipher.isEmpty { cipher = firstCipher.uppercased() }
                }
            case "auth":
                if parts.count >= 2 {
                    digest = parts[1].uppercased()
                }
            case "key-direction":
                if parts.count >= 2 {
                    let kd = parts[1]
                    if kd == "0" || kd == "1" { keyDirection = kd }
                }
            case "tls-auth":
                if parts.count >= 3 {
                    let kd = parts[2]
                    if kd == "0" || kd == "1" { keyDirection = kd }
                }
            default:
                break
            }
        }
    }

    public func effectiveOVPNText() -> String {
        var baseText: String
        if useRawOVPNText && !rawOVPNContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            baseText = rawOVPNContent
        } else {
            var lines: [String] = [
                "client",
                "dev tun",
                "proto \(transportProtocol.lowercased() == "tcp" ? "tcp" : "udp")",
                "remote \(remoteHost.trimmingCharacters(in: .whitespacesAndNewlines)) \(remotePort > 0 ? remotePort : 1194)",
                "resolv-retry infinite",
                "nobind",
                "persist-key",
                "persist-tun",
                "remote-cert-tls server",
                "cipher \(cipher.isEmpty ? "AES-256-GCM" : cipher)",
                "auth \(digest.isEmpty ? "SHA256" : digest)",
            ]
            if !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("auth-user-pass")
            }
            let cleanCA = caCertPEM.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanCA.isEmpty {
                lines.append("<ca>\n\(cleanCA)\n</ca>")
            }
            let cleanCert = clientCertPEM.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanCert.isEmpty {
                lines.append("<cert>\n\(cleanCert)\n</cert>")
            }
            let cleanKey = clientKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanKey.isEmpty {
                lines.append("<key>\n\(cleanKey)\n</key>")
            }
            let cleanWrapKey = tlsWrapKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines)
            if tlsWrapDirective != "none" && !cleanWrapKey.isEmpty {
                if tlsWrapDirective == "tls-auth" {
                    if keyDirection == "0" || keyDirection == "1" {
                        lines.append("key-direction \(keyDirection)")
                    }
                    lines.append("<tls-auth>\n\(cleanWrapKey)\n</tls-auth>")
                } else if tlsWrapDirective == "tls-crypt-v2" {
                    lines.append("<tls-crypt-v2>\n\(cleanWrapKey)\n</tls-crypt-v2>")
                } else {
                    lines.append("<tls-crypt>\n\(cleanWrapKey)\n</tls-crypt>")
                }
            }
            baseText = lines.joined(separator: "\n")
        }
        if !clientKeyPassphrase.isEmpty {
            let b64 = Data(clientKeyPassphrase.utf8).base64EncodedString()
            baseText += "\n#superray-key-passphrase \(b64)"
        }
        return baseText
    }
}

// MARK: - 4. Apple Native IKEv2 / Cisco IPsec & System L2TP over IPsec Specification

public enum IPSecAuthenticationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case eapUsernamePassword
    case sharedSecretPSK
    case certificatePKCS12

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .eapUsernamePassword:
            return "EAP 账号密码"
        case .sharedSecretPSK:
            return "预共享密钥 (PSK)"
        case .certificatePKCS12:
            return "PKCS#12 证书"
        }
    }
}

public struct NativeSystemVPNNodeSpec: Codable, Equatable, Sendable {
    /// `.appleIKEv2`, `.appleCiscoIPSec`, or `.systemL2TP`
    public var superrayEngine: SuperRayEngineKind
    public var serverAddress: String
    public var remoteIdentifier: String
    public var localIdentifier: String
    public var authStyle: IPSecAuthenticationStyle
    public var username: String
    public var password: String
    public var sharedSecret: String
    /// Base64-encoded `.p12` client identity certificate bundle (optional)
    public var pkcs12Base64: String
    public var pkcs12Passphrase: String
    /// `"AES-256-GCM"`, `"AES-256"`, `"ChaCha20Poly1305"`
    public var ikeEncryption: String
    public var enablePFS: Bool
    public var enableMOBIKE: Bool
    public var sendAllTraffic: Bool

    public init(
        superrayEngine: SuperRayEngineKind = .appleIKEv2,
        serverAddress: String = "",
        remoteIdentifier: String = "",
        localIdentifier: String = "",
        authStyle: IPSecAuthenticationStyle = .eapUsernamePassword,
        username: String = "",
        password: String = "",
        sharedSecret: String = "",
        pkcs12Base64: String = "",
        pkcs12Passphrase: String = "",
        ikeEncryption: String = "Auto",
        enablePFS: Bool = true,
        enableMOBIKE: Bool = true,
        sendAllTraffic: Bool = true
    ) {
        self.superrayEngine = superrayEngine
        self.serverAddress = serverAddress
        self.remoteIdentifier = remoteIdentifier
        self.localIdentifier = localIdentifier
        self.authStyle = authStyle
        self.username = username
        self.password = password
        self.sharedSecret = sharedSecret
        self.pkcs12Base64 = pkcs12Base64
        self.pkcs12Passphrase = pkcs12Passphrase
        self.ikeEncryption = ikeEncryption
        self.enablePFS = enablePFS
        self.enableMOBIKE = enableMOBIKE
        self.sendAllTraffic = sendAllTraffic
    }
}

// MARK: - Sidecar Plans Embedded in `StartTunnelSnapshot`

public struct ExtraCoreSidecarPlan: Codable, Equatable, Sendable {
    public var listenPort: Int
    public var engineConfigJSON: String

    public init(listenPort: Int, engineConfigJSON: String) {
        self.listenPort = listenPort
        self.engineConfigJSON = engineConfigJSON
    }

    private enum CodingKeys: String, CodingKey {
        case listenPort
        case engineConfigJSON
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.listenPort = try container.decode(Int.self, forKey: .listenPort)
        self.engineConfigJSON = try container.decodeIfPresent(String.self, forKey: .engineConfigJSON) ?? "{}"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(listenPort, forKey: .listenPort)
        try container.encode(engineConfigJSON, forKey: .engineConfigJSON)
    }
}

public struct TorSidecarPlan: Codable, Equatable, Sendable {
    public var spec: TorOnionNodeSpec
    public var socksPort: Int
    public var controlPort: Int
    public var dnsPort: Int
    public var frontSocksPort: Int?

    public init(
        spec: TorOnionNodeSpec,
        socksPort: Int,
        controlPort: Int,
        dnsPort: Int,
        frontSocksPort: Int? = nil
    ) {
        self.spec = spec
        self.socksPort = socksPort
        self.controlPort = controlPort
        self.dnsPort = dnsPort
        self.frontSocksPort = frontSocksPort
    }
}

// MARK: - JSON Envelope Detector

public enum MultiEngineEnvelopeParser {
    public static func detectEngine(from jsonText: String) -> SuperRayEngineKind {
        guard let data = jsonText.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rawEngine = obj["superrayEngine"] as? String,
              let kind = SuperRayEngineKind(rawValue: rawEngine) else {
            return .xray
        }
        return kind
    }

    public static func decodeExtraCore(from jsonText: String) -> ExtraCoreNodeSpec? {
        guard let data = jsonText.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ExtraCoreNodeSpec.self, from: data)
    }

    public static func decodeTor(from jsonText: String) -> TorOnionNodeSpec? {
        guard let data = jsonText.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TorOnionNodeSpec.self, from: data)
    }

    public static func decodeOpenVPN(from jsonText: String) -> OpenVPNNodeSpec? {
        guard let data = jsonText.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(OpenVPNNodeSpec.self, from: data)
    }

    public static func decodeSystemVPN(from jsonText: String) -> NativeSystemVPNNodeSpec? {
        guard let data = jsonText.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(NativeSystemVPNNodeSpec.self, from: data)
    }

    public static func decodeNativeSystemVPN(from jsonText: String) -> NativeSystemVPNNodeSpec? {
        decodeSystemVPN(from: jsonText)
    }

    public static func encodePrettyJSON<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

// MARK: - Runtime Controller 1: SuperExtraCoreBridge (`SuperExtraCore.xcframework`)

public enum SuperExtraCoreBridge {
    public static func versionString() -> String {
        guard let ptr = SuperExtraCore_Version() else { return "1.0.0" }
        defer { SuperExtraCore_FreeString(ptr) }
        return String(cString: ptr)
    }

    public static func validateConfigJSON(_ configJSON: String) throws {
        let reply: [String: Any] = configJSON.withCString { cStr in
            guard let ptr = SuperExtraCore_TestConfig(cStr) else { return ["ok": false] }
            defer { SuperExtraCore_FreeString(ptr) }
            let str = String(cString: ptr)
            return (try? JSONSerialization.jsonObject(with: Data(str.utf8))) as? [String: Any] ?? ["ok": false]
        }
        if (reply["ok"] as? Bool) != true {
            let err = (reply["error"] as? String) ?? "节点协议参数校验未通过"
            throw NSError(domain: "SuperExtraCore", code: -2, userInfo: [NSLocalizedDescriptionKey: err])
        }
    }

    @discardableResult
    public static func startSidecars(_ plans: [ExtraCoreSidecarPlan]) throws -> [Int32] {
        guard !plans.isEmpty else { return [] }
        stopAll()
        var handles: [Int32] = []
        do {
            for plan in plans {
                let reply: [String: Any] = plan.engineConfigJSON.withCString { cStr in
                    guard let ptr = SuperExtraCore_StartInstance(cStr) else { return ["ok": false] }
                    defer { SuperExtraCore_FreeString(ptr) }
                    let str = String(cString: ptr)
                    return (try? JSONSerialization.jsonObject(with: Data(str.utf8))) as? [String: Any] ?? ["ok": false]
                }
                guard (reply["ok"] as? Bool) == true,
                      let idNum = reply["id"] as? NSNumber else {
                    let err = (reply["error"] as? String) ?? "启动扩展协议隧道失败"
                    throw NSError(domain: "SuperExtraCore", code: -3, userInfo: [NSLocalizedDescriptionKey: err])
                }
                handles.append(idNum.int32Value)
                guard waitForLoopbackPortReady(plan.listenPort, maxWaitMs: 800) else {
                    throw NSError(
                        domain: "SuperExtraCore",
                        code: -4,
                        userInfo: [NSLocalizedDescriptionKey: "本地回环代理端口 \(plan.listenPort) 未就绪"]
                    )
                }
            }
            return handles
        } catch {
            stopInstances(handles)
            throw error
        }
    }

    private static func waitForLoopbackPortReady(_ port: Int, maxWaitMs: Int) -> Bool {
        let attempts = max(1, maxWaitMs / 20)
        for idx in 0..<attempts {
            let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
            if fd >= 0 {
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
                Darwin.close(fd)
                if rc == 0 {
                    return true
                }
            }
            if idx + 1 < attempts {
                usleep(20_000)
            }
        }
        return false
    }

    public static func allocateEphemeralLoopbackPort() -> Int? {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { return nil }
        var assigned = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let got = withUnsafeMutablePointer(to: &assigned) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.getsockname(fd, sockPtr, &len)
            }
        }
        guard got == 0 else { return nil }
        return Int(UInt16(bigEndian: assigned.sin_port))
    }

    /// Starts an isolated loopback sidecar instance without disturbing active tunnel instances (used for chained ping probes).
    public static func startEphemeralInstance(listenPort: Int, configJSON: String) -> Int32? {
        let reply: [String: Any] = configJSON.withCString { cStr in
            guard let ptr = SuperExtraCore_StartInstance(cStr) else { return ["ok": false] }
            defer { SuperExtraCore_FreeString(ptr) }
            let str = String(cString: ptr)
            return (try? JSONSerialization.jsonObject(with: Data(str.utf8))) as? [String: Any] ?? ["ok": false]
        }
        guard (reply["ok"] as? Bool) == true,
              let idNum = reply["id"] as? NSNumber else {
            return nil
        }
        let handle = idNum.int32Value
        guard waitForLoopbackPortReady(listenPort, maxWaitMs: 600) else {
            stopInstances([handle])
            return nil
        }
        return handle
    }

    public static func stopInstances(_ ids: [Int32]) {
        for id in ids {
            if let ptr = SuperExtraCore_StopInstance(id) {
                SuperExtraCore_FreeString(ptr)
            }
        }
    }

    public static func stopAll() {
        SuperExtraCore_StopAll()
    }

    public static func pingSpec(
        _ spec: ExtraCoreNodeSpec,
        testURL: String,
        timeoutSeconds: Int
    ) async -> (delayMs: Int?, error: String?) {
        guard let fragment = try? spec.buildPingOutboundsFragmentJSON() else {
            return (nil, "无效的节点配置")
        }
        let toMs = Int32(max(2000, min(15_000, timeoutSeconds * 1000)))
        return await Task.detached(priority: .userInitiated) {
            let reply: [String: Any] = fragment.withCString { outCStr in
                testURL.withCString { urlCStr in
                    guard let ptr = SuperExtraCore_PingOutbound(outCStr, urlCStr, toMs) else {
                        return ["ok": false, "error": "连接超时"]
                    }
                    defer { SuperExtraCore_FreeString(ptr) }
                    let text = String(cString: ptr)
                    return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? ["ok": false]
                }
            }
            if (reply["ok"] as? Bool) == true,
               let ms = (reply["delayMs"] as? NSNumber)?.intValue,
               ms > 0 {
                return (ms, nil)
            }
            return (nil, (reply["error"] as? String) ?? "连接超时")
        }.value
    }
}

// MARK: - Runtime Controller 2: TorOnionRuntimeController (`tor-nolzma.xcframework`)

public final class TorOnionRuntimeController: @unchecked Sendable {
    public static let shared = TorOnionRuntimeController()

    private let lock = NSLock()
    private var activeControlPort: Int?
    private var activeCookieFileURL: URL?
    private var activeSocksPort: Int?
    private var isThreadRunning = false
    private let threadDoneCondition = NSCondition()

    private init() {}

    public static func versionString() -> String {
        guard let ptr = tor_api_get_provider_version() else { return "tor 0.4.9.18" }
        return String(cString: ptr)
    }

    public func start(plan: TorSidecarPlan) async throws {
        await stop()

        if readThreadRunningState() {
            await Task.detached(priority: .utility) {
                self.waitForThreadExitSync(timeoutSeconds: 2.0)
            }.value
            if readThreadRunningState() {
                throw NSError(
                    domain: "TorOnionEngine",
                    code: -11,
                    userInfo: [NSLocalizedDescriptionKey: "上一轮 Tor 洋葱路由线程正在安全退出，请稍候 1~2 秒后再试。"]
                )
            }
        }

        let cleanBridges = plan.spec.customBridges
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let unsupportedPTPrefixes = ["obfs4 ", "obfs3 ", "snowflake ", "webtunnel ", "meek_lite ", "meek ", "conjure "]
        for bridgeLine in cleanBridges {
            var normalized = bridgeLine.lowercased()
            if normalized.hasPrefix("bridge ") {
                normalized = String(normalized.dropFirst("bridge ".count)).trimmingCharacters(in: .whitespaces)
            }
            if let matchedPT = unsupportedPTPrefixes.first(where: { normalized.hasPrefix($0) }) {
                let ptName = matchedPT.trimmingCharacters(in: .whitespaces)
                throw NSError(
                    domain: "TorOnionEngine",
                    code: -12,
                    userInfo: [NSLocalizedDescriptionKey: "系统沙盒禁止拉起外部可插拔传输子进程 (\(ptName))。请改用原生 IP:Port [指纹] 网桥，或在「前置跳板节点」中任选一个代理节点直连 Tor 网络。"]
                )
            }
        }

        let fm = FileManager.default
        let dataDir = SuperRayConstants.runtimeDirectoryURL().appendingPathComponent("tor-data", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dataDir.path)

        let cookieURL = dataDir.appendingPathComponent("control_auth_cookie")
        try? fm.removeItem(at: cookieURL)
        let logURL = SuperRayConstants.runtimeDirectoryURL().appendingPathComponent("tor.log")

        var args: [String] = [
            "tor",
            "--DataDirectory", dataDir.path,
            "--SocksPort", "127.0.0.1:\(plan.socksPort)\(plan.spec.isolateDestinationAddress ? " IsolateDestAddr" : "")",
            "--ControlPort", "127.0.0.1:\(plan.controlPort)",
            "--CookieAuthentication", "1",
            "--CookieAuthFile", cookieURL.path,
            "--AvoidDiskWrites", "1",
            "--ClientOnly", "1",
            "--Log", "notice file \(logURL.path)",
        ]

        if plan.spec.enableOnionDNSMapping && plan.dnsPort > 0 {
            args.append(contentsOf: [
                "--DNSPort", "127.0.0.1:\(plan.dnsPort)",
                "--AutomapHostsOnResolve", "1",
                "--VirtualAddrNetworkIPv4", "198.19.0.0/16",
            ])
        }

        if let frontPort = plan.frontSocksPort, frontPort > 0 {
            args.append(contentsOf: [
                "--Socks5Proxy", "127.0.0.1:\(frontPort)",
            ])
        }

        let cleanCountries = plan.spec.exitCountryCodes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { $0.count == 2 }
        if !cleanCountries.isEmpty {
            let formatted = cleanCountries.map { "{\($0)}" }.joined(separator: ",")
            args.append(contentsOf: ["--ExitNodes", formatted])
            if plan.spec.strictExitNodes {
                args.append(contentsOf: ["--StrictNodes", "1"])
            }
        }

        if !cleanBridges.isEmpty {
            args.append(contentsOf: ["--UseBridges", "1"])
            for b in cleanBridges {
                var cleanLine = b
                if cleanLine.lowercased().hasPrefix("bridge ") {
                    cleanLine = String(cleanLine.dropFirst("bridge ".count)).trimmingCharacters(in: .whitespaces)
                }
                args.append(contentsOf: ["--Bridge", cleanLine])
            }
        }

        setActiveEndpoints(controlPort: plan.controlPort, cookieURL: cookieURL, socksPort: plan.socksPort)
        setThreadRunningState(true)

        let capturedArgs = args
        let thread = Thread { [weak self] in
            Self.invokeTorMain(arguments: capturedArgs)
            guard let self else { return }
            self.markThreadFinished()
        }
        thread.name = "com.superray.tor.onion"
        thread.qualityOfService = .userInitiated
        thread.start()

        // Wait up to 4.5s for Tor's local SOCKS5 & ControlPort to bind and write CookieAuthFile
        for _ in 0..<45 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if fm.fileExists(atPath: cookieURL.path) && Self.isLocalPortOpen(plan.socksPort) {
                return
            }
            if !readThreadRunningState() {
                break
            }
        }

        if !Self.isLocalPortOpen(plan.socksPort) {
            await stop()
            throw NSError(
                domain: "TorOnionEngine",
                code: -10,
                userInfo: [NSLocalizedDescriptionKey: "洋葱路由连接组件启动失败，请检查前置跳板或网桥参数格式。"]
            )
        }
    }

    public func rotateNewOnionCircuit() -> Bool {
        guard let reply = sendControlCommand("SIGNAL NEWNYM") else { return false }
        return reply.contains("250 OK")
    }

    public func queryBootstrapProgress() -> (percent: Int, summary: String)? {
        guard let reply = sendControlCommand("GETINFO status/bootstrap-phase") else { return nil }
        var pct = 0
        if let range = reply.range(of: "PROGRESS=") {
            let tail = reply[range.upperBound...]
            let digits = tail.prefix { $0.isNumber }
            pct = Int(digits) ?? 0
        }
        var summary = "Bootstrapping"
        if let sRange = reply.range(of: "SUMMARY=\"") {
            let tail = reply[sRange.upperBound...]
            if let endQuote = tail.firstIndex(of: "\"") {
                summary = String(tail[..<endQuote])
            }
        }
        return (pct, summary)
    }

    public func stop() async {
        let running = readThreadRunningState()

        if running {
            _ = sendControlCommand("SIGNAL HALT")
            await Task.detached(priority: .utility) {
                self.waitForThreadExitSync(timeoutSeconds: 2.2)
            }.value
        }

        setActiveEndpoints(controlPort: nil, cookieURL: nil, socksPort: nil)
    }

    private func setActiveEndpoints(controlPort: Int?, cookieURL: URL?, socksPort: Int?) {
        lock.lock()
        activeControlPort = controlPort
        activeCookieFileURL = cookieURL
        activeSocksPort = socksPort
        lock.unlock()
    }

    private func setThreadRunningState(_ value: Bool) {
        threadDoneCondition.lock()
        isThreadRunning = value
        threadDoneCondition.unlock()
    }

    private func readThreadRunningState() -> Bool {
        threadDoneCondition.lock()
        defer { threadDoneCondition.unlock() }
        return isThreadRunning
    }

    private func markThreadFinished() {
        threadDoneCondition.lock()
        isThreadRunning = false
        threadDoneCondition.broadcast()
        threadDoneCondition.unlock()
    }

    private func waitForThreadExitSync(timeoutSeconds: TimeInterval) {
        threadDoneCondition.lock()
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while isThreadRunning && Date() < deadline {
            threadDoneCondition.wait(until: Date().addingTimeInterval(0.1))
        }
        threadDoneCondition.unlock()
    }

    private func sendControlCommand(_ command: String) -> String? {
        lock.lock()
        let port = activeControlPort
        let cookieURL = activeCookieFileURL
        lock.unlock()

        guard let port, port > 0,
              let cookieURL,
              let cookieData = try? Data(contentsOf: cookieURL),
              !cookieData.isEmpty else {
            return nil
        }

        let cookieHex = cookieData.map { String(format: "%02x", $0) }.joined()
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var tv = timeval(tv_sec: 1, tv_usec: 500_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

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
        guard rc == 0 else { return nil }

        let payload = "AUTHENTICATE \(cookieHex)\r\n\(command)\r\nQUIT\r\n"
        _ = payload.withCString { cStr in
            Darwin.send(fd, cStr, strlen(cStr), 0)
        }

        var buffer = [UInt8](repeating: 0, count: 4096)
        let n = buffer.withUnsafeMutableBytes { rawBuf in
            Darwin.recv(fd, rawBuf.baseAddress, rawBuf.count - 1, 0)
        }
        guard n > 0 else { return nil }
        return String(decoding: buffer.prefix(n), as: UTF8.self)
    }

    private static func invokeTorMain(arguments: [String]) {
        guard let cfg = tor_main_configuration_new() else { return }
        defer { tor_main_configuration_free(cfg) }

        var cStrings: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) }
        cStrings.append(nil)
        defer {
            for ptr in cStrings where ptr != nil {
                free(ptr)
            }
        }

        cStrings.withUnsafeMutableBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            let argc = Int32(arguments.count)
            if tor_main_configuration_set_command_line(cfg, argc, base) == 0 {
                _ = tor_run_main(cfg)
            }
        }
    }

    private static func isLocalPortOpen(_ port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return false }
        defer { close(fd) }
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
        return rc == 0
    }
}

// MARK: - Runtime Controller 3: SuperOpenVPNRuntimeController (`SuperExtraCore.xcframework`)

private let superOpenVPNSettingsCallback: SuperOpenVPNSettingsFn = { ctxPtr, jsonCStr in
    guard let ctxPtr, let jsonCStr else { return }
    let ctrl = Unmanaged<SuperOpenVPNRuntimeController>.fromOpaque(ctxPtr).takeUnretainedValue()
    let jsonText = String(cString: jsonCStr)
    if let settings = SuperOpenVPNRuntimeController.buildTunnelNetworkSettings(fromSettingsJSON: jsonText) {
        ctrl.invokeApplyNetworkSettings(settings)
    }
}

private let superOpenVPNDisconnectCallback: SuperOpenVPNDisconnectFn = { ctxPtr, reasonCStr in
    guard let ctxPtr else { return }
    let ctrl = Unmanaged<SuperOpenVPNRuntimeController>.fromOpaque(ctxPtr).takeUnretainedValue()
    let reason = reasonCStr.map { String(cString: $0) }
    ctrl.recordError(reason, cancelActiveTunnel: true)
}

public final class SuperOpenVPNRuntimeController: @unchecked Sendable {
    public static let shared = SuperOpenVPNRuntimeController()

    private let lock = NSLock()
    private var isRunning = false
    private var receivedBytes: Int64 = 0
    private var sentBytes: Int64 = 0
    private var lastErrorCode: String?
    private var activeTunFD: Int32 = -1
    private var applyNetworkSettingsClosure: ((NEPacketTunnelNetworkSettings) -> Bool)?
    private var tunnelFatalCancelClosure: ((String) -> Void)?

    private init() {}

    public static func versionString() -> String {
        guard let ptr = SuperOpenVPN_Version() else { return "SuperRay-OpenVPN 1.0.0" }
        defer { SuperExtraCore_FreeString(ptr) }
        return String(cString: ptr)
    }

    /// Parses and validates an `OpenVPNNodeSpec` via SuperRay's clean-room native OpenVPN core
    /// and returns a ready-to-boot compiled Profile JSON + extracted endpoint metadata.
    public static func compileAndValidateProfile(
        spec: OpenVPNNodeSpec,
        profileName: String
    ) throws -> (profileJSON: String, host: String, port: Int, proto: String) {
        let ovpnText = spec.effectiveOVPNText()
        let cleanUser = spec.username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPass = spec.password

        let reply: [String: Any] = ovpnText.withCString { ovpnCStr in
            profileName.withCString { nameCStr in
                cleanUser.withCString { userCStr in
                    cleanPass.withCString { passCStr in
                        guard let ptr = SuperOpenVPN_CompileProfile(ovpnCStr, nameCStr, userCStr, passCStr) else {
                            return ["ok": false]
                        }
                        defer { SuperExtraCore_FreeString(ptr) }
                        let str = String(cString: ptr)
                        return (try? JSONSerialization.jsonObject(with: Data(str.utf8))) as? [String: Any] ?? ["ok": false]
                    }
                }
            }
        }

        guard (reply["ok"] as? Bool) == true,
              let profileJSON = reply["profileJSON"] as? String,
              !profileJSON.isEmpty else {
            let errDetail = (reply["error"] as? String)
                ?? "OpenVPN (.ovpn) 配置解析失败，请检查 remote 地址、加密套件与 <ca> 证书块格式。"
            throw NSError(
                domain: "SuperOpenVPN",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: errDetail]
            )
        }

        let extractedHost = (reply["host"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? spec.remoteHost
        let extractedPort = (reply["port"] as? NSNumber)?.intValue
            ?? (spec.remotePort > 0 ? spec.remotePort : 1194)
        let rawProto = (reply["proto"] as? String)?.uppercased()
            ?? spec.transportProtocol.uppercased()
        let extractedProto = rawProto.hasPrefix("TCP") ? "TCP" : "UDP"

        return (profileJSON, extractedHost, extractedPort, extractedProto)
    }

    public func currentTrafficCounters() -> (received: Int64, sent: Int64) {
        var liveRx: Int64 = 0
        var liveTx: Int64 = 0
        SuperOpenVPN_GetStats(&liveRx, &liveTx)

        lock.lock()
        defer { lock.unlock() }
        if isRunning || liveRx > 0 || liveTx > 0 {
            receivedBytes = liveRx
            sentBytes = liveTx
        }
        return (receivedBytes, sentBytes)
    }

    public func updateCounters(received: UInt64, sent: UInt64) {
        lock.lock()
        receivedBytes = Int64(clamping: received)
        sentBytes = Int64(clamping: sent)
        lock.unlock()
    }

    fileprivate func invokeApplyNetworkSettings(_ settings: NEPacketTunnelNetworkSettings) {
        lock.lock()
        let fn = applyNetworkSettingsClosure
        lock.unlock()
        _ = fn?(settings)
    }

    public func recordError(_ code: String?, cancelActiveTunnel: Bool = false) {
        lock.lock()
        lastErrorCode = code
        let cancelFn = cancelActiveTunnel ? tunnelFatalCancelClosure : nil
        lock.unlock()
        if let cancelFn {
            cancelFn(code ?? "OpenVPN connection terminated")
        }
    }

    public func startOnPacketTunnel(
        profileJSON: String,
        tunFD: Int32,
        applySettings: @escaping @Sendable (NEPacketTunnelNetworkSettings) -> Bool,
        onFatalDisconnect: (@Sendable (String) -> Void)? = nil
    ) throws {
        stop()

        lock.lock()
        receivedBytes = 0
        sentBytes = 0
        lastErrorCode = nil
        activeTunFD = tunFD
        applyNetworkSettingsClosure = applySettings
        tunnelFatalCancelClosure = onFatalDisconnect
        lock.unlock()

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let reply: [String: Any] = profileJSON.withCString { profCStr in
            guard let ptr = SuperOpenVPN_StartTunnel(
                profCStr,
                tunFD,
                selfPtr,
                superOpenVPNSettingsCallback,
                superOpenVPNDisconnectCallback
            ) else {
                return ["ok": false]
            }
            defer { SuperExtraCore_FreeString(ptr) }
            let str = String(cString: ptr)
            return (try? JSONSerialization.jsonObject(with: Data(str.utf8))) as? [String: Any] ?? ["ok": false]
        }

        guard (reply["ok"] as? Bool) == true else {
            lock.lock()
            activeTunFD = -1
            applyNetworkSettingsClosure = nil
            tunnelFatalCancelClosure = nil
            lock.unlock()

            let detail = (reply["error"] as? String) ?? "OpenVPN 隧道连接启动失败。"
            throw NSError(
                domain: "SuperOpenVPN",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: detail]
            )
        }

        lock.lock()
        isRunning = true
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        activeTunFD = -1
        applyNetworkSettingsClosure = nil
        tunnelFatalCancelClosure = nil
        lock.unlock()

        if wasRunning {
            SuperOpenVPN_StopTunnel()
        }
    }

    fileprivate static func buildTunnelNetworkSettings(fromSettingsJSON jsonText: String) -> NEPacketTunnelNetworkSettings? {
        guard let data = jsonText.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }

        let resolvedRemote = ((root["resolvedRemoteIP"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawRemote = ((root["remoteHost"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var v4Probe = in_addr()
        var v6Probe = in6_addr()

        var remoteIPv4ToExclude: String?
        var remoteIPv6ToExclude: String?
        let candidateRemote = !resolvedRemote.isEmpty ? resolvedRemote : rawRemote
        let remoteAddress: String
        if !candidateRemote.isEmpty && inet_pton(AF_INET, candidateRemote, &v4Probe) == 1 {
            remoteAddress = candidateRemote
            remoteIPv4ToExclude = candidateRemote
        } else if !candidateRemote.isEmpty && inet_pton(AF_INET6, candidateRemote, &v6Probe) == 1 {
            remoteAddress = candidateRemote
            remoteIPv6ToExclude = candidateRemote
        } else {
            remoteAddress = SuperRayConstants.proxyHost
        }
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: remoteAddress)

        let ipv4Addr = ((root["ipv4Address"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "10.8.0.2"
        let ipv4Mask = ((root["ipv4Mask"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "255.255.255.0"
        let gateway = ((root["gateway"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
        let redirectGateway = (root["redirectGateway"] as? Bool) ?? true

        let v4 = NEIPv4Settings(addresses: [ipv4Addr], subnetMasks: [ipv4Mask])
        var includedV4: [NEIPv4Route] = []
        if let rawRoutes = root["routes"] as? [[String: Any]] {
            for r in rawRoutes {
                let netStr = ((r["network"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let maskStr = ((r["netmask"] as? String) ?? "255.255.255.255").trimmingCharacters(in: .whitespacesAndNewlines)
                let gwStr = ((r["gateway"] as? String) ?? gateway).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !netStr.isEmpty, inet_pton(AF_INET, netStr, &v4Probe) == 1, inet_pton(AF_INET, maskStr, &v4Probe) == 1 else {
                    continue
                }
                let route = NEIPv4Route(destinationAddress: netStr, subnetMask: maskStr)
                if !gwStr.isEmpty, inet_pton(AF_INET, gwStr, &v4Probe) == 1 {
                    route.gatewayAddress = gwStr
                }
                includedV4.append(route)
            }
        }
        if redirectGateway || includedV4.isEmpty {
            let defRoute = NEIPv4Route.default()
            if !gateway.isEmpty, inet_pton(AF_INET, gateway, &v4Probe) == 1 {
                defRoute.gatewayAddress = gateway
            }
            includedV4.insert(defRoute, at: 0)
        }
        v4.includedRoutes = includedV4
        if let excludeV4 = remoteIPv4ToExclude {
            v4.excludedRoutes = [NEIPv4Route(destinationAddress: excludeV4, subnetMask: "255.255.255.255")]
        }
        settings.ipv4Settings = v4

        if let v6Addr = (root["ipv6Address"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !v6Addr.isEmpty,
           inet_pton(AF_INET6, v6Addr, &v6Probe) == 1 {
            let v6Prefix = max(1, min(128, (root["ipv6PrefixLength"] as? NSNumber)?.intValue ?? 64))
            let v6 = NEIPv6Settings(addresses: [v6Addr], networkPrefixLengths: [NSNumber(value: v6Prefix)])
            if redirectGateway {
                v6.includedRoutes = [NEIPv6Route.default()]
            }
            if let excludeV6 = remoteIPv6ToExclude {
                v6.excludedRoutes = [NEIPv6Route(destinationAddress: excludeV6, networkPrefixLength: 128)]
            }
            settings.ipv6Settings = v6
        }

        let pushedDNS = ((root["dnsServers"] as? [String]) ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let dnsServers = pushedDNS.isEmpty ? ["1.1.1.1", "8.8.8.8"] : pushedDNS
        let dns = NEDNSSettings(servers: dnsServers)
        dns.matchDomains = [""]
        settings.dnsSettings = dns

        let rawMTU = (root["mtu"] as? NSNumber)?.intValue ?? 1400
        settings.mtu = NSNumber(value: max(1200, min(1500, rawMTU)))
        return settings
    }
}
