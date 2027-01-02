import CoreImage.CIFilterBuiltins
import Photos
import Security
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Inline Parameter Consultation Help Model & Popover Button

private struct FieldHelpSpec: Equatable {
    let title: String
    let meaning: String
    let example: String?
    let nextStep: String
}

private struct FieldHelpButton: View {
    let spec: FieldHelpSpec

    @State private var isPresented = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button {
            HapticsManager.playLightTap()
            isPresented.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isPresented ? SuperRayBrandPalette.themeBlueLight : Color.secondary.opacity(0.72))
                .frame(width: 22, height: 22)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr(spec.title))
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)

                    Text(tr(spec.title))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer(minLength: 8)

                    Button {
                        isPresented = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                    }
                    .buttonStyle(.plain)
                }

                Text(tr(spec.meaning))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let example = spec.example, !example.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("常见示例 / 推荐值"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        Text(tr(example))
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                            )
                    }
                }

                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .padding(.top, 1.5)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("接下来怎么做"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(tr(spec.nextStep))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.14 : 0.08))
                )
            }
            .padding(14)
            .frame(width: 308)
            .presentationCompactAdaptation(.popover)
        }
    }
}

// MARK: - Guided Form Row Components (Clean Apple HIG Adaptive Mobile / Tablet / Desktop Layout + Integrated `?` Help)

private enum GuidedFormLayoutMetrics {
    static var isCompactPhone: Bool {
        #if os(macOS)
        return false
        #else
        return !DeviceLayoutMetrics.isPadIdiom
        #endif
    }
}

private struct GuidedInputRow<Accessory: View>: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var monospaced: Bool = false
    var keyboard: AppKeyboardKind = .standard
    var help: FieldHelpSpec? = nil
    @ViewBuilder var accessory: () -> Accessory

    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        placeholder: String,
        text: Binding<String>,
        monospaced: Bool = false,
        keyboard: AppKeyboardKind = .standard,
        help: FieldHelpSpec? = nil,
        @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() }
    ) {
        self.title = title
        self.placeholder = placeholder
        self._text = text
        self.monospaced = monospaced
        self.keyboard = keyboard
        self.help = help
        self.accessory = accessory
    }

    var body: some View {
        if GuidedFormLayoutMetrics.isCompactPhone {
            VStack(alignment: .leading, spacing: 6.5) {
                HStack(spacing: 5) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                    Spacer(minLength: 6)
                    accessory()
                }

                TextField(tr(placeholder), text: $text)
                    .textFieldStyle(.plain)
                    .font(monospaced ? AppTheme.secondaryValueFont.monospaced() : AppTheme.secondaryValueFont)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .applyKeyboardKind(keyboard)
                    .disableAutocapitalizationIfSupported()
                    .autocorrectionDisabled()
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                            }
                    )
            }
            .padding(.vertical, 8.5)
        } else {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    TextField(tr(placeholder), text: $text)
                        .textFieldStyle(.plain)
                        .font(monospaced ? AppTheme.secondaryValueFont.monospaced() : AppTheme.secondaryValueFont)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .applyKeyboardKind(keyboard)
                        .disableAutocapitalizationIfSupported()
                        .autocorrectionDisabled()

                    accessory()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .frame(minWidth: 220, maxWidth: 350)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                        }
                )
            }
            .padding(.vertical, 9.5)
        }
    }
}

private struct GuidedSegmentedOptionRow<Value: Hashable>: View {
    let title: String
    let items: [GlassSegmentedBar<Value>.Item]
    @Binding var selection: Value
    var help: FieldHelpSpec? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if GuidedFormLayoutMetrics.isCompactPhone || items.count >= 4 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                    Spacer(minLength: 4)
                }

                if GuidedFormLayoutMetrics.isCompactPhone && items.count == 4 {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 7),
                            GridItem(.flexible(), spacing: 7),
                        ],
                        spacing: 7
                    ) {
                        ForEach(items) { item in
                            let isSelected = selection == item.value
                            Button {
                                guard selection != item.value else { return }
                                HapticsManager.playLightTap()
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                                    selection = item.value
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    if let icon = item.systemImage {
                                        Image(systemName: icon)
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    Text(item.title)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                        .fill(isSelected ? AppTheme.elevatedCardFill(for: colorScheme) : AppTheme.subtleFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                                .strokeBorder(
                                                    isSelected
                                                        ? SuperRayBrandPalette.themeBlueLight.opacity(0.65)
                                                        : AppTheme.hairlineColor(for: colorScheme),
                                                    lineWidth: isSelected ? 1.15 : 0.7
                                                )
                                        }
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    GlassSegmentedBar(
                        items: items,
                        selection: $selection,
                        expandsToFillWidth: true,
                        verticalItemPadding: 6.5,
                        fontSize: 12.5
                    )
                }
            }
            .padding(.vertical, 8.5)
        } else {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                }
                Spacer(minLength: 8)
                GlassSegmentedBar(
                    items: items,
                    selection: $selection,
                    expandsToFillWidth: false,
                    verticalItemPadding: 5.5,
                    fontSize: 12.5
                )
            }
            .padding(.vertical, 8.5)
        }
    }
}

private struct GuidedToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var help: FieldHelpSpec? = nil

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                }
                if let subtitle, !subtitle.isEmpty {
                    Text(tr(subtitle))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 10)

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                #if os(macOS)
                .controlSize(.small)
                #endif
        }
        .padding(.vertical, 8.5)
    }
}

private struct GuidedPickerRow<Content: View>: View {
    let title: String
    var stackOnCompactPhone: Bool = false
    var help: FieldHelpSpec? = nil
    @ViewBuilder var picker: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if stackOnCompactPhone && GuidedFormLayoutMetrics.isCompactPhone {
            VStack(alignment: .leading, spacing: 6.5) {
                HStack(spacing: 4) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                    Spacer(minLength: 4)
                }

                HStack {
                    picker()
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                        }
                )
            }
            .padding(.vertical, 8.5)
        } else {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let help {
                        FieldHelpButton(spec: help)
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 8)

                picker()
            }
            .padding(.vertical, 8.5)
        }
    }
}

// MARK: - Complete 8-Protocol Outbound Visual Form Model

private enum VisualOutboundProtocol: String, CaseIterable, Identifiable {
    case vless
    case vmess
    case trojan
    case shadowsocks
    case hysteria2
    case masque
    case wireguard
    case socks
    case http

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .vless: return "VLESS"
        case .vmess: return "VMess"
        case .trojan: return "Trojan"
        case .shadowsocks: return "Shadowsocks"
        case .hysteria2: return "Hysteria2"
        case .masque: return "MASQUE (HTTP/3)"
        case .wireguard: return "WireGuard"
        case .socks: return "SOCKS5"
        case .http: return "HTTP / HTTPS"
        }
    }

    var defaultPort: String {
        switch self {
        case .vless, .vmess, .trojan, .hysteria2, .masque: return "443"
        case .shadowsocks: return "8388"
        case .wireguard: return "51820"
        case .socks: return "1080"
        case .http: return "8080"
        }
    }

    var briefSummary: String {
        switch self {
        case .vless:
            return "推荐首选：轻量无状态协议，原生支持 Reality 免域名伪装、XTLS-Vision 与 XHTTP"
        case .vmess:
            return "经典通用协议：兼容性广，支持 TCP、WebSocket CDN、gRPC 与 mKCP 传输"
        case .trojan:
            return "高隐蔽协议：将流量完全伪装为标准 HTTPS 访问，通常配合 443 端口与 TLS 使用"
        case .shadowsocks:
            return "轻量高速协议：完整支持 AEAD 经典加密与新一代 SS-2022 加密及 UDP over TCP"
        case .hysteria2:
            return "弱网加速协议：基于 QUIC (UDP)，针对高丢包与跨洋高延迟网络大幅提升吞吐速度"
        case .masque:
            return "新一代 HTTP/3 QUIC 隧道：支持标准 IETF MASQUE 代理与 Cloudflare WARP Zero-Trust"
        case .wireguard:
            return "点对点高速 UDP 隧道，兼容标准 WireGuard 与 Cloudflare WARP"
        case .socks:
            return "标准 SOCKS5 代理：适用于局域网网关、中转跳板或常规 SOCKS5 代理服务器"
        case .http:
            return "标准 HTTP / HTTPS 代理：支持明文 HTTP 或 TLS 加密 HTTPS 网页代理服务器"
        }
    }

    var usesStandardStreamTransport: Bool {
        switch self {
        case .vless, .vmess, .trojan, .shadowsocks:
            return true
        case .hysteria2, .masque, .wireguard, .socks, .http:
            return false
        }
    }

    var supportsNativeMultiplex: Bool {
        switch self {
        case .vless, .vmess:
            return true
        default:
            return false
        }
    }

    var supportsTCPFastOpen: Bool {
        switch self {
        case .vless, .vmess, .trojan, .shadowsocks, .socks, .http:
            return true
        case .hysteria2, .masque, .wireguard:
            return false
        }
    }
}

private enum VisualTransportNetwork: String, CaseIterable, Identifiable {
    case tcp
    case ws
    case grpc
    case xhttp
    case httpupgrade
    case kcp

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .tcp: return "TCP"
        case .ws: return "WebSocket (WS)"
        case .grpc: return "gRPC"
        case .xhttp: return "XHTTP (SplitHTTP)"
        case .httpupgrade: return "HTTPUpgrade"
        case .kcp: return "mKCP (UDP)"
        }
    }

    var supportsReality: Bool {
        switch self {
        case .tcp, .xhttp, .grpc:
            return true
        case .ws, .httpupgrade, .kcp:
            return false
        }
    }
}

private enum VisualTransportSecurity: String, CaseIterable, Identifiable {
    case reality
    case tls
    case none

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .reality: return "Reality"
        case .tls: return "TLS"
        case .none: return "None"
        }
    }
}

private struct VisualOutboundDraft: Equatable {
    var proto: VisualOutboundProtocol = .vless
    var address: String = ""
    var portText: String = "443"

    // Core & Advanced Protocol Credentials
    var uuidOrPassword: String = ""
    var username: String = ""
    var vlessFlow: String = "xtls-rprx-vision"
    var vlessEncryption: String = "none"
    var vmessCipher: String = "auto"
    var vmessAlterIdText: String = "0"
    var ssMethod: String = "aes-256-gcm"
    var ssUoTEnabled: Bool = false
    var ssUoTVersion: Int = 2

    // Hysteria2 Specific
    var hy2ObfsEnabled: Bool = false
    var hy2ObfsPassword: String = ""
    var hy2UpBandwidth: String = ""
    var hy2DownBandwidth: String = ""
    var hy2HopPorts: String = ""
    var hy2HopInterval: String = "30"

    // MASQUE (HTTP/3 & Cloudflare WARP Zero-Trust) Specific
    var masqueWarpMode: Bool = false
    var masquePath: String = "/.well-known/masque/ip/{target}/{ipproto}/"
    var masqueRemoteDNS: String = "1.1.1.1"

    // WireGuard Specific
    var wgSecretKey: String = ""
    var wgPeerPublicKey: String = ""
    var wgPreSharedKey: String = ""
    var wgLocalAddresses: String = "172.16.0.2/32"
    var wgReservedText: String = ""
    var wgMTUText: String = "1420"
    var wgKeepAliveText: String = ""
    var wgAllowedIPs: String = "0.0.0.0/0, ::/0"

    // Stream Transport
    var network: VisualTransportNetwork = .tcp
    var tcpHeaderHttpEnabled: Bool = false
    var wsOrHttpPath: String = "/"
    var wsOrHttpHost: String = ""
    var grpcServiceName: String = ""
    var grpcAuthority: String = ""
    var grpcMultiMode: Bool = false
    var xhttpMode: String = "auto"
    var xhttpExtraJSON: String = ""
    var kcpHeaderType: String = "none"
    var kcpSeed: String = ""
    var kcpMTUText: String = "1350"
    var kcpUpCapText: String = "5"
    var kcpDownCapText: String = "20"
    var kcpCongestion: Bool = false

    // Stream Security (TLS / Reality)
    var security: VisualTransportSecurity = .reality
    var serverName: String = ""
    var fingerprint: String = "chrome"
    var alpnText: String = ""
    var allowInsecure: Bool = false
    var pinnedCertSha256: String = ""
    var verifyCertByName: String = ""
    var echConfigList: String = ""
    var realityPublicKey: String = ""
    var realityShortId: String = ""
    var realitySpiderX: String = "/"
    var realityMldsa65Verify: String = ""

    // Mux & Socket Dialer Options
    var muxEnabled: Bool = false
    var muxConcurrencyText: String = "8"
    var muxXudpConcurrencyText: String = "16"
    var muxUdp443Policy: String = "reject"
    var tcpFastOpen: Bool = false
    var domainStrategy: String = "AsIs"
    var dialerProxyTag: String = ""

    static let vlessFlows = ["", "xtls-rprx-vision", "xtls-rprx-vision-udp443"]
    static let vmessCiphers = ["auto", "aes-128-gcm", "chacha20-poly1305", "none", "zero"]
    static let ssMethods = [
        "aes-256-gcm",
        "aes-128-gcm",
        "chacha20-ietf-poly1305",
        "xchacha20-ietf-poly1305",
        "2022-blake3-aes-128-gcm",
        "2022-blake3-aes-256-gcm",
        "2022-blake3-chacha20-poly1305",
        "none",
    ]
    static let utlsFingerprints = ["chrome", "safari", "ios", "firefox", "edge", "auto", "360", "qq", "random", "randomized", ""]
    static let xhttpModes = ["auto", "packet-up", "stream-up", "stream-one"]
    static let kcpHeaderTypes = ["none", "srtp", "utp", "wechat-video", "dtls", "wireguard", "dns"]
    static let domainStrategies = ["AsIs", "UseIP", "UseIPv4v6", "UseIPv6v4", "UseIPv4", "UseIPv6"]
    static let muxQuicPolicies = ["reject", "allow", "skip"]
    static let standardDefaultPorts: Set<String> = ["443", "8388", "51820", "1080", "8080"]

    var hasNonDefaultAdvancedOptions: Bool {
        muxEnabled
            || tcpFastOpen
            || domainStrategy != "AsIs"
            || !dialerProxyTag.isEmpty
            || tcpHeaderHttpEnabled
            || !xhttpExtraJSON.isEmpty
            || hy2ObfsEnabled
            || !hy2UpBandwidth.isEmpty
            || !hy2DownBandwidth.isEmpty
            || !hy2HopPorts.isEmpty
            || !wgPreSharedKey.isEmpty
            || !wgReservedText.isEmpty
            || !pinnedCertSha256.isEmpty
            || !verifyCertByName.isEmpty
            || !echConfigList.isEmpty
            || !realityMldsa65Verify.isEmpty
    }

    static func parse(from jsonText: String) -> VisualOutboundDraft? {
        guard let data = jsonText.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let rawProto = (root["protocol"] as? String)?.lowercased() else {
            return nil
        }

        let normalizedProto: String = (rawProto == "hysteria" || rawProto == "hysteria2") ? "hysteria2" : rawProto
        guard let parsedProto = VisualOutboundProtocol(rawValue: normalizedProto) else {
            return nil
        }

        var draft = VisualOutboundDraft()
        draft.proto = parsedProto
        draft.portText = parsedProto.defaultPort
        draft.security = .none

        if let settings = root["settings"] as? [String: Any] {
            if let mpx = settings["multiplex"] as? [String: Any] {
                draft.muxEnabled = true
                if let c = (mpx["maxInnerConns"] as? NSNumber)?.intValue, c > 0 { draft.muxConcurrencyText = "\(c)" }
                if let xc = (mpx["xudpMaxInnerConns"] as? NSNumber)?.intValue, xc > 0 { draft.muxXudpConcurrencyText = "\(xc)" }
                if let qp = mpx["xudpProxyUDP443"] as? String, !qp.isEmpty { draft.muxUdp443Policy = qp }
            }
            switch parsedProto {
            case .vless:
                if let vnext = (settings["vnext"] as? [[String: Any]])?.first {
                    draft.address = (vnext["address"] as? String) ?? ""
                    if let p = vnext["port"] as? Int { draft.portText = "\(p)" }
                    if let user = (vnext["users"] as? [[String: Any]])?.first {
                        draft.uuidOrPassword = (user["id"] as? String) ?? ""
                        draft.vlessFlow = (user["flow"] as? String) ?? ""
                        draft.vlessEncryption = (user["encryption"] as? String) ?? "none"
                    }
                } else {
                    // Xray 26/27 canonical flattened VLESS settings
                    draft.address = (settings["address"] as? String) ?? ""
                    if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                    draft.uuidOrPassword = (settings["id"] as? String) ?? ""
                    draft.vlessFlow = (settings["flow"] as? String) ?? ""
                    draft.vlessEncryption = (settings["encryption"] as? String) ?? "none"
                }
            case .vmess:
                if let vnext = (settings["vnext"] as? [[String: Any]])?.first {
                    draft.address = (vnext["address"] as? String) ?? ""
                    if let p = vnext["port"] as? Int { draft.portText = "\(p)" }
                    if let user = (vnext["users"] as? [[String: Any]])?.first {
                        draft.uuidOrPassword = (user["id"] as? String) ?? ""
                        draft.vmessCipher = (user["security"] as? String) ?? "auto"
                        if let aid = user["alterId"] as? Int { draft.vmessAlterIdText = "\(aid)" }
                    }
                } else {
                    draft.address = (settings["address"] as? String) ?? ""
                    if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                    draft.uuidOrPassword = (settings["id"] as? String) ?? ""
                    draft.vmessCipher = (settings["security"] as? String) ?? "auto"
                    if let aid = settings["alterId"] as? Int { draft.vmessAlterIdText = "\(aid)" }
                }
            case .trojan:
                if let srv = (settings["servers"] as? [[String: Any]])?.first {
                    draft.address = (srv["address"] as? String) ?? ""
                    if let p = srv["port"] as? Int { draft.portText = "\(p)" }
                    draft.uuidOrPassword = (srv["password"] as? String) ?? ""
                } else {
                    draft.address = (settings["address"] as? String) ?? ""
                    if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                    draft.uuidOrPassword = (settings["password"] as? String) ?? ""
                }
            case .shadowsocks:
                if let srv = (settings["servers"] as? [[String: Any]])?.first {
                    draft.address = (srv["address"] as? String) ?? ""
                    if let p = srv["port"] as? Int { draft.portText = "\(p)" }
                    draft.uuidOrPassword = (srv["password"] as? String) ?? ""
                    draft.ssMethod = (srv["method"] as? String) ?? "aes-256-gcm"
                    draft.ssUoTEnabled = (srv["uot"] as? Bool) ?? false
                    draft.ssUoTVersion = (srv["UoTVersion"] as? Int) ?? 2
                } else {
                    draft.address = (settings["address"] as? String) ?? ""
                    if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                    draft.uuidOrPassword = (settings["password"] as? String) ?? ""
                    draft.ssMethod = (settings["method"] as? String) ?? "aes-256-gcm"
                    draft.ssUoTEnabled = (settings["uot"] as? Bool) ?? false
                    draft.ssUoTVersion = (settings["UoTVersion"] as? Int) ?? 2
                }
            case .hysteria2:
                draft.address = (settings["address"] as? String) ?? ""
                if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                draft.security = .tls
                draft.alpnText = "h3"
            case .masque:
                draft.address = (settings["address"] as? String) ?? ""
                if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                if let rdns = settings["remoteDNS"] as? [String], !rdns.isEmpty {
                    draft.masqueRemoteDNS = rdns.joined(separator: ", ")
                }
                draft.security = .tls
                draft.alpnText = "h3"
            case .wireguard:
                draft.wgSecretKey = (settings["secretKey"] as? String) ?? ""
                if let addrs = settings["address"] as? [String], !addrs.isEmpty {
                    draft.wgLocalAddresses = addrs.joined(separator: ", ")
                }
                if let mtu = settings["mtu"] as? Int {
                    draft.wgMTUText = "\(mtu)"
                }
                if let res = settings["reserved"] as? [Int], !res.isEmpty {
                    draft.wgReservedText = res.map(String.init).joined(separator: ",")
                }
                if let peer = (settings["peers"] as? [[String: Any]])?.first {
                    draft.wgPeerPublicKey = (peer["publicKey"] as? String) ?? ""
                    draft.wgPreSharedKey = (peer["preSharedKey"] as? String) ?? ""
                    if let ka = peer["keepAlive"] as? Int, ka > 0 {
                        draft.wgKeepAliveText = "\(ka)"
                    }
                    if let allowed = peer["allowedIPs"] as? [String], !allowed.isEmpty {
                        draft.wgAllowedIPs = allowed.joined(separator: ", ")
                    }
                    if let endpoint = peer["endpoint"] as? String, !endpoint.isEmpty {
                        if let colonIdx = endpoint.lastIndex(of: ":"),
                           let epPort = Int(endpoint[endpoint.index(after: colonIdx)...]) {
                            var epHost = String(endpoint[..<colonIdx])
                            if epHost.hasPrefix("[") && epHost.hasSuffix("]") {
                                epHost.removeFirst()
                                epHost.removeLast()
                            }
                            draft.address = epHost
                            draft.portText = "\(epPort)"
                        } else {
                            draft.address = endpoint
                        }
                    }
                }
            case .socks, .http:
                if let srv = (settings["servers"] as? [[String: Any]])?.first {
                    draft.address = (srv["address"] as? String) ?? ""
                    if let p = srv["port"] as? Int { draft.portText = "\(p)" }
                    if let usr = (srv["users"] as? [[String: Any]])?.first {
                        draft.username = (usr["user"] as? String) ?? ""
                        draft.uuidOrPassword = (usr["pass"] as? String) ?? ""
                    }
                } else {
                    draft.address = (settings["address"] as? String) ?? ""
                    if let p = settings["port"] as? Int { draft.portText = "\(p)" }
                    draft.username = (settings["user"] as? String) ?? ""
                    draft.uuidOrPassword = (settings["pass"] as? String) ?? ""
                }
            }
        }

        if let stream = root["streamSettings"] as? [String: Any] {
            if parsedProto == .hysteria2 {
                if let hy = stream["hysteriaSettings"] as? [String: Any] {
                    draft.uuidOrPassword = (hy["auth"] as? String) ?? ""
                    draft.hy2UpBandwidth = (hy["up"] as? String) ?? ""
                    draft.hy2DownBandwidth = (hy["down"] as? String) ?? ""
                }
                if let fm = stream["finalmask"] as? [String: Any] {
                    if let qp = fm["quicParams"] as? [String: Any] {
                        if let bu = qp["brutalUp"] as? String, !bu.isEmpty { draft.hy2UpBandwidth = bu }
                        if let bd = qp["brutalDown"] as? String, !bd.isEmpty { draft.hy2DownBandwidth = bd }
                    }
                    if let udpArr = fm["udp"] as? [[String: Any]] {
                        for mask in udpArr {
                            let mType = ((mask["type"] as? String) ?? "").lowercased()
                            let mSettings = (mask["settings"] as? [String: Any]) ?? [:]
                            if mType == "salamander" {
                                draft.hy2ObfsEnabled = true
                                draft.hy2ObfsPassword = (mSettings["password"] as? String) ?? ""
                            } else if mType == "udphop" {
                                draft.hy2HopPorts = (mSettings["remotePorts"] as? String) ?? ""
                                if let iv = mSettings["interval"] as? String, !iv.isEmpty {
                                    draft.hy2HopInterval = iv
                                }
                            }
                        }
                    }
                }
            } else if parsedProto == .masque {
                if let mq = stream["masqueSettings"] as? [String: Any] {
                    if let warp = mq["warp"] as? [String: Any] {
                        draft.masqueWarpMode = true
                        draft.wgSecretKey = (warp["privateKey"] as? String) ?? ""
                        draft.wgPeerPublicKey = (warp["publicKey"] as? String) ?? ""
                        if let addrs = warp["address"] as? [String], !addrs.isEmpty {
                            draft.wgLocalAddresses = addrs.joined(separator: ", ")
                        }
                    } else {
                        draft.masqueWarpMode = false
                        draft.wsOrHttpHost = (mq["host"] as? String) ?? ""
                        draft.masquePath = (mq["path"] as? String) ?? "/.well-known/masque/ip/{target}/{ipproto}/"
                        draft.username = (mq["user"] as? String) ?? ""
                        draft.uuidOrPassword = (mq["pass"] as? String) ?? ""
                    }
                }
            } else {
                let rawNet = ((stream["network"] as? String) ?? "tcp").lowercased()
                let normalizedNet: String
                switch rawNet {
                case "", "raw": normalizedNet = "tcp"
                case "splithttp": normalizedNet = "xhttp"
                case "mkcp": normalizedNet = "kcp"
                default: normalizedNet = rawNet
                }
                guard let parsedNet = VisualTransportNetwork(rawValue: normalizedNet) else {
                    // Unsupported/experimental stream transport (e.g. `xdrive`) — open safely in Raw JSON mode without overwriting!
                    return nil
                }
                draft.network = parsedNet

                switch draft.network {
                case .tcp:
                    if let tcp = (stream["tcpSettings"] as? [String: Any]) ?? (stream["rawSettings"] as? [String: Any]),
                       let header = tcp["header"] as? [String: Any],
                       ((header["type"] as? String) ?? "").lowercased() == "http" {
                        draft.tcpHeaderHttpEnabled = true
                        if let req = header["request"] as? [String: Any] {
                            if let paths = req["path"] as? [String], let firstPath = paths.first {
                                draft.wsOrHttpPath = firstPath
                            }
                            if let hdrs = req["headers"] as? [String: Any],
                               let hosts = (hdrs["Host"] as? [String]) ?? (hdrs["host"] as? [String]),
                               let firstHost = hosts.first {
                                draft.wsOrHttpHost = firstHost
                            }
                        }
                    }
                case .ws:
                    if let ws = stream["wsSettings"] as? [String: Any] {
                        draft.wsOrHttpPath = (ws["path"] as? String) ?? "/"
                        if let h = ws["host"] as? String, !h.isEmpty {
                            draft.wsOrHttpHost = h
                        } else if let headers = ws["headers"] as? [String: Any],
                                  let h = (headers["Host"] as? String) ?? (headers["host"] as? String) {
                            draft.wsOrHttpHost = h
                        }
                    }
                case .grpc:
                    if let grpc = stream["grpcSettings"] as? [String: Any] {
                        draft.grpcServiceName = (grpc["serviceName"] as? String) ?? ""
                        draft.grpcAuthority = (grpc["authority"] as? String) ?? ""
                        draft.grpcMultiMode = (grpc["multiMode"] as? Bool) ?? false
                    }
                case .xhttp:
                    if let xh = (stream["xhttpSettings"] as? [String: Any]) ?? (stream["splithttpSettings"] as? [String: Any]) {
                        draft.wsOrHttpPath = (xh["path"] as? String) ?? "/"
                        draft.wsOrHttpHost = (xh["host"] as? String) ?? ""
                        draft.xhttpMode = (xh["mode"] as? String) ?? "auto"
                        if let extraObj = xh["extra"] as? [String: Any],
                           !extraObj.isEmpty,
                           let extraData = try? JSONSerialization.data(withJSONObject: extraObj, options: [.sortedKeys, .withoutEscapingSlashes]),
                           let extraStr = String(data: extraData, encoding: .utf8) {
                            draft.xhttpExtraJSON = extraStr
                        }
                    }
                case .httpupgrade:
                    if let hu = stream["httpupgradeSettings"] as? [String: Any] {
                        draft.wsOrHttpPath = (hu["path"] as? String) ?? "/"
                        draft.wsOrHttpHost = (hu["host"] as? String) ?? ""
                    }
                case .kcp:
                    if let kcp = stream["kcpSettings"] as? [String: Any] {
                        if let mtu = (kcp["mtu"] as? NSNumber)?.intValue { draft.kcpMTUText = "\(mtu)" }
                        if let up = (kcp["uplinkCapacity"] as? NSNumber)?.intValue { draft.kcpUpCapText = "\(up)" }
                        if let down = (kcp["downlinkCapacity"] as? NSNumber)?.intValue { draft.kcpDownCapText = "\(down)" }
                        draft.kcpSeed = (kcp["seed"] as? String) ?? ""
                        if let hdr = kcp["header"] as? [String: Any], let hType = hdr["type"] as? String {
                            draft.kcpHeaderType = hType
                        }
                    }
                    if let fm = stream["finalmask"] as? [String: Any],
                       let udpArr = fm["udp"] as? [[String: Any]] {
                        for mask in udpArr where ((mask["type"] as? String) ?? "").lowercased() == "mkcp-legacy" {
                            if let ms = mask["settings"] as? [String: Any] {
                                if let hdrName = ms["header"] as? String, !hdrName.isEmpty {
                                    draft.kcpHeaderType = (hdrName == "wechat") ? "wechat-video" : hdrName
                                } else if let seedVal = ms["value"] as? String, !seedVal.isEmpty {
                                    draft.kcpSeed = seedVal
                                }
                            }
                        }
                    }
                }
            }

            let rawSec = ((stream["security"] as? String) ?? (parsedProto == .hysteria2 || parsedProto == .masque ? "tls" : "none")).lowercased()
            let normalizedSec = rawSec.isEmpty ? "none" : rawSec
            guard let parsedSec = VisualTransportSecurity(rawValue: normalizedSec) else {
                return nil
            }
            draft.security = parsedSec

            if draft.security == .tls, let tls = stream["tlsSettings"] as? [String: Any] {
                draft.serverName = (tls["serverName"] as? String) ?? ""
                draft.fingerprint = (tls["fingerprint"] as? String) ?? (parsedProto == .hysteria2 ? "" : "chrome")
                draft.allowInsecure = (tls["allowInsecure"] as? Bool) ?? false
                draft.pinnedCertSha256 = (tls["pinnedPeerCertSha256"] as? String) ?? ""
                draft.verifyCertByName = (tls["verifyPeerCertByName"] as? String) ?? ""
                draft.echConfigList = (tls["echConfigList"] as? String) ?? ""
                if let alpn = tls["alpn"] as? [String] {
                    draft.alpnText = alpn.joined(separator: ",")
                } else {
                    draft.alpnText = parsedProto == .hysteria2 ? "h3" : ""
                }
            } else if draft.security == .reality, let reality = stream["realitySettings"] as? [String: Any] {
                draft.serverName = (reality["serverName"] as? String) ?? ""
                draft.fingerprint = (reality["fingerprint"] as? String) ?? "chrome"
                // Xray 26/27 uses `"password"` as canonical alias of `"publicKey"` in realitySettings
                draft.realityPublicKey = (reality["publicKey"] as? String)
                    ?? (reality["password"] as? String)
                    ?? ""
                draft.realityShortId = (reality["shortId"] as? String) ?? ""
                draft.realitySpiderX = (reality["spiderX"] as? String) ?? "/"
                draft.realityMldsa65Verify = (reality["mldsa65Verify"] as? String) ?? ""
            }

            if let sockopt = stream["sockopt"] as? [String: Any] {
                draft.tcpFastOpen = (sockopt["tcpFastOpen"] as? Bool) ?? false
                if let ds = sockopt["domainStrategy"] as? String, !ds.isEmpty {
                    draft.domainStrategy = ds
                }
                draft.dialerProxyTag = (sockopt["dialerProxy"] as? String) ?? ""
            }
        }

        if !draft.muxEnabled, let mux = root["mux"] as? [String: Any] {
            draft.muxEnabled = (mux["enabled"] as? Bool) ?? false
            if let c = mux["concurrency"] as? Int { draft.muxConcurrencyText = "\(c)" }
            if let xc = mux["xudpConcurrency"] as? Int { draft.muxXudpConcurrencyText = "\(xc)" }
            if let qp = mux["xudpProxyUDP443"] as? String, !qp.isEmpty { draft.muxUdp443Policy = qp }
        }

        return draft
    }

    func validateUserGuidance() -> String? {
        let cleanAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanAddr.isEmpty {
            return tr("请填写服务器地址（域名或 IP 地址）。")
        }
        guard let p = Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)), (1...65535).contains(p) else {
            return tr("请填写有效的服务器端口号（1 - 65535）。")
        }

        let cleanSecret = uuidOrPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        switch proto {
        case .vless, .vmess:
            if cleanSecret.isEmpty {
                return tr("请填写服务端分配的用户 UUID（格式如 xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx）。")
            }
        case .trojan:
            if cleanSecret.isEmpty {
                return tr("请填写 Trojan 连接密码。")
            }
        case .shadowsocks:
            if ssMethod != "none" && cleanSecret.isEmpty {
                return tr("请填写 Shadowsocks 节点密码或 Base64 密钥。")
            }
        case .hysteria2:
            if cleanSecret.isEmpty {
                return tr("请填写 Hysteria2 认证密码。")
            }
            if hy2ObfsEnabled && hy2ObfsPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return tr("开启 Salamander 混淆后，请填写混淆密码（或者关闭混淆开关）。")
            }
        case .masque:
            if masqueWarpMode {
                if wgSecretKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return tr("Cloudflare WARP MASQUE 模式请填写 ECDSA P-256 客户端私钥 (PKCS#8 / SEC1)。")
                }
                if wgPeerPublicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return tr("Cloudflare WARP MASQUE 模式请填写 ECDSA P-256 服务端公钥 (PKIX)。")
                }
            }
            if !xhttpExtraJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // ignore xhttpExtraJSON when on masque
            }
        case .wireguard:
            if wgSecretKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return tr("请填写 WireGuard 本机私钥 (Private Key)。")
            }
            if wgPeerPublicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return tr("请填写 WireGuard 服务端公钥 (Peer Public Key)。")
            }
        case .socks, .http:
            break
        }

        if proto == .vless
            && security == .none
            && (vlessEncryption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || vlessEncryption.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "none") {
            let lowHost = cleanAddr.lowercased()
            let isLocalDev = lowHost == "localhost" || lowHost == "127.0.0.1" || lowHost == "::1" || lowHost.hasPrefix("192.168.") || lowHost.hasPrefix("10.")
            if !isLocalDev {
                return tr("官方 Xray 规范禁止在公网明文传输无加密的 VLESS 流量，请选择 Reality 或 TLS 安全层（或配置 VLESS 原生加密）。")
            }
        }

        if proto.usesStandardStreamTransport && security == .reality {
            if realityPublicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return tr("使用 Reality 安全层时，必须填写服务端提供的 PublicKey 公钥（对应分享链接中的 pbk）。")
            }
        }

        if proto.usesStandardStreamTransport && network == .xhttp {
            let extraRaw = xhttpExtraJSON.trimmingCharacters(in: .whitespacesAndNewlines)
            if !extraRaw.isEmpty {
                guard let extraData = extraRaw.data(using: .utf8),
                      ((try? JSONSerialization.jsonObject(with: extraData)) as? [String: Any]) != nil else {
                    return tr("XHTTP Extra 参数必须是合法的 JSON 对象（如 {\"xmux\":{...}}）。")
                }
            }
        }

        return nil
    }

    func buildJSONString(preservingFrom previousJSON: String) -> String {
        var root: [String: Any] = [:]
        if let prevData = previousJSON.data(using: .utf8),
           let prevObj = (try? JSONSerialization.jsonObject(with: prevData)) as? [String: Any] {
            let prevProto = ((prevObj["protocol"] as? String) ?? "").lowercased()
            let targetProto = proto == .hysteria2 ? "hysteria" : proto.rawValue
            if prevProto == targetProto {
                root = prevObj
            }
        }

        let portVal = max(1, min(65535, Int(portText.trimmingCharacters(in: .whitespaces)) ?? (Int(proto.defaultPort) ?? 443)))
        let cleanAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSecret = uuidOrPassword.trimmingCharacters(in: .whitespacesAndNewlines)

        let prevSettings = (root["settings"] as? [String: Any]) ?? [:]
        let prevStream = (root["streamSettings"] as? [String: Any]) ?? [:]

        func buildUpdatedSockopt(includeTFO: Bool) -> [String: Any] {
            var sockopt = (prevStream["sockopt"] as? [String: Any]) ?? [:]
            if includeTFO && tcpFastOpen {
                sockopt["tcpFastOpen"] = true
            } else {
                sockopt.removeValue(forKey: "tcpFastOpen")
            }
            if !domainStrategy.isEmpty && domainStrategy != "AsIs" {
                sockopt["domainStrategy"] = domainStrategy
            } else {
                sockopt.removeValue(forKey: "domainStrategy")
            }
            let cleanDialer = dialerProxyTag.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanDialer.isEmpty {
                sockopt["dialerProxy"] = cleanDialer
            } else {
                sockopt.removeValue(forKey: "dialerProxy")
            }
            return sockopt
        }

        func applyMultiplex(to settingsDict: inout [String: Any], activeFlow: String) {
            if muxEnabled {
                var mpx = (settingsDict["multiplex"] as? [String: Any]) ?? [:]
                let tcpConns = max(1, min(128, Int(muxConcurrencyText.trimmingCharacters(in: .whitespaces)) ?? 8))
                let xudpConns = max(1, min(128, Int(muxXudpConcurrencyText.trimmingCharacters(in: .whitespaces)) ?? 16))
                if activeFlow.lowercased().hasPrefix("xtls-rprx-vision") {
                    mpx.removeValue(forKey: "maxInnerConns")
                } else {
                    mpx["maxInnerConns"] = tcpConns
                }
                mpx["xudpMaxInnerConns"] = xudpConns
                mpx["xudpProxyUDP443"] = muxUdp443Policy
                settingsDict["multiplex"] = mpx
            } else {
                settingsDict.removeValue(forKey: "multiplex")
            }
        }

        root["tag"] = (root["tag"] as? String)?.isEmpty == false ? root["tag"] : "proxy"
        root.removeValue(forKey: "mux")

        switch proto {
        case .vless:
            root["protocol"] = "vless"
            let cleanEnc = vlessEncryption.trimmingCharacters(in: .whitespacesAndNewlines)
            var settingsDict = prevSettings
            settingsDict.removeValue(forKey: "vnext")
            settingsDict["address"] = cleanAddr.isEmpty ? "example.com" : cleanAddr
            settingsDict["port"] = portVal
            settingsDict["id"] = cleanSecret.isEmpty ? "00000000-0000-0000-0000-000000000000" : cleanSecret
            settingsDict["encryption"] = cleanEnc.isEmpty ? "none" : cleanEnc
            let activeFlow: String
            if !vlessFlow.isEmpty && network == .tcp && !tcpHeaderHttpEnabled && (security == .reality || security == .tls) {
                settingsDict["flow"] = vlessFlow
                activeFlow = vlessFlow
            } else {
                settingsDict.removeValue(forKey: "flow")
                activeFlow = ""
            }
            applyMultiplex(to: &settingsDict, activeFlow: activeFlow)
            root["settings"] = settingsDict

        case .vmess:
            root["protocol"] = "vmess"
            var settingsDict = prevSettings
            settingsDict.removeValue(forKey: "vnext")
            settingsDict.removeValue(forKey: "alterId")
            settingsDict["address"] = cleanAddr.isEmpty ? "example.com" : cleanAddr
            settingsDict["port"] = portVal
            settingsDict["id"] = cleanSecret.isEmpty ? "00000000-0000-0000-0000-000000000000" : cleanSecret
            settingsDict["security"] = vmessCipher.isEmpty ? "auto" : vmessCipher
            applyMultiplex(to: &settingsDict, activeFlow: "")
            root["settings"] = settingsDict

        case .trojan:
            root["protocol"] = "trojan"
            var settingsDict = prevSettings
            settingsDict.removeValue(forKey: "servers")
            settingsDict["address"] = cleanAddr.isEmpty ? "example.com" : cleanAddr
            settingsDict["port"] = portVal
            settingsDict["password"] = cleanSecret.isEmpty ? "password" : cleanSecret
            root["settings"] = settingsDict

        case .shadowsocks:
            root["protocol"] = "shadowsocks"
            var srv = prevSettings
            srv.removeValue(forKey: "servers")
            srv.removeValue(forKey: "uot")
            srv.removeValue(forKey: "UoTVersion")
            srv["address"] = cleanAddr.isEmpty ? "example.com" : cleanAddr
            srv["port"] = portVal
            srv["method"] = ssMethod
            srv["password"] = cleanSecret
            root["settings"] = srv

        case .hysteria2:
            root["protocol"] = "hysteria"
            var settingsDict = prevSettings
            settingsDict["address"] = cleanAddr.isEmpty ? "example.com" : cleanAddr
            settingsDict["port"] = portVal
            settingsDict["version"] = 2
            root["settings"] = settingsDict

        case .masque:
            root["protocol"] = "masque"
            let dnsList = masqueRemoteDNS
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            var settingsDict = prevSettings
            settingsDict["address"] = cleanAddr.isEmpty ? (masqueWarpMode ? "engage.cloudflareclient.com" : "example.com") : cleanAddr
            settingsDict["port"] = portVal
            settingsDict["remoteDNS"] = dnsList.isEmpty ? ["1.1.1.1"] : dnsList
            root["settings"] = settingsDict

        case .wireguard:
            root["protocol"] = "wireguard"
            let localIPs = wgLocalAddresses
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let cleanHost = cleanAddr.isEmpty ? "engage.cloudflareclient.com" : cleanAddr
            let formattedHost = (cleanHost.contains(":") && !cleanHost.hasPrefix("[")) ? "[\(cleanHost)]" : cleanHost

            let prevPeers = (prevSettings["peers"] as? [[String: Any]]) ?? []
            var peer: [String: Any] = prevPeers.first ?? [:]
            peer["publicKey"] = wgPeerPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
            peer["endpoint"] = "\(formattedHost):\(portVal)"
            let psk = wgPreSharedKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if !psk.isEmpty {
                peer["preSharedKey"] = psk
            } else {
                peer.removeValue(forKey: "preSharedKey")
            }
            if let ka = Int(wgKeepAliveText.trimmingCharacters(in: .whitespaces)), ka > 0 {
                peer["keepAlive"] = ka
            } else {
                peer.removeValue(forKey: "keepAlive")
            }
            let allowed = wgAllowedIPs
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !allowed.isEmpty {
                peer["allowedIPs"] = allowed
            } else {
                peer.removeValue(forKey: "allowedIPs")
            }

            var allPeers: [[String: Any]] = [peer]
            if prevPeers.count > 1 {
                allPeers.append(contentsOf: prevPeers.dropFirst())
            }

            var wgSettings = prevSettings
            wgSettings["secretKey"] = wgSecretKey.trimmingCharacters(in: .whitespacesAndNewlines)
            wgSettings["address"] = localIPs.isEmpty ? ["172.16.0.2/32"] : localIPs
            wgSettings["peers"] = allPeers
            wgSettings["mtu"] = max(576, min(9000, Int(wgMTUText.trimmingCharacters(in: .whitespaces)) ?? 1420))
            let resNums = wgReservedText
                .split(separator: ",")
                .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if resNums.count == 3 {
                wgSettings["reserved"] = resNums
            } else {
                wgSettings.removeValue(forKey: "reserved")
            }
            root["settings"] = wgSettings
            let wgSockopt = buildUpdatedSockopt(includeTFO: false)
            if !wgSockopt.isEmpty {
                root["streamSettings"] = ["sockopt": wgSockopt]
            } else {
                root.removeValue(forKey: "streamSettings")
            }

        case .socks:
            root["protocol"] = "socks"
            var srv = prevSettings
            srv.removeValue(forKey: "servers")
            srv["address"] = cleanAddr.isEmpty ? "127.0.0.1" : cleanAddr
            srv["port"] = portVal
            let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanUser.isEmpty || !cleanSecret.isEmpty {
                srv["user"] = cleanUser
                srv["pass"] = cleanSecret
            } else {
                srv.removeValue(forKey: "user")
                srv.removeValue(forKey: "pass")
            }
            root["settings"] = srv

        case .http:
            root["protocol"] = "http"
            var srv = prevSettings
            srv.removeValue(forKey: "servers")
            srv["address"] = cleanAddr.isEmpty ? "127.0.0.1" : cleanAddr
            srv["port"] = portVal
            let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanUser.isEmpty || !cleanSecret.isEmpty {
                srv["user"] = cleanUser
                srv["pass"] = cleanSecret
            } else {
                srv.removeValue(forKey: "user")
                srv.removeValue(forKey: "pass")
            }
            root["settings"] = srv
        }

        // Build `streamSettings` for non-WireGuard protocols (preserving unmodeled sub-keys while cleaning stale sibling transport/security keys)
        if proto != .wireguard {
            var stream: [String: Any] = prevStream
            let cleanSNI = serverName.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackSNI = cleanAddr.isEmpty ? "example.com" : cleanAddr

            func removeStaleTransportKeys(keeping activeKey: String?) {
                let allTransportKeys = [
                    "tcpSettings", "rawSettings", "wsSettings", "grpcSettings",
                    "xhttpSettings", "splithttpSettings", "httpupgradeSettings",
                    "kcpSettings", "hysteriaSettings", "masqueSettings",
                ]
                for tk in allTransportKeys where tk != activeKey {
                    stream.removeValue(forKey: tk)
                }
            }

            if proto == .hysteria2 {
                removeStaleTransportKeys(keeping: "hysteriaSettings")
                stream.removeValue(forKey: "realitySettings")
                stream["network"] = "hysteria"
                stream["security"] = "tls"
                var hySettings: [String: Any] = (prevStream["hysteriaSettings"] as? [String: Any]) ?? [:]
                hySettings["version"] = 2
                hySettings["auth"] = cleanSecret
                hySettings.removeValue(forKey: "up")
                hySettings.removeValue(forKey: "down")
                stream["hysteriaSettings"] = hySettings

                var tls: [String: Any] = (prevStream["tlsSettings"] as? [String: Any]) ?? [:]
                tls["serverName"] = cleanSNI.isEmpty ? fallbackSNI : cleanSNI
                let alpnItems = alpnText
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                tls["alpn"] = alpnItems.isEmpty ? ["h3"] : alpnItems
                tls.removeValue(forKey: "allowInsecure")
                let pinned = pinnedCertSha256.trimmingCharacters(in: .whitespacesAndNewlines)
                if !pinned.isEmpty {
                    tls["pinnedPeerCertSha256"] = pinned
                } else {
                    tls.removeValue(forKey: "pinnedPeerCertSha256")
                }
                let vcn = verifyCertByName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !vcn.isEmpty {
                    tls["verifyPeerCertByName"] = vcn
                } else {
                    tls.removeValue(forKey: "verifyPeerCertByName")
                }
                stream["tlsSettings"] = tls

                var fm = (prevStream["finalmask"] as? [String: Any]) ?? [:]
                let upBW = LibXrayBridge.normalizeBandwidthToken(hy2UpBandwidth)
                let downBW = LibXrayBridge.normalizeBandwidthToken(hy2DownBandwidth)
                if !upBW.isEmpty || !downBW.isEmpty {
                    var qp = (fm["quicParams"] as? [String: Any]) ?? [:]
                    qp["congestion"] = "brutal"
                    if !upBW.isEmpty { qp["brutalUp"] = upBW } else { qp.removeValue(forKey: "brutalUp") }
                    if !downBW.isEmpty { qp["brutalDown"] = downBW } else { qp.removeValue(forKey: "brutalDown") }
                    fm["quicParams"] = qp
                } else if var qp = fm["quicParams"] as? [String: Any] {
                    qp.removeValue(forKey: "brutalUp")
                    qp.removeValue(forKey: "brutalDown")
                    if (qp["congestion"] as? String) == "brutal" {
                        qp.removeValue(forKey: "congestion")
                    }
                    if qp.isEmpty {
                        fm.removeValue(forKey: "quicParams")
                    } else {
                        fm["quicParams"] = qp
                    }
                }

                var existingUDPMasks = ((prevStream["finalmask"] as? [String: Any])?["udp"] as? [[String: Any]] ?? [])
                    .filter {
                        let t = (($0["type"] as? String) ?? "").lowercased()
                        return t != "salamander" && t != "udphop"
                    }
                let cleanObfs = hy2ObfsPassword.trimmingCharacters(in: .whitespacesAndNewlines)
                if hy2ObfsEnabled && !cleanObfs.isEmpty {
                    existingUDPMasks.append([
                        "type": "salamander",
                        "settings": ["password": cleanObfs],
                    ])
                }
                let cleanHop = hy2HopPorts.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanHop.isEmpty {
                    let cleanHopIv = hy2HopInterval.trimmingCharacters(in: .whitespacesAndNewlines).filter { $0.isNumber || $0 == "-" }
                    existingUDPMasks.append([
                        "type": "udphop",
                        "settings": [
                            "remotePorts": cleanHop,
                            "interval": cleanHopIv.isEmpty ? "30" : cleanHopIv,
                            "mode": "intervalLocal,intervalRemote",
                        ],
                    ])
                }
                if !existingUDPMasks.isEmpty {
                    fm["udp"] = existingUDPMasks
                } else {
                    fm.removeValue(forKey: "udp")
                }
                if !fm.isEmpty {
                    stream["finalmask"] = fm
                } else {
                    stream.removeValue(forKey: "finalmask")
                }
                let hySockopt = buildUpdatedSockopt(includeTFO: false)
                if !hySockopt.isEmpty {
                    stream["sockopt"] = hySockopt
                } else {
                    stream.removeValue(forKey: "sockopt")
                }
                root["streamSettings"] = stream
            } else if proto == .masque {
                removeStaleTransportKeys(keeping: "masqueSettings")
                stream.removeValue(forKey: "realitySettings")
                stream["network"] = "masque"
                stream["security"] = "tls"
                let defaultMasqueSNI = masqueWarpMode ? "consumer-masque.cloudflareclient.com" : fallbackSNI
                var tls: [String: Any] = (prevStream["tlsSettings"] as? [String: Any]) ?? [:]
                tls["serverName"] = cleanSNI.isEmpty ? defaultMasqueSNI : cleanSNI
                tls["alpn"] = ["h3"]
                let pinned = pinnedCertSha256.trimmingCharacters(in: .whitespacesAndNewlines)
                if !pinned.isEmpty {
                    tls["pinnedPeerCertSha256"] = pinned
                } else {
                    tls.removeValue(forKey: "pinnedPeerCertSha256")
                }
                let vcn = verifyCertByName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !vcn.isEmpty {
                    tls["verifyPeerCertByName"] = vcn
                } else {
                    tls.removeValue(forKey: "verifyPeerCertByName")
                }
                stream["tlsSettings"] = tls

                var mq: [String: Any] = (prevStream["masqueSettings"] as? [String: Any]) ?? [:]
                if masqueWarpMode {
                    mq.removeValue(forKey: "user")
                    mq.removeValue(forKey: "pass")
                    mq.removeValue(forKey: "host")
                    mq.removeValue(forKey: "path")
                    let localIPs = wgLocalAddresses
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    mq["warp"] = [
                        "privateKey": wgSecretKey.trimmingCharacters(in: .whitespacesAndNewlines),
                        "publicKey": wgPeerPublicKey.trimmingCharacters(in: .whitespacesAndNewlines),
                        "address": localIPs.isEmpty ? ["172.16.0.2/32"] : localIPs,
                    ]
                } else {
                    mq.removeValue(forKey: "warp")
                    let cleanHost = wsOrHttpHost.trimmingCharacters(in: .whitespacesAndNewlines)
                    mq["host"] = cleanHost.isEmpty ? (cleanSNI.isEmpty ? fallbackSNI : cleanSNI) : cleanHost
                    let cleanPath = masquePath.trimmingCharacters(in: .whitespacesAndNewlines)
                    mq["path"] = cleanPath.isEmpty ? "/.well-known/masque/ip/{target}/{ipproto}/" : cleanPath
                    let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanUser.isEmpty {
                        mq["user"] = cleanUser
                    } else {
                        mq.removeValue(forKey: "user")
                    }
                    if !cleanSecret.isEmpty {
                        mq["pass"] = cleanSecret
                    } else {
                        mq.removeValue(forKey: "pass")
                    }
                }
                stream["masqueSettings"] = mq
                let mqSockopt = buildUpdatedSockopt(includeTFO: false)
                if !mqSockopt.isEmpty {
                    stream["sockopt"] = mqSockopt
                } else {
                    stream.removeValue(forKey: "sockopt")
                }
                root["streamSettings"] = stream
            } else {
                let effectiveNetwork: VisualTransportNetwork = proto.usesStandardStreamTransport ? network : .tcp
                let effectiveSecurity: VisualTransportSecurity = {
                    if proto == .http || proto == .socks {
                        return security == .tls ? .tls : .none
                    }
                    if security == .reality && (!effectiveNetwork.supportsReality || proto == .shadowsocks) {
                        return .tls
                    }
                    return security
                }()

                stream["network"] = effectiveNetwork.rawValue
                let cleanHost = wsOrHttpHost.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanPath = wsOrHttpPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "/"
                    : wsOrHttpPath.trimmingCharacters(in: .whitespacesAndNewlines)

                switch effectiveNetwork {
                case .tcp:
                    removeStaleTransportKeys(keeping: tcpHeaderHttpEnabled ? "tcpSettings" : nil)
                    if tcpHeaderHttpEnabled && proto.usesStandardStreamTransport {
                        var tcp = (prevStream["tcpSettings"] as? [String: Any]) ?? (prevStream["rawSettings"] as? [String: Any]) ?? [:]
                        var reqDict: [String: Any] = ["path": [cleanPath]]
                        if !cleanHost.isEmpty {
                            reqDict["headers"] = ["Host": [cleanHost]]
                        }
                        tcp["header"] = [
                            "type": "http",
                            "request": reqDict,
                        ]
                        stream["tcpSettings"] = tcp
                    }
                case .ws:
                    removeStaleTransportKeys(keeping: "wsSettings")
                    var ws = (prevStream["wsSettings"] as? [String: Any]) ?? [:]
                    ws["path"] = cleanPath
                    if !cleanHost.isEmpty {
                        ws["host"] = cleanHost
                    } else {
                        ws.removeValue(forKey: "host")
                    }
                    stream["wsSettings"] = ws
                case .grpc:
                    removeStaleTransportKeys(keeping: "grpcSettings")
                    var grpc = (prevStream["grpcSettings"] as? [String: Any]) ?? [:]
                    grpc["serviceName"] = grpcServiceName.trimmingCharacters(in: .whitespacesAndNewlines)
                    grpc["multiMode"] = grpcMultiMode
                    let cleanAuth = grpcAuthority.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanAuth.isEmpty {
                        grpc["authority"] = cleanAuth
                    } else {
                        grpc.removeValue(forKey: "authority")
                    }
                    stream["grpcSettings"] = grpc
                case .xhttp:
                    removeStaleTransportKeys(keeping: "xhttpSettings")
                    var xh = (prevStream["xhttpSettings"] as? [String: Any]) ?? (prevStream["splithttpSettings"] as? [String: Any]) ?? [:]
                    xh["path"] = cleanPath
                    xh["mode"] = xhttpMode.isEmpty ? "auto" : xhttpMode
                    if !cleanHost.isEmpty {
                        xh["host"] = cleanHost
                    } else {
                        xh.removeValue(forKey: "host")
                    }
                    let extraRaw = xhttpExtraJSON.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !extraRaw.isEmpty,
                       let extraData = extraRaw.data(using: .utf8),
                       let extraObj = (try? JSONSerialization.jsonObject(with: extraData)) as? [String: Any] {
                        xh["extra"] = extraObj
                    } else {
                        xh.removeValue(forKey: "extra")
                    }
                    stream["xhttpSettings"] = xh
                case .httpupgrade:
                    removeStaleTransportKeys(keeping: "httpupgradeSettings")
                    var hu = (prevStream["httpupgradeSettings"] as? [String: Any]) ?? [:]
                    hu["path"] = cleanPath
                    if !cleanHost.isEmpty {
                        hu["host"] = cleanHost
                    } else {
                        hu.removeValue(forKey: "host")
                    }
                    stream["httpupgradeSettings"] = hu
                case .kcp:
                    removeStaleTransportKeys(keeping: "kcpSettings")
                    var kcp = (prevStream["kcpSettings"] as? [String: Any]) ?? [:]
                    kcp["mtu"] = max(576, min(1460, Int(kcpMTUText.trimmingCharacters(in: .whitespaces)) ?? 1350))
                    if kcp["tti"] == nil { kcp["tti"] = 50 }
                    kcp["uplinkCapacity"] = max(1, Int(kcpUpCapText.trimmingCharacters(in: .whitespaces)) ?? 5)
                    kcp["downlinkCapacity"] = max(1, Int(kcpDownCapText.trimmingCharacters(in: .whitespaces)) ?? 20)
                    // Strip deprecated keys ignored by Xray v26.12.31 `KCPConfig`
                    kcp.removeValue(forKey: "congestion")
                    kcp.removeValue(forKey: "header")
                    kcp.removeValue(forKey: "seed")
                    stream["kcpSettings"] = kcp

                    var fm = (stream["finalmask"] as? [String: Any]) ?? [:]
                    var udpMasks = ((fm["udp"] as? [[String: Any]]) ?? []).filter {
                        (($0["type"] as? String) ?? "").lowercased() != "mkcp-legacy"
                    }
                    let hdrType = kcpHeaderType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !hdrType.isEmpty && hdrType != "none" {
                        let mappedHdr = (hdrType == "wechat-video") ? "wechat" : hdrType
                        var hdrSettings: [String: Any] = ["header": mappedHdr]
                        if mappedHdr == "dns" && !cleanHost.isEmpty {
                            hdrSettings["value"] = cleanHost
                        }
                        udpMasks.append(["type": "mkcp-legacy", "settings": hdrSettings])
                    }
                    let cleanSeed = kcpSeed.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanSeed.isEmpty {
                        udpMasks.append(["type": "mkcp-legacy", "settings": ["value": cleanSeed]])
                    }
                    if !udpMasks.isEmpty {
                        fm["udp"] = udpMasks
                        stream["finalmask"] = fm
                    } else {
                        fm.removeValue(forKey: "udp")
                        if fm.isEmpty {
                            stream.removeValue(forKey: "finalmask")
                        } else {
                            stream["finalmask"] = fm
                        }
                    }
                }

                // If switched away from mKCP, remove any leftover `mkcp-legacy` UDP finalmasks
                if effectiveNetwork != .kcp, var fm = stream["finalmask"] as? [String: Any], let udpArr = fm["udp"] as? [[String: Any]] {
                    let filtered = udpArr.filter { (($0["type"] as? String) ?? "").lowercased() != "mkcp-legacy" }
                    if filtered.isEmpty {
                        fm.removeValue(forKey: "udp")
                    } else {
                        fm["udp"] = filtered
                    }
                    if fm.isEmpty {
                        stream.removeValue(forKey: "finalmask")
                    } else {
                        stream["finalmask"] = fm
                    }
                }

                stream["security"] = effectiveSecurity.rawValue
                switch effectiveSecurity {
                case .none:
                    stream.removeValue(forKey: "tlsSettings")
                    stream.removeValue(forKey: "realitySettings")
                case .tls:
                    stream.removeValue(forKey: "realitySettings")
                    var tls: [String: Any] = (prevStream["tlsSettings"] as? [String: Any]) ?? [:]
                    tls["serverName"] = cleanSNI.isEmpty ? fallbackSNI : cleanSNI
                    tls.removeValue(forKey: "allowInsecure")
                    if !fingerprint.isEmpty && proto != .http {
                        tls["fingerprint"] = fingerprint
                    } else {
                        tls.removeValue(forKey: "fingerprint")
                    }
                    let alpnItems = alpnText
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    if !alpnItems.isEmpty {
                        tls["alpn"] = alpnItems
                    } else {
                        tls.removeValue(forKey: "alpn")
                    }
                    let pinned = pinnedCertSha256.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !pinned.isEmpty {
                        tls["pinnedPeerCertSha256"] = pinned
                    } else {
                        tls.removeValue(forKey: "pinnedPeerCertSha256")
                    }
                    let vcn = verifyCertByName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !vcn.isEmpty {
                        tls["verifyPeerCertByName"] = vcn
                    } else {
                        tls.removeValue(forKey: "verifyPeerCertByName")
                    }
                    let ech = echConfigList.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !ech.isEmpty {
                        tls["echConfigList"] = ech
                    } else {
                        tls.removeValue(forKey: "echConfigList")
                    }
                    stream["tlsSettings"] = tls

                case .reality:
                    stream.removeValue(forKey: "tlsSettings")
                    let cleanPubKey = realityPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    var reality: [String: Any] = (prevStream["realitySettings"] as? [String: Any]) ?? [:]
                    reality.removeValue(forKey: "publicKey")
                    reality["serverName"] = cleanSNI.isEmpty ? fallbackSNI : cleanSNI
                    reality["fingerprint"] = fingerprint.isEmpty ? "chrome" : fingerprint
                    reality["password"] = cleanPubKey
                    reality["shortId"] = realityShortId.trimmingCharacters(in: .whitespacesAndNewlines)
                    let rawSpider = realitySpiderX.trimmingCharacters(in: .whitespacesAndNewlines)
                    reality["spiderX"] = rawSpider.isEmpty ? "/" : (rawSpider.hasPrefix("/") ? rawSpider : "/\(rawSpider)")
                    let mldsa = realityMldsa65Verify.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !mldsa.isEmpty {
                        reality["mldsa65Verify"] = mldsa
                    } else {
                        reality.removeValue(forKey: "mldsa65Verify")
                    }
                    stream["realitySettings"] = reality
                }

                let sockopt = buildUpdatedSockopt(includeTFO: effectiveNetwork != .kcp)
                if !sockopt.isEmpty {
                    stream["sockopt"] = sockopt
                } else {
                    stream.removeValue(forKey: "sockopt")
                }

                let hasFinalmask = (stream["finalmask"] as? [String: Any])?.isEmpty == false
                let shouldOmitDefaultStream = (proto == .shadowsocks || proto == .socks || proto == .http)
                    && effectiveNetwork == .tcp
                    && !tcpHeaderHttpEnabled
                    && effectiveSecurity == .none
                    && sockopt.isEmpty
                    && !hasFinalmask
                if shouldOmitDefaultStream {
                    root.removeValue(forKey: "streamSettings")
                } else {
                    root["streamSettings"] = stream
                }
            }
        }

        if let pretty = try? JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        ),
        let str = String(data: pretty, encoding: .utf8) {
            return str
        }
        return previousJSON
    }
}

// MARK: - Complete Manual Node Creation & Detail Editor Sheet (Basic / Advanced / Raw JSON)

struct ServerDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private enum EditorTier: String, CaseIterable, Identifiable {
        case basic
        case advanced
        case rawJSON

        var id: String { rawValue }

        var title: String {
            switch self {
            case .basic: return tr("基础配置")
            case .advanced: return tr("高级配置")
            case .rawJSON: return tr("JSON 源码")
            }
        }
    }

    private enum VisualEngineFamily: String, CaseIterable, Identifiable {
        case xrayCore
        case extraCore
        case enterpriseVPN
        case torOnion

        var id: String { rawValue }

        var title: String {
            switch self {
            case .xrayCore: return tr("主流代理")
            case .extraCore: return tr("扩展协议")
            case .enterpriseVPN: return tr("企业 VPN")
            case .torOnion: return tr("洋葱路由")
            }
        }

        var icon: String {
            switch self {
            case .xrayCore: return "bolt.horizontal.fill"
            case .extraCore: return "sparkles.rectangle.stack"
            case .enterpriseVPN: return "lock.shield"
            case .torOnion: return "globe.americas.fill"
            }
        }
    }

    let existingNode: ServerNode?

    @State private var name: String = ""
    @State private var groupName: String = "默认分组"
    @State private var kind: NodeConfigKind = .outbound
    @State private var editorTier: EditorTier = .basic
    @State private var engineFamily: VisualEngineFamily = .xrayCore
    @State private var visualDraft = VisualOutboundDraft()
    @State private var extraSpec = ExtraCoreNodeSpec()
    @State private var sshUsePrivateKey: Bool = false
    @State private var enterpriseSubKind: SuperRayEngineKind = .openVPN
    @State private var openVPNSpec = OpenVPNNodeSpec()
    @State private var openVPNUseRawText: Bool = true
    @State private var showingOVPNFileImporter: Bool = false
    @State private var systemVPNSpec = NativeSystemVPNNodeSpec(superrayEngine: .appleIKEv2)
    @State private var torSpec = TorOnionNodeSpec()
    @State private var customTorExitCodesText: String = ""
    @State private var customTorBridgesText: String = ""
    @State private var visualSupported: Bool = true
    @State private var suppressVisualSync: Bool = false
    @State private var jsonText: String = ""
    @State private var validationMessage: String?
    @State private var isSaving = false
    @State private var showingQRShowcaseOverlay = false
    @State private var qrOverlayMode: NodeShareExportCardView.ShareChannelMode = .superRayExclusive

    private var isVisualMode: Bool {
        kind == .outbound && (editorTier == .basic || editorTier == .advanced)
    }

    private var isAdvancedTier: Bool {
        editorTier == .advanced
    }

    private var isConfirmButtonDisabled: Bool {
        if isVisualMode && visualSupported {
            switch engineFamily {
            case .xrayCore:
                return visualDraft.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .extraCore:
                return extraSpec.server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .enterpriseVPN:
                if enterpriseSubKind == .openVPN {
                    return openVPNUseRawText
                        ? openVPNSpec.rawOVPNText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        : openVPNSpec.remoteHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                return systemVPNSpec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .torOnion:
                return false
            }
        }
        return jsonText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        AdaptiveModalSheet(
            title: existingNode == nil ? tr("手动创建节点") : tr("编辑节点"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: tr("保存"),
            isConfirmDisabled: isConfirmButtonDisabled,
            isConfirmLoading: isSaving,
            onConfirm: {
                Task { await saveNode() }
            }
        ) {
            detailMainContainer
        }
        .overlay {
            if showingQRShowcaseOverlay, let node = existingNode {
                QRCodeLargeShowcaseOverlay(
                    node: node,
                    mode: $qrOverlayMode,
                    onClose: {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                            showingQRShowcaseOverlay = false
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .adaptiveSheetFrame(minWidth: 640, idealWidth: 700, minHeight: 600, idealHeight: 730)
    }

    private var detailMainContainer: some View {
        detailBodyStack
            .onAppear {
                bootstrapInitialState()
            }
            .onChange(of: kind) { _, newKind in
                if newKind == .rawFullConfig {
                    editorTier = .rawJSON
                } else {
                    restoreVisualStateFromCurrentJSON()
                }
            }
            .onChange(of: editorTier) { oldTier, newTier in
                if oldTier == .rawJSON && (newTier == .basic || newTier == .advanced) {
                    if kind == .rawFullConfig {
                        kind = .outbound
                    }
                    restoreVisualStateFromCurrentJSON()
                } else if newTier == .rawJSON && oldTier != .rawJSON && visualSupported && kind == .outbound {
                    syncActiveVisualModelToJSON()
                }
            }
            .onChange(of: engineFamily) { _, _ in
                handleVisualModelMutation()
            }
            .onChange(of: visualDraft.proto) { oldProto, newProto in
                guard !suppressVisualSync else { return }
                applySmartDefaultsWhenSwitchingProtocol(from: oldProto, to: newProto)
            }
            .onChange(of: visualDraft) { _, _ in
                if engineFamily == .xrayCore { handleVisualModelMutation() }
            }
            .onChange(of: extraSpec) { _, _ in
                if engineFamily == .extraCore { handleVisualModelMutation() }
            }
            .onChange(of: enterpriseSubKind) { _, newSub in
                guard !suppressVisualSync else { return }
                if newSub != .openVPN {
                    systemVPNSpec.superrayEngine = newSub
                }
                if engineFamily == .enterpriseVPN { handleVisualModelMutation() }
            }
            .onChange(of: openVPNSpec) { _, _ in
                if engineFamily == .enterpriseVPN { handleVisualModelMutation() }
            }
            .onChange(of: systemVPNSpec) { _, _ in
                if engineFamily == .enterpriseVPN { handleVisualModelMutation() }
            }
            .onChange(of: torSpec) { _, _ in
                if engineFamily == .torOnion { handleVisualModelMutation() }
            }
            .fileImporter(
                isPresented: $showingOVPNFileImporter,
                allowedContentTypes: [.plainText, .data],
                allowsMultipleSelection: false,
                onCompletion: handleImportedOVPNFile
            )
    }

    private var detailBodyStack: some View {
        VStack(spacing: 0) {
            pinnedTierNavigationBar

            SurfaceDivider(leadingInset: 0)

            CenteredPageScroll(topPadding: 18) {
                if let node = existingNode, editorTier != .rawJSON {
                    NodeShareExportCardView(
                        node: node,
                        showsInlineQRPreview: false,
                        externalMode: $qrOverlayMode,
                        onShowLargeQR: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                showingQRShowcaseOverlay = true
                            }
                        }
                    )
                }

                if isVisualMode {
                    if visualSupported {
                        engineFamilySelectorCard
                        nodeIdentitySection
                        activeEngineVisualContent

                        if editorTier == .basic {
                            expandToAdvancedCalloutCard
                        }
                    } else {
                        unsupportedVisualFallbackCard
                    }
                } else {
                    if editorTier == .rawJSON {
                        rawJSONConfigKindSection
                    }
                    rawJSONEditorSection
                }

                if let validationMessage {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(Color.red)
                            .padding(.top, 1)
                        Text(validationMessage)
                            .font(AppTheme.metaFont)
                            .foregroundStyle(Color.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 6)
                }
            }
        }
    }

    @ViewBuilder
    private var activeEngineVisualContent: some View {
        switch engineFamily {
        case .xrayCore:
            protocolAndCredentialsSection

            if visualDraft.proto.usesStandardStreamTransport {
                streamTransportSection
                streamSecuritySection
            } else if visualDraft.proto == .hysteria2 {
                hysteria2SecurityAndTuningSection
            } else if visualDraft.proto == .masque {
                masqueSecurityAndTuningSection
            } else if visualDraft.proto == .wireguard {
                if isAdvancedTier {
                    wireguardAdvancedSection
                }
            } else if visualDraft.proto == .http || visualDraft.proto == .socks {
                httpTlsSection
            }

            if isAdvancedTier {
                muxAndDialerAdvancedSection
            }

        case .extraCore:
            extraCoreVisualSection

        case .enterpriseVPN:
            enterpriseVPNVisualSection

        case .torOnion:
            torOnionVisualSection
        }
    }

    private func handleVisualModelMutation() {
        guard !suppressVisualSync, isVisualMode, visualSupported else { return }
        syncActiveVisualModelToJSON()
        validationMessage = nil
    }

    private func handleImportedOVPNFile(_ result: Result<[URL], Error>) {
        if case let .success(urls) = result, let fileURL = urls.first {
            let secured = fileURL.startAccessingSecurityScopedResource()
            defer { if secured { fileURL.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: fileURL),
               let text = String(data: data, encoding: .utf8), !text.isEmpty {
                openVPNUseRawText = true
                openVPNSpec.rawOVPNText = text
                if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    name = fileURL.deletingPathExtension().lastPathComponent
                }
                syncActiveVisualModelToJSON()
                store.showBanner(tr("已载入 .ovpn 配置文件内容"), tone: .success)
            } else {
                validationMessage = tr("无法读取所选 .ovpn 配置文件，请确认为 UTF-8 文本格式。")
            }
        }
    }

    // MARK: - Pinned Invariant Top Configuration Tier Switcher & Quick Clipboard Fill

    private var tierHeaderHorizontalPadding: CGFloat {
        #if os(macOS)
        return 24
        #else
        return DeviceLayoutMetrics.isPadIdiom ? 26 : 18
        #endif
    }

    private var pinnedTierNavigationBar: some View {
        let compactPhone = GuidedFormLayoutMetrics.isCompactPhone

        return HStack(spacing: 8) {
            GlassSegmentedBar(
                items: [
                    .init(value: EditorTier.basic, title: EditorTier.basic.title, systemImage: compactPhone ? nil : "sparkles"),
                    .init(value: EditorTier.advanced, title: EditorTier.advanced.title, systemImage: compactPhone ? nil : "slider.horizontal.3"),
                    .init(value: EditorTier.rawJSON, title: EditorTier.rawJSON.title, systemImage: compactPhone ? nil : "curlybraces"),
                ],
                selection: $editorTier,
                expandsToFillWidth: true,
                verticalItemPadding: compactPhone ? 6.5 : 7.5,
                fontSize: compactPhone ? 12.5 : 13
            )

            Button {
                Task { await fillFormFromClipboardLink() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11, weight: .semibold))
                    Text(tr("粘贴"))
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                .padding(.horizontal, 10.5)
                .padding(.vertical, 6.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                )
            }
            .buttonStyle(.plain)
            .help(tr("从剪贴板粘贴填入"))
        }
        .padding(.horizontal, tierHeaderHorizontalPadding)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.32 : 0.55))
    }

    // MARK: - Section 1: Node Display Name & Group

    private var nodeIdentitySection: some View {
        SurfaceGroup(title: "节点标识") {
            GuidedInputRow(
                title: "节点名称",
                placeholder: "选填，留空自动按协议与地址命名",
                text: $name,
                help: FieldHelpSpec(
                    title: "节点名称",
                    meaning: "用于在首页和节点列表中区分不同国家或线路的自定义备注名称，不影响实际代理连接。",
                    example: "日本东京 Reality 01",
                    nextStep: "可以输入便于记忆的地区与协议备注，也可以直接留空，保存时会自动生成名称。"
                )
            )

            if isAdvancedTier {
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "所属分组",
                    placeholder: "默认分组",
                    text: $groupName,
                    help: FieldHelpSpec(
                        title: "所属分组",
                        meaning: "用于对大量手动节点进行归类管理与搜索筛选。",
                        example: "自建主力 / 游戏专线",
                        nextStep: "无需特殊分类时保持「默认分组」即可。"
                    )
                )
            }
        }
    }

    // MARK: - Section 2: Protocol Selection, Endpoint & Core Credentials

    private var protocolAndCredentialsSection: some View {
        SurfaceGroup(title: "协议与服务器") {
            GuidedPickerRow(
                title: "代理协议",
                help: FieldHelpSpec(
                    title: "代理协议选型指南",
                    meaning: "必须与您远端服务器上部署的协议完全一致。支持全部 8 种主流协议：VLESS、VMess、Trojan、Shadowsocks、Hysteria2、WireGuard、SOCKS5、HTTP/HTTPS。",
                    example: "自建抗封锁推荐：VLESS (Reality) 或 Hysteria2",
                    nextStep: "查看您的服务端面板或配置说明，选择对应的协议类型，下方表单会自动切换为该协议所需的专属字段。"
                )
            ) {
                Picker(tr("代理协议"), selection: $visualDraft.proto) {
                    ForEach(VisualOutboundProtocol.allCases) { item in
                        Text(item.displayTitle).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            // Quick 1-Tap Architecture Templates for VLESS beginners
            if visualDraft.proto == .vless {
                SurfaceDivider(leadingInset: 0)
                vlessQuickTemplateRow
            }

            SurfaceDivider(leadingInset: 0)

            GuidedInputRow(
                title: "服务器地址",
                placeholder: "域名或 IP，如 jp.example.com",
                text: $visualDraft.address,
                monospaced: true,
                keyboard: .url,
                help: FieldHelpSpec(
                    title: "服务器地址 (Address / Endpoint)",
                    meaning: "远端代理服务器的公网域名、IPv4 地址或 IPv6 地址（无需填写 http:// 前缀或端口号）。",
                    example: "jp01.yourdomain.com 或 203.0.113.10",
                    nextStep: "填入服务商或自建 VPS 的公网 IP / 绑定域名。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            GuidedInputRow(
                title: "端口",
                placeholder: visualDraft.proto.defaultPort,
                text: $visualDraft.portText,
                monospaced: true,
                keyboard: .number,
                help: FieldHelpSpec(
                    title: "服务器端口 (Port)",
                    meaning: "远端服务器监听代理连接的网络端口号（取值范围 1 - 65535）。",
                    example: "443（TLS / Reality / Hysteria2 常用）",
                    nextStep: "填写服务端实际开放的端口号，并确保服务器防火墙已放行该端口（Hysteria2 / WireGuard 需放行 UDP）。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            protocolSpecificCredentialRows
        }
    }

    private var vlessQuickTemplateRow: some View {
        Group {
            if GuidedFormLayoutMetrics.isCompactPhone {
                VStack(alignment: .leading, spacing: 7) {
                    Text(tr("快捷模板"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 7) {
                        templateChip(
                            title: "Reality",
                            isActive: visualDraft.network == .tcp && visualDraft.security == .reality,
                            expandWidth: true
                        ) {
                            HapticsManager.playLightTap()
                            visualDraft.network = .tcp
                            visualDraft.security = .reality
                            visualDraft.vlessFlow = "xtls-rprx-vision"
                        }

                        templateChip(
                            title: "WS + TLS",
                            isActive: visualDraft.network == .ws && visualDraft.security == .tls,
                            expandWidth: true
                        ) {
                            HapticsManager.playLightTap()
                            visualDraft.network = .ws
                            visualDraft.security = .tls
                            visualDraft.vlessFlow = ""
                        }

                        templateChip(
                            title: "XHTTP",
                            isActive: visualDraft.network == .xhttp && visualDraft.security == .tls,
                            expandWidth: true
                        ) {
                            HapticsManager.playLightTap()
                            visualDraft.network = .xhttp
                            visualDraft.security = .tls
                            visualDraft.vlessFlow = ""
                        }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Text(tr("快捷模板"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 6)

                    templateChip(
                        title: "Reality 直连",
                        isActive: visualDraft.network == .tcp && visualDraft.security == .reality
                    ) {
                        HapticsManager.playLightTap()
                        visualDraft.network = .tcp
                        visualDraft.security = .reality
                        visualDraft.vlessFlow = "xtls-rprx-vision"
                    }

                    templateChip(
                        title: "WS + TLS",
                        isActive: visualDraft.network == .ws && visualDraft.security == .tls
                    ) {
                        HapticsManager.playLightTap()
                        visualDraft.network = .ws
                        visualDraft.security = .tls
                        visualDraft.vlessFlow = ""
                    }

                    templateChip(
                        title: "XHTTP + TLS",
                        isActive: visualDraft.network == .xhttp && visualDraft.security == .tls
                    ) {
                        HapticsManager.playLightTap()
                        visualDraft.network = .xhttp
                        visualDraft.security = .tls
                        visualDraft.vlessFlow = ""
                    }
                }
            }
        }
        .padding(.vertical, 7)
    }

    private func templateChip(
        title: String,
        isActive: Bool,
        expandWidth: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(tr(title))
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(isActive ? Color.white : Color.primary)
                .frame(maxWidth: expandWidth ? .infinity : nil)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? SuperRayBrandPalette.themeBlueLight : AppTheme.subtleFill(for: colorScheme))
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var protocolSpecificCredentialRows: some View {
        switch visualDraft.proto {
        case .vless:
            GuidedInputRow(
                title: "用户 ID (UUID)",
                placeholder: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
                text: $visualDraft.uuidOrPassword,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "VLESS 用户 ID (UUID)",
                    meaning: "36 位标准唯一身份标识，相当于您连接 VLESS 服务器的专属通行密钥。",
                    example: "b831381d-6324-4d53-ad4f-8cda48b30811",
                    nextStep: "请从服务端配置中复制 UUID 粘贴到此处；若您正在先配置客户端再部署服务端，可点击右侧「随机」生成。"
                )
            ) {
                miniInlineActionPill(title: "随机") {
                    visualDraft.uuidOrPassword = UUID().uuidString.lowercased()
                }
            }

            if isAdvancedTier {
                if visualDraft.network == .tcp && !visualDraft.tcpHeaderHttpEnabled && (visualDraft.security == .reality || visualDraft.security == .tls) {
                    SurfaceDivider(leadingInset: 0)
                    GuidedPickerRow(
                        title: "Flow 流控",
                        help: FieldHelpSpec(
                            title: "XTLS Flow 流控模式",
                            meaning: "用于消除 TLS-in-TLS 嵌套特征的核心技术。Reality 直连通常必选 xtls-rprx-vision；WebSocket / XHTTP 等传输层则无需开启。",
                            example: "xtls-rprx-vision",
                            nextStep: "当使用 VLESS + TCP + Reality/TLS 时，建议保持与服务端一致（通常为 xtls-rprx-vision）。"
                        )
                    ) {
                        Picker("Flow", selection: $visualDraft.vlessFlow) {
                            ForEach(VisualOutboundDraft.vlessFlows, id: \.self) { flow in
                                Text(flow.isEmpty ? tr("无 (None)") : flow).tag(flow)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                }

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "VLESS Encryption",
                    placeholder: "none",
                    text: $visualDraft.vlessEncryption,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "VLESS 内层加密 / 后量子密钥",
                        meaning: "标准 VLESS 由外层 TLS / Reality 提供加密，因此默认值为 none；若服务端启用了 Xray 新版后量子 VLESS Encryption，可在此填入客户端参数串。",
                        example: "none",
                        nextStep: "绝大多数节点请保持默认「none」切勿随意修改。"
                    )
                )
            }

        case .vmess:
            GuidedInputRow(
                title: "用户 ID (UUID)",
                placeholder: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
                text: $visualDraft.uuidOrPassword,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "VMess 用户 ID (UUID)",
                    meaning: "VMess 协议用于验证用户身份与派生会话密钥的 36 位 UUID。",
                    example: "b831381d-6324-4d53-ad4f-8cda48b30811",
                    nextStep: "请粘贴服务端提供的 UUID，必须与服务端一字不差。"
                )
            ) {
                miniInlineActionPill(title: "随机") {
                    visualDraft.uuidOrPassword = UUID().uuidString.lowercased()
                }
            }

            if isAdvancedTier {
                SurfaceDivider(leadingInset: 0)
                GuidedPickerRow(
                    title: "加密算法",
                    help: FieldHelpSpec(
                        title: "VMess 数据加密算法",
                        meaning: "客户端对流量加密的算法，设为 auto 会根据设备架构（Apple Silicon 硬件加速）自动选择最优算法。",
                        example: "auto",
                        nextStep: "推荐保持「auto」即可。"
                    )
                ) {
                    Picker(tr("加密算法"), selection: $visualDraft.vmessCipher) {
                        ForEach(VisualOutboundDraft.vmessCiphers, id: \.self) { cipher in
                            Text(cipher).tag(cipher)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }

        case .trojan:
            GuidedInputRow(
                title: "连接密码",
                placeholder: "输入 Trojan 服务端密码",
                text: $visualDraft.uuidOrPassword,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "Trojan 认证密码",
                    meaning: "Trojan 协议在完成 TLS 握手后用于校验身份的密钥字符串。",
                    example: "MyStrongTrojanPass2026",
                    nextStep: "填入服务端配置的 Trojan 密码。"
                )
            )

        case .shadowsocks:
            GuidedPickerRow(
                title: "加密方式",
                help: FieldHelpSpec(
                    title: "Shadowsocks 加密套件 (Method)",
                    meaning: "必须与服务端完全一致。经典协议常用 aes-256-gcm 或 chacha20-ietf-poly1305；新一代 SS-2022 以 2022-blake3- 开头，安全性与抗重放能力更强。",
                    example: "aes-256-gcm 或 2022-blake3-aes-128-gcm",
                    nextStep: "按服务端配置选择一致的加密方式；注意 SS-2022 必须使用固定长度的 Base64 密钥。"
                )
            ) {
                Picker(tr("加密方式"), selection: $visualDraft.ssMethod) {
                    ForEach(VisualOutboundDraft.ssMethods, id: \.self) { method in
                        Text(method).tag(method)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            SurfaceDivider(leadingInset: 0)

            let isSS2022 = visualDraft.ssMethod.hasPrefix("2022-")
            GuidedInputRow(
                title: isSS2022 ? "Base64 密钥" : "连接密码",
                placeholder: isSS2022 ? "16/32 字节 Base64 密钥" : "输入 Shadowsocks 密码",
                text: $visualDraft.uuidOrPassword,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "Shadowsocks 密码 / SS-2022 密钥",
                    meaning: "普通 AEAD 加密支持任意字符串密码；2022-blake3-aes-128-gcm 需要 16 字节 Base64 密钥，256-gcm 与 chacha20 需要 32 字节 Base64 密钥。",
                    example: isSS2022 ? "cGluZ3BvbmdwaW5ncG9uZw==" : "my-ss-password",
                    nextStep: isSS2022
                        ? "请粘贴服务端生成的 Base64 密钥（如需自建服务端密钥，可点右侧「生成」）。"
                        : "请填写服务端设置的连接密码。"
                )
            ) {
                if isSS2022 {
                    miniInlineActionPill(title: "生成") {
                        let byteCount = visualDraft.ssMethod.contains("128") ? 16 : 32
                        visualDraft.uuidOrPassword = Self.generateRandomBase64Key(byteCount: byteCount)
                    }
                }
            }

        case .hysteria2:
            GuidedInputRow(
                title: "认证密码",
                placeholder: "输入 Hysteria2 认证密码",
                text: $visualDraft.uuidOrPassword,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "Hysteria2 认证密码 (Auth)",
                    meaning: "Hysteria2 服务端用于鉴权的字符串密码（若服务端为 user:pass 模式则直接填入 user:pass）。",
                    example: "hy2-secret-token",
                    nextStep: "从您的 Hysteria2 服务端配置中复制 auth 密码填入。"
                )
            )

        case .masque:
            GuidedSegmentedOptionRow(
                title: "MASQUE 模式",
                items: [
                    .init(value: false, title: tr("标准 HTTP/3")),
                    .init(value: true, title: "Cloudflare WARP"),
                ],
                selection: $visualDraft.masqueWarpMode,
                help: FieldHelpSpec(
                    title: "标准 HTTP/3 MASQUE vs Cloudflare WARP",
                    meaning: "标准模式支持自建或商用 IETF RFC 9298/9484 HTTP/3 MASQUE 代理网关；Cloudflare WARP 模式支持基于 X25519 密钥对的 WARP Zero-Trust QUIC 隧道。",
                    example: "自建选「标准 HTTP/3」；WARP 选「Cloudflare WARP」",
                    nextStep: "按服务端类型切换模式，表单会自动展示对应参数。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            if visualDraft.masqueWarpMode {
                GuidedInputRow(
                    title: "WARP P-256 私钥",
                    placeholder: "ECDSA P-256 私钥 (PKCS#8 / SEC1 Base64 或 PEM)",
                    text: $visualDraft.wgSecretKey,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Cloudflare WARP MASQUE 客户端私钥",
                        meaning: "MASQUE WARP 使用 ECDSA P-256 mTLS 客户端私钥（PKCS#8 或 SEC1 DER Base64 / PEM 格式），不同于 WireGuard Curve25519 私钥。",
                        example: "MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQg...",
                        nextStep: "请填入 WARP 注册生成的 ECDSA P-256 客户端私钥。"
                    )
                ) {
                    miniInlineActionPill(title: "填入端点") {
                        if visualDraft.address.trimmingCharacters(in: .whitespaces).isEmpty {
                            visualDraft.address = "engage.cloudflareclient.com"
                        }
                        if visualDraft.portText.trimmingCharacters(in: .whitespaces).isEmpty {
                            visualDraft.portText = "443"
                        }
                    }
                }
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "WARP P-256 公钥",
                    placeholder: "ECDSA P-256 服务端公钥 (PKIX Base64 或 PEM)",
                    text: $visualDraft.wgPeerPublicKey,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Cloudflare WARP MASQUE 服务端公钥",
                        meaning: "Cloudflare MASQUE 网关的 ECDSA P-256 PKIX 公钥（DER Base64 或 PEM 格式）。",
                        example: "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...",
                        nextStep: "请填入 WARP MASQUE 配置中的 PKIX P-256 公钥。"
                    )
                )
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "虚拟隧道 IP",
                    placeholder: "172.16.0.2/32, 2606:4700:110::2/128",
                    text: $visualDraft.wgLocalAddresses,
                    monospaced: true
                )
            } else {
                GuidedInputRow(
                    title: "认证用户名",
                    placeholder: "选填（免密可留空）",
                    text: $visualDraft.username,
                    monospaced: true
                )
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "认证密码 / Token",
                    placeholder: "选填",
                    text: $visualDraft.uuidOrPassword,
                    monospaced: true
                )
            }

        case .wireguard:
            GuidedInputRow(
                title: "本机私钥",
                placeholder: "Base64 客户端 Private Key",
                text: $visualDraft.wgSecretKey,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "WireGuard 本机私钥 (Private Key)",
                    meaning: "当前客户端设备持有的 WireGuard Curve25519 私钥（44 位 Base64 编码字符串），对应 wg0.conf 中 [Interface] 下的 PrivateKey。",
                    example: "yAnz5TF+lXXJte14tji3zlMNq+hd2rYUIgJBgB3fBmk=",
                    nextStep: "打开您的 WireGuard 客户端配置文件，复制 [Interface] 段落中的 PrivateKey 粘贴到此处。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            GuidedInputRow(
                title: "服务端公钥",
                placeholder: "Base64 服务端 Peer Public Key",
                text: $visualDraft.wgPeerPublicKey,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "WireGuard 服务端公钥 (Peer PublicKey)",
                    meaning: "远端 WireGuard 服务器的公钥，对应 wg0.conf 中 [Peer] 段落下的 PublicKey。",
                    example: "bmXOC+F1FxEMF9dyiK2H5/1SUtzH0JuVo51h2wPfgyo=",
                    nextStep: "复制配置文件 [Peer] 段落中的 PublicKey 填入（注意不要与本机私钥填反）。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            GuidedInputRow(
                title: "内网隧道地址",
                placeholder: "172.16.0.2/32",
                text: $visualDraft.wgLocalAddresses,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "WireGuard 内网虚拟 IP (Address)",
                    meaning: "服务端分配给本机的隧道内网 IPv4 / IPv6 地址（支持逗号分隔双栈地址）。",
                    example: "172.16.0.2/32, 2606:4700:110::2/128",
                    nextStep: "填写配置文件 [Interface] 中的 Address 值；Cloudflare WARP 通常为 172.16.0.2/32。"
                )
            )

        case .socks, .http:
            GuidedInputRow(
                title: "用户名",
                placeholder: "选填（免密代理可留空）",
                text: $visualDraft.username,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "代理认证用户名",
                    meaning: "SOCKS5 或 HTTP 代理服务器启用账号认证时的用户名。",
                    example: "proxyuser",
                    nextStep: "若代理服务器无需账号密码，直接留空即可。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            GuidedInputRow(
                title: "密码",
                placeholder: "选填（免密代理可留空）",
                text: $visualDraft.uuidOrPassword,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "代理认证密码",
                    meaning: "与用户名配套使用的连接密码。",
                    example: "proxypass",
                    nextStep: "免密代理请留空。"
                )
            )
        }
    }

    // MARK: - Section 3: Stream Transport Layer (VLESS / VMess / Trojan)

    private var streamTransportSection: some View {
        SurfaceGroup(title: "传输层协议") {
            GuidedPickerRow(
                title: "传输方式",
                help: FieldHelpSpec(
                    title: "底层传输载体 (Network)",
                    meaning: "决定代理数据如何封装在网络包中：TCP 延迟最低（配合 Reality 首选）；WebSocket / XHTTP / HTTPUpgrade 适合套 Cloudflare 等 CDN 中转；gRPC 支持多路复用；mKCP 基于 UDP 抗丢包。",
                    example: "直连推荐 TCP；CDN 推荐 WebSocket 或 XHTTP",
                    nextStep: "选择与服务端 streamSettings.network 完全一致的传输方式。"
                )
            ) {
                Picker(tr("传输方式"), selection: $visualDraft.network) {
                    ForEach(VisualTransportNetwork.allCases) { net in
                        Text(net.displayTitle).tag(net)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            switch visualDraft.network {
            case .tcp:
                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    GuidedToggleRow(
                        title: "TCP HTTP 请求头伪装",
                        subtitle: "模拟明文 HTTP GET 请求特征",
                        isOn: $visualDraft.tcpHeaderHttpEnabled,
                        help: FieldHelpSpec(
                            title: "TCP HTTP Header 伪装",
                            meaning: "在无 TLS 的纯 TCP 连接头部附加伪造的 HTTP 请求头。注意开启 TLS 或 Reality 时无需也不可开启此项。",
                            example: "一般保持关闭",
                            nextStep: "仅当服务端明确配置了 tcpSettings.header.type = http 时才开启。"
                        )
                    )
                    if visualDraft.tcpHeaderHttpEnabled {
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "伪装路径 (Path)",
                            placeholder: "/",
                            text: $visualDraft.wsOrHttpPath,
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "伪装域名 (Host)",
                            placeholder: "www.cloudflare.com",
                            text: $visualDraft.wsOrHttpHost,
                            monospaced: true
                        )
                    }
                }

            case .ws, .httpupgrade:
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "路径 (Path)",
                    placeholder: "/",
                    text: $visualDraft.wsOrHttpPath,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "WebSocket / HTTPUpgrade 请求路径",
                        meaning: "服务端 Nginx / Caddy 反代或 Xray 入站监听的 URL 路径，不匹配会返回 400/404 错误。",
                        example: "/ws 或 /api/v1",
                        nextStep: "必须以 / 开头，填写与服务端一致的路径。"
                    )
                )
                if isAdvancedTier || !visualDraft.wsOrHttpHost.isEmpty {
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "伪装域名 (Host)",
                        placeholder: "选填，默认使用服务器地址",
                        text: $visualDraft.wsOrHttpHost,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "HTTP Host 请求头",
                            meaning: "套用 CDN（如优选 IP）时，服务器地址填优选 IP，此处填您在 CDN 绑定的真实域名。",
                            example: "cdn.yourdomain.com",
                            nextStep: "普通直连域名节点留空即可；使用 CDN 优选 IP 时请填入真实回源域名。"
                        )
                    )
                }

            case .xhttp:
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "路径 (Path)",
                    placeholder: "/",
                    text: $visualDraft.wsOrHttpPath,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "XHTTP (SplitHTTP) 路径",
                        meaning: "Xray 新一代上下行分离 HTTP 传输协议的服务端监听路径。",
                        example: "/xhttp",
                        nextStep: "填写与服务端 xhttpSettings.path 一致的路径。"
                    )
                )
                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "伪装域名 (Host)",
                        placeholder: "选填",
                        text: $visualDraft.wsOrHttpHost,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "XHTTP Host 域名",
                            meaning: "经过 CDN 或反向代理转发时携带的 Host 头部。",
                            example: "xhttp.yourdomain.com",
                            nextStep: "未经过优选 IP 分离时可留空。"
                        )
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedPickerRow(
                        title: "XHTTP 模式",
                        help: FieldHelpSpec(
                            title: "XHTTP 传输模式 (Mode)",
                            meaning: "auto 会根据是否穿过 CDN 自动选择最优模式；packet-up 兼容性最强（支持各类 HTTP CDN），stream-one 延迟更低。",
                            example: "auto",
                            nextStep: "推荐保持「auto」，由 Xray 核心自动协商。"
                        )
                    ) {
                        Picker("XHTTP Mode", selection: $visualDraft.xhttpMode) {
                            ForEach(VisualOutboundDraft.xhttpModes, id: \.self) { m in
                                Text(m).tag(m)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "Extra 扩展参数 (JSON)",
                        placeholder: "选填，如 {\"xmux\":{\"maxConcurrency\":\"16-32\"}}",
                        text: $visualDraft.xhttpExtraJSON,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "XHTTP Extra JSON (xmux / downloadSettings)",
                            meaning: "原生支持 Xray v26 xhttpSettings.extra 全部高级参数（包括 xmux 连接池、上下行分离 downloadSettings、xPaddingBytes 等）。",
                            example: "{\"xmux\":{\"maxConcurrency\":\"16-32\"}}",
                            nextStep: "无特殊调优需求时留空即可。"
                        )
                    )
                }

            case .grpc:
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "ServiceName",
                    placeholder: "如 GunService",
                    text: $visualDraft.grpcServiceName,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "gRPC 服务名称 (ServiceName)",
                        meaning: "相当于 gRPC 传输的专属路由路径名，客户端与服务端必须一致才能建立 HTTP/2 流。",
                        example: "grpc-stream",
                        nextStep: "填入服务端 grpcSettings 中的 serviceName。"
                    )
                )
                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "Authority",
                        placeholder: "选填",
                        text: $visualDraft.grpcAuthority,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "gRPC Authority 主机头",
                            meaning: "HTTP/2 请求中的 :authority 伪首部，作用类似于 WebSocket 的 Host。",
                            example: "grpc.yourdomain.com",
                            nextStep: "常规情况留空即可。"
                        )
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedToggleRow(
                        title: "gRPC MultiMode",
                        isOn: $visualDraft.grpcMultiMode,
                        help: FieldHelpSpec(
                            title: "gRPC MultiMode 多路模式",
                            meaning: "Xray 专属增强型 gRPC 传输模式，通常默认关闭以保持 CDN 兼容性。",
                            example: "默认关闭",
                            nextStep: "仅当服务端也开启了 multiMode 时开启。"
                        )
                    )
                }

            case .kcp:
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "mKCP 混淆种子 (Seed)",
                    placeholder: "选填，需与服务端一致",
                    text: $visualDraft.kcpSeed,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "mKCP 加密混淆种子 (Seed)",
                        meaning: "用于对 UDP mKCP 数据包进行 AES 混淆的密钥字符串。",
                        example: "my-kcp-seed",
                        nextStep: "若服务端设置了 seed 则必填，否则留空。"
                    )
                )
                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    GuidedPickerRow(
                        title: "UDP 头部伪装",
                        help: FieldHelpSpec(
                            title: "mKCP 数据包头部伪装",
                            meaning: "将 mKCP UDP 数据包伪装成微信视频通话、SRTP、DTLS 或 WireGuard 流量特征。",
                            example: "none 或 utp",
                            nextStep: "必须与服务端 kcpSettings.header.type 完全一致。"
                        )
                    ) {
                        Picker("Header", selection: $visualDraft.kcpHeaderType) {
                            ForEach(VisualOutboundDraft.kcpHeaderTypes, id: \.self) { h in
                                Text(h).tag(h)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "上行容量 (MB/s)",
                        placeholder: "5",
                        text: $visualDraft.kcpUpCapText,
                        monospaced: true,
                        keyboard: .number
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "下行容量 (MB/s)",
                        placeholder: "20",
                        text: $visualDraft.kcpDownCapText,
                        monospaced: true,
                        keyboard: .number,
                        help: FieldHelpSpec(
                            title: "mKCP 下行带宽窗口 (MB/s)",
                            meaning: "决定 mKCP 发送窗口上限，值过小会限制最大下载速度，过大可能增加重传。",
                            example: "20 ~ 100",
                            nextStep: "高带宽线路可调至 50 或 100。"
                        )
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "mKCP MTU",
                        placeholder: "1350",
                        text: $visualDraft.kcpMTUText,
                        monospaced: true,
                        keyboard: .number
                    )
                }
            }
        }
        .onChange(of: visualDraft.network) { _, newNet in
            if (!newNet.supportsReality || visualDraft.proto == .shadowsocks) && visualDraft.security == .reality {
                visualDraft.security = .tls
            }
        }
    }

    // MARK: - Section 4: Stream Security (TLS / Reality)

    private var streamSecuritySection: some View {
        let allowedSecurities: [VisualTransportSecurity] = (visualDraft.network.supportsReality && visualDraft.proto != .shadowsocks)
            ? VisualTransportSecurity.allCases
            : [.tls, .none]

        return SurfaceGroup(title: "TLS / Reality 传输安全") {
            GuidedSegmentedOptionRow(
                title: "安全层",
                items: allowedSecurities.map { sec in
                    .init(value: sec, title: sec.displayTitle)
                },
                selection: $visualDraft.security,
                help: FieldHelpSpec(
                    title: "传输安全加密层 (Security)",
                    meaning: "Reality 可借用大型正规网站真实 TLS 指纹而无需自己购买域名；TLS 使用标准 HTTPS 证书加密；None 为无外层 TLS 加密。",
                    example: "VLESS 推荐 Reality 或 TLS；Trojan 必选 TLS",
                    nextStep: "按服务端配置选择 Reality、TLS 或 None。"
                )
            )

            if visualDraft.security == .reality {
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "伪装域名 (SNI)",
                    placeholder: "如 www.apple.com",
                    text: $visualDraft.serverName,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Reality 目标伪装域名 (ServerName / SNI)",
                        meaning: "服务端指定的借用握手目标网站域名（必须与服务端 dest / serverNames 列表中的域名完全一致）。",
                        example: "www.apple.com 或 www.microsoft.com",
                        nextStep: "请填入服务端 Reality 配置中的 ServerName（分享链接中对应 sni 参数）。"
                    )
                )

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "Reality 公钥 (PublicKey)",
                    placeholder: "必填，服务端 x25519 公钥 (pbk)",
                    text: $visualDraft.realityPublicKey,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Reality 客户端验证公钥 (PublicKey)",
                        meaning: "由服务端 `xray x25519` 生成的配对公钥（注意：客户端填的是 PublicKey 公钥，不是 PrivateKey 私钥！）。",
                        example: "j7V-8xK2pL9mN4qR6sT0uVwXyZ1aBcDeFgHiJkLmNo=",
                        nextStep: "从服务端面板复制 PublicKey（或 pbk 参数）粘贴到此处，必填否则无法握手。"
                )
                )

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "ShortId (选填)",
                    placeholder: "十六进制短 ID，如 1a2b3c4d",
                    text: $visualDraft.realityShortId,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Reality ShortId (sid)",
                        meaning: "服务端用于区分不同用户或校验客户端合法性的 0~16 位十六进制短标识。",
                        example: "6ba85179e30d4fc2（或留空）",
                        nextStep: "如果服务端配置了 shortIds，请填入其中任意一个；若服务端为空字符串 \"\" 则此处留空。"
                    )
                )

                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    utlsFingerprintPickerRow

                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "SpiderX 路径",
                        placeholder: "/",
                        text: $visualDraft.realitySpiderX,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "Reality 主动回落爬虫路径 (SpiderX)",
                            meaning: "认证异常或探测时客户端访问伪装站点的初始路径，可为每个用户设置不同路径提升真实性。",
                            example: "/",
                            nextStep: "保持默认 / 即可正常连接。"
                        )
                    )

                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "ML-DSA-65 公钥校验",
                        placeholder: "选填，后量子签名验证公钥",
                        text: $visualDraft.realityMldsa65Verify,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "Reality 后量子签名校验 (mldsa65Verify)",
                            meaning: "Xray 26/27 新增的抗量子计算双重签名验证参数。",
                            example: "留空（仅启用 mldsa65Seed 的服务端需要）",
                            nextStep: "服务端未配置 mldsa65 时请保持留空。"
                        )
                    )
                }
            } else if visualDraft.security == .tls {
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "SNI 域名",
                    placeholder: visualDraft.address.isEmpty ? "选填，默认同服务器地址" : visualDraft.address,
                    text: $visualDraft.serverName,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "TLS 服务器名称指示 (SNI)",
                        meaning: "TLS 握手时告知服务端要验证哪张域名证书。当服务器地址填的是 IP 或 CDN 优选地址时，此处必须填证书对应的真实域名。",
                        example: "node.yourdomain.com",
                        nextStep: "若服务器地址本身就是证书域名，可留空自动匹配；若填的是 IP，请填入证书域名。"
                    )
                )

                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    utlsFingerprintPickerRow

                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "ALPN",
                        placeholder: "h2,http/1.1",
                        text: $visualDraft.alpnText,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "应用层协议协商 (ALPN)",
                            meaning: "TLS 握手时协商使用 HTTP/2 (h2) 还是 HTTP/1.1。注意 WebSocket 传输有时要求仅填 http/1.1。",
                            example: "h2,http/1.1",
                            nextStep: "一般保持 h2,http/1.1；若 WebSocket + TLS 握手报 ALPN 错误，可改为 http/1.1。"
                        )
                    )

                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "证书 SHA256 指纹",
                        placeholder: "选填，自签证书填入 pcs 指纹",
                        text: $visualDraft.pinnedCertSha256,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "服务端证书指纹固定 (pinnedPeerCertSha256)",
                            meaning: "新版 Xray 核心已采用更安全的 SHA256 证书指纹固定（分享链接中对应 pcs 参数）替代旧版 allowInsecure：即使服务端使用自签证书，填入指纹即可安全通过校验。",
                            example: "十六进制 SHA256 指纹（正规证书留空）",
                            nextStep: "使用正规 ACME 证书时留空即可；自签证书请填入服务端证书的 SHA256 指纹。"
                        )
                    )

                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "证书校验域名 (vcn)",
                        placeholder: "选填，verifyPeerCertByName",
                        text: $visualDraft.verifyCertByName,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "证书绑定域名列表 (verifyPeerCertByName)",
                            meaning: "当 TLS 握手发送的外层 SNI 与服务端证书内部实际签发域名不同时，可在此指定要验证的真实证书域名。",
                            example: "留空（默认与 SNI 一致）",
                            nextStep: "常规节点保持留空即可。"
                        )
                    )

                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "ECH 配置 (echConfigList)",
                        placeholder: "选填，域名或 Base64 ECH",
                        text: $visualDraft.echConfigList,
                        monospaced: true,
                        help: FieldHelpSpec(
                            title: "加密客户端问候 (Encrypted Client Hello)",
                            meaning: "加密 TLS 握手中的明文 SNI 域名，防止网络中间设备窥探目标域名。",
                            example: "udp://1.1.1.1 或 Base64 ECHConfig",
                            nextStep: "仅在服务端或 Cloudflare 边缘启用了 ECH 时填写，否则留空。"
                        )
                    )
                }
            }
        }
    }

    private var utlsFingerprintPickerRow: some View {
        GuidedPickerRow(
            title: "uTLS 浏览器指纹",
            help: FieldHelpSpec(
                title: "uTLS 客户端握手指纹模拟",
                meaning: "将底层 Go TLS 握手特征完美模拟为真实主流浏览器（如 Chrome、Safari、iOS），避免被防火墙识别出代理特征。",
                example: "chrome 或 ios",
                nextStep: "强烈建议保持「chrome」或「safari」。"
            )
        ) {
            Picker(tr("uTLS 浏览器指纹"), selection: $visualDraft.fingerprint) {
                ForEach(VisualOutboundDraft.utlsFingerprints, id: \.self) { fp in
                    Text(fp.isEmpty ? tr("系统默认") : fp).tag(fp)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }

    // MARK: - Protocol-Dedicated Sections: Hysteria2 / WireGuard / HTTP

    private var hysteria2SecurityAndTuningSection: some View {
        SurfaceGroup(title: "TLS 证书与 QUIC 加速参数") {
            GuidedInputRow(
                title: "SNI 域名",
                placeholder: visualDraft.address.isEmpty ? "选填，默认同服务器地址" : visualDraft.address,
                text: $visualDraft.serverName,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "Hysteria2 TLS SNI 域名",
                    meaning: "QUIC TLS 1.3 握手时校验的证书域名。",
                    example: "hy2.yourdomain.com",
                    nextStep: "使用域名连接时可留空；使用 IP 直连时请填入证书绑定的域名。"
                )
            )

            SurfaceDivider(leadingInset: 0)

            GuidedInputRow(
                title: "证书 SHA256 指纹",
                placeholder: "自签证书必填 pcs 指纹（正规证书留空）",
                text: $visualDraft.pinnedCertSha256,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "Hysteria2 自签证书 SHA256 指纹 (pcs)",
                    meaning: "新版 Xray 核心已升级为使用证书 SHA256 指纹固定（pcs）替代旧版 allowInsecure。若服务端为自签证书，填入其 SHA256 指纹即可安全通过握手。",
                    example: "64 位十六进制 SHA256（正规证书留空）",
                    nextStep: "使用正规域名证书时留空即可；自签证书请填入服务端输出的 SHA256 指纹。"
                )
            )

            if isAdvancedTier {
                SurfaceDivider(leadingInset: 0)
                GuidedToggleRow(
                    title: "Salamander 流量混淆",
                    subtitle: "消除 QUIC 协议标准握手特征",
                    isOn: $visualDraft.hy2ObfsEnabled,
                    help: FieldHelpSpec(
                        title: "Hysteria2 Salamander 混淆",
                        meaning: "使用预共享混淆密码对所有 QUIC UDP 数据包做随机化异或混淆，防止运营商针对 QUIC 限速或阻断。",
                        example: "仅在服务端配置了 obfs: salamander 时开启",
                        nextStep: "必须与服务端混淆开关和混淆密码严格一致，否则无法通信。"
                    )
                )

                if visualDraft.hy2ObfsEnabled {
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "混淆密码",
                        placeholder: "输入 Salamander 混淆密码",
                        text: $visualDraft.hy2ObfsPassword,
                        monospaced: true
                    )
                }

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "最大上行带宽",
                    placeholder: "选填，如 50 mbps（留空自动 BBR）",
                    text: $visualDraft.hy2UpBandwidth,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Hysteria2 上行带宽声明",
                        meaning: "留空时默认使用温和高效的 BBR 拥塞控制；填写本地真实最大上传带宽（如 50 mbps）则会激活 Brutal 暴力发包抗丢包算法。",
                        example: "50 mbps（或留空）",
                        nextStep: "日常使用留空即可；高丢包跨洋线路可填本地真实上传带宽（切勿虚标超过物理带宽）。"
                    )
                )

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "最大下行带宽",
                    placeholder: "选填，如 200 mbps（留空自动 BBR）",
                    text: $visualDraft.hy2DownBandwidth,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Hysteria2 下行带宽声明",
                        meaning: "告知服务端按多大的目标速率向本机发送数据流。",
                        example: "200 mbps（或留空）",
                        nextStep: "不确定时留空使用自动 BBR 即可获得稳定高速体验。"
                    )
                )

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "端口跳跃范围 (mport)",
                    placeholder: "选填，如 20000-30000",
                    text: $visualDraft.hy2HopPorts,
                    monospaced: true,
                    help: FieldHelpSpec(
                        title: "Hysteria2 动态端口跳跃 (udphop)",
                        meaning: "定期在服务端指定的 UDP 端口段内平滑切换通信端口，防止运营商对单一 UDP 端口做长连接QoS限速。",
                        example: "20000-30000（未开启端口跳跃请留空）",
                        nextStep: "仅在服务端配置了端口跳跃转发（iptables / nftables 端口段映射）时填写。"
                    )
                )

                if !visualDraft.hy2HopPorts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "跳跃间隔 (秒)",
                        placeholder: "30 或 20-40",
                        text: $visualDraft.hy2HopInterval,
                        monospaced: true
                    )
                }

                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "ALPN",
                    placeholder: "h3",
                    text: $visualDraft.alpnText,
                    monospaced: true
                )
            }
        }
    }

    private var wireguardAdvancedSection: some View {
        SurfaceGroup(title: "WireGuard 进阶隧道参数") {
            GuidedInputRow(
                title: "预共享密钥 (PSK)",
                placeholder: "选填，Base64 PreSharedKey",
                text: $visualDraft.wgPreSharedKey,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "WireGuard 预共享对称密钥",
                    meaning: "在公钥加密之上增加一层抗量子对称密钥保护，对应 [Peer] 中的 PresharedKey。",
                    example: "留空或 44 位 Base64 密钥",
                    nextStep: "仅当服务端配置了 PresharedKey 时填写。"
                )
            )

            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "Reserved 保留字节",
                placeholder: "选填，如 12,34,56",
                text: $visualDraft.wgReservedText,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "WireGuard Reserved 字段 (Cloudflare WARP)",
                    meaning: "WireGuard 包头中的 3 个保留字节（十进制逗号分隔），Cloudflare WARP 依赖此字段做客户端设备路由校验。",
                    example: "0,0,0 或 128,45,210",
                    nextStep: "普通自建 WireGuard 留空；WARP 节点请填入提取到的 3 个十进制数字。"
                )
            )

            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "隧道 MTU",
                placeholder: "1420",
                text: $visualDraft.wgMTUText,
                monospaced: true,
                keyboard: .number,
                help: FieldHelpSpec(
                    title: "WireGuard 最大传输单元 (MTU)",
                    meaning: "控制单个加密隧道数据包最大字节数，过大可能导致部分网页卡死打不开。",
                    example: "1420（移动蜂窝或 PPPoE 可调为 1280 ~ 1380）",
                    nextStep: "默认 1420；若出现能 ping 通但网页加载卡住，可改为 1280。"
                )
            )

            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "NAT 保活间隔 (秒)",
                placeholder: "选填，如 25",
                text: $visualDraft.wgKeepAliveText,
                monospaced: true,
                keyboard: .number,
                help: FieldHelpSpec(
                    title: "PersistentKeepalive 保活秒数",
                    meaning: "定期发送空心跳包防止家用路由器或运营商 NAT 映射超时断开。",
                    example: "25",
                    nextStep: "建议填 25 或留空。"
                )
            )

            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "AllowedIPs",
                placeholder: "0.0.0.0/0, ::/0",
                text: $visualDraft.wgAllowedIPs,
                monospaced: true
            )
        }
    }

    private var httpTlsSection: some View {
        let isSocks = visualDraft.proto == .socks
        return SurfaceGroup(title: isSocks ? "SOCKS5 TLS 传输加密" : "HTTPS 代理加密") {
            GuidedToggleRow(
                title: isSocks ? "启用 SOCKS5 over TLS" : "启用 HTTPS (TLS 加密)",
                subtitle: isSocks ? "在外层包裹 TLS 加密传输 SOCKS5 流量" : "连接基于 TLS 加密的 HTTPS 代理服务器",
                isOn: Binding(
                    get: { visualDraft.security == .tls },
                    set: { enabled in
                        visualDraft.security = enabled ? .tls : .none
                        if !isSocks {
                            if enabled && visualDraft.portText == "8080" {
                                visualDraft.portText = "443"
                            } else if !enabled && visualDraft.portText == "443" {
                                visualDraft.portText = "8080"
                            }
                        }
                    }
                ),
                help: FieldHelpSpec(
                    title: isSocks ? "SOCKS5 over TLS" : "HTTP vs HTTPS 代理",
                    meaning: isSocks ? "标准明文 SOCKS5 适合局域网；公网部署的加密 SOCKS5 服务需开启 TLS 安全层。" : "普通 HTTP 代理为明文连接（常用于局域网）；公网 HTTPS 代理外层包裹了 TLS 加密。",
                    example: "公网代理建议开启 TLS",
                    nextStep: "根据服务端是否开启了 TLS 证书监听选择开关。"
                )
            )

            if visualDraft.security == .tls && isAdvancedTier {
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "SNI 域名",
                    placeholder: "选填，默认同服务器地址",
                    text: $visualDraft.serverName,
                    monospaced: true
                )
                if isSocks {
                    SurfaceDivider(leadingInset: 0)
                    utlsFingerprintPickerRow
                }
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "证书 SHA256 指纹",
                    placeholder: "选填，自签证书填入 pcs 指纹",
                    text: $visualDraft.pinnedCertSha256,
                    monospaced: true
                )
            }
        }
    }

    // MARK: - Section 5: Universal Advanced Mux & Socket Options

    private var muxAndDialerAdvancedSection: some View {
        let isVisionFlow = visualDraft.proto == .vless
            && !visualDraft.vlessFlow.isEmpty
            && visualDraft.network == .tcp
            && !visualDraft.tcpHeaderHttpEnabled
            && (visualDraft.security == .reality || visualDraft.security == .tls)

        return SurfaceGroup(title: "多路复用与网络调优") {
            if visualDraft.proto.supportsNativeMultiplex {
                GuidedToggleRow(
                    title: "Multiplex / XUDP 多路复用",
                    subtitle: isVisionFlow ? "XTLS-Vision 下自动仅对 XUDP (UDP) 启用复用" : "在单条物理连接上并发承载多路子请求，降低握手延迟",
                    isOn: $visualDraft.muxEnabled,
                    help: FieldHelpSpec(
                        title: "Xray v26 Multiplex / XUDP 多路复用",
                        meaning: "对应 Xray v26 settings.multiplex 参数：将多次并发请求或 XUDP 数据包合并复用。当启用 xtls-rprx-vision 时自动遵循官方规范仅启用 XUDP 复用。",
                        example: "WS / gRPC 可按需开启；Reality Vision 下仅复用 UDP",
                        nextStep: "不确定时保持关闭即可。"
                    )
                )

                if visualDraft.muxEnabled {
                    if !isVisionFlow {
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "TCP 最大并发内层流",
                            placeholder: "8",
                            text: $visualDraft.muxConcurrencyText,
                            monospaced: true,
                            keyboard: .number
                        )
                    }
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "XUDP 最大并发流",
                        placeholder: "16",
                        text: $visualDraft.muxXudpConcurrencyText,
                        monospaced: true,
                        keyboard: .number
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedPickerRow(title: "UDP/443 (QUIC) 策略") {
                        Picker("QUIC", selection: $visualDraft.muxUdp443Policy) {
                            ForEach(VisualOutboundDraft.muxQuicPolicies, id: \.self) { p in
                                Text(p).tag(p)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                }

                SurfaceDivider(leadingInset: 0)
            }

            if visualDraft.proto.supportsTCPFastOpen && visualDraft.network != .kcp {
                GuidedToggleRow(
                    title: "TCP Fast Open (快速握手)",
                    subtitle: "缩短首次 TCP 建连往返耗时",
                    isOn: $visualDraft.tcpFastOpen,
                    help: FieldHelpSpec(
                        title: "TCP Fast Open (TFO)",
                        meaning: "在 TCP 三次握手的 SYN 包中直接携带首包数据，可节省 1 个 RTT 握手时间（需服务端内核同样开启 TFO）。",
                        example: "默认关闭",
                        nextStep: "若开启后部分网络无法建连，请关闭此项。"
                    )
                )

                SurfaceDivider(leadingInset: 0)
            }

            GuidedPickerRow(
                title: "目标域名解析策略",
                help: FieldHelpSpec(
                    title: "Outbound DomainStrategy",
                    meaning: "AsIs 直接把域名发给远端服务器解析（最防 DNS 污染）；UseIPv4v6 / UseIPv4 则在本地先解析出 IP。",
                    example: "AsIs（推荐）",
                    nextStep: "建议保持默认「AsIs」。"
                )
            ) {
                Picker("DomainStrategy", selection: $visualDraft.domainStrategy) {
                    ForEach(VisualOutboundDraft.domainStrategies, id: \.self) { ds in
                        Text(ds).tag(ds)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            SurfaceDivider(leadingInset: 0)

            let chainCandidates = store.directOutboundNodes.filter { $0.id != existingNode?.id }
            if !chainCandidates.isEmpty {
                GuidedPickerRow(
                    title: "前置链式多跳代理",
                    stackOnCompactPhone: true,
                    help: FieldHelpSpec(
                        title: "多跳洋葱式链式代理 (Multi-Hop Chain)",
                        meaning: "启用后，本机将先连接所选的「前置跳板节点」，再由跳板节点连接当前「落地目标节点」（本机 → 前置跳板 → 当前节点 → 目标网站），隐藏本机真实 IP 并保护落地机。",
                        example: "无（单跳直连）或 任选一个中转节点",
                        nextStep: "需要中转落地时直接从下拉菜单选择前置节点；常规单节点保持「无（单跳直连）」。"
                    )
                ) {
                    Picker(
                        tr("前置链式多跳代理"),
                        selection: Binding(
                            get: { visualDraft.dialerProxyTag },
                            set: { visualDraft.dialerProxyTag = $0 }
                        )
                    ) {
                        Text(tr("无（单跳直连）")).tag("")
                        ForEach(chainCandidates) { hop in
                            Text("\(hop.name) (\(hop.protocolName))").tag("chain-hop-\(hop.id.uuidString)")
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 230)
                }

                SurfaceDivider(leadingInset: 0)
            }

            GuidedInputRow(
                title: "前置链式代理 Tag",
                placeholder: "选填，dialerProxy 出站标识",
                text: $visualDraft.dialerProxyTag,
                monospaced: true,
                help: FieldHelpSpec(
                    title: "链式落地代理 (dialerProxy)",
                    meaning: "高级拓扑用法：指定通过另一个前置出站节点转发流量以实现中转落地链式代理。",
                    example: "常规单节点必须留空",
                    nextStep: "单节点连接请保持留空。"
                )
            )
        }
    }

    // MARK: - Multi-Kernel Engine Family Selector & Dedicated Visual Editors

    private var engineFamilySelectorCard: some View {
        SurfaceGroup(title: "协议类型") {
            if GuidedFormLayoutMetrics.isCompactPhone {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8),
                    ],
                    spacing: 8
                ) {
                    ForEach(VisualEngineFamily.allCases) { fam in
                        let selected = engineFamily == fam
                        Button {
                            guard engineFamily != fam else { return }
                            HapticsManager.playLightTap()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
                                engineFamily = fam
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: fam.icon)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(selected ? SuperRayBrandPalette.themeBlueLight : .secondary)

                                Text(fam.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(selected ? .primary : .secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                    .fill(selected ? AppTheme.elevatedCardFill(for: colorScheme) : AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                            .strokeBorder(
                                                selected
                                                    ? SuperRayBrandPalette.themeBlueLight.opacity(0.70)
                                                    : AppTheme.hairlineColor(for: colorScheme),
                                                lineWidth: selected ? 1.2 : 0.7
                                            )
                                    }
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            } else {
                GlassSegmentedBar(
                    items: VisualEngineFamily.allCases.map { fam in
                        .init(value: fam, title: fam.title, systemImage: fam.icon)
                    },
                    selection: $engineFamily,
                    expandsToFillWidth: true,
                    verticalItemPadding: 7,
                    fontSize: 12.5
                )
                .padding(.vertical, 6)
            }
        }
    }

    private var masqueSecurityAndTuningSection: some View {
        SurfaceGroup(title: "MASQUE HTTP/3 QUIC 与 TLS 参数") {
            GuidedInputRow(
                title: "SNI 域名",
                placeholder: visualDraft.masqueWarpMode ? "consumer-masque.cloudflareclient.com" : "选填，默认同服务器地址",
                text: $visualDraft.serverName,
                monospaced: true
            )

            if !visualDraft.masqueWarpMode {
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "MASQUE 模板路径",
                    placeholder: "/.well-known/masque/ip/{target}/{ipproto}/",
                    text: $visualDraft.masquePath,
                    monospaced: true
                )
            }

            if isAdvancedTier {
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "远端 DNS",
                    placeholder: "1.1.1.1, 8.8.8.8",
                    text: $visualDraft.masqueRemoteDNS,
                    monospaced: true
                )
                SurfaceDivider(leadingInset: 0)
                GuidedInputRow(
                    title: "证书 SHA256 指纹",
                    placeholder: "选填，自签证书填入 pcs 指纹",
                    text: $visualDraft.pinnedCertSha256,
                    monospaced: true
                )
            }
        }
    }

    // MARK: - 1. ExtraCore Visual Section (TUIC v5 / AnyTLS / SSH / ShadowTLS v3)

    private var extraCoreVisualSection: some View {
        VStack(spacing: 16) {
            SurfaceGroup(title: "扩展协议与服务器参数") {
                GuidedSegmentedOptionRow(
                    title: "扩展协议类型",
                    items: ExtraCoreProtocolKind.allCases.map { item in
                        .init(value: item, title: item.displayName)
                    },
                    selection: Binding(
                        get: { extraSpec.proto },
                        set: { newProto in
                            let oldDefault = extraSpec.proto.defaultPort
                            extraSpec.proto = newProto
                            if extraSpec.port == oldDefault || extraSpec.port <= 0 {
                                extraSpec.port = newProto.defaultPort
                            }
                            extraSpec.alpn = newProto == .tuic ? ["h3"] : []
                        }
                    ),
                    help: FieldHelpSpec(
                        title: "扩展协议类型",
                        meaning: "支持 TUIC v5、AnyTLS、SSH 隧道与 ShadowTLS v3，自动接入分流与负载均衡。",
                        example: "TUIC v5 / AnyTLS / SSH / ShadowTLS v3",
                        nextStep: "选择服务端部署的协议并填写对应认证信息。"
                    )
                )

                SurfaceDivider(leadingInset: 0)

                GuidedInputRow(
                    title: "服务器地址",
                    placeholder: "域名或 IP，如 hk.example.com",
                    text: $extraSpec.server,
                    monospaced: true,
                    keyboard: .url
                )

                SurfaceDivider(leadingInset: 0)

                GuidedInputRow(
                    title: "端口",
                    placeholder: "\(extraSpec.proto.defaultPort)",
                    text: Binding(
                        get: { "\(extraSpec.port)" },
                        set: { extraSpec.port = max(1, min(65535, Int($0.filter(\.isNumber)) ?? extraSpec.proto.defaultPort)) }
                    ),
                    monospaced: true,
                    keyboard: .number
                )

                SurfaceDivider(leadingInset: 0)

                switch extraSpec.proto {
                case .tuic:
                    GuidedInputRow(
                        title: "用户 UUID",
                        placeholder: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
                        text: $extraSpec.uuid,
                        monospaced: true
                    ) {
                        miniInlineActionPill(title: "随机") {
                            extraSpec.uuid = UUID().uuidString.lowercased()
                        }
                    }
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "连接密码",
                        placeholder: "输入 TUIC v5 密码",
                        text: $extraSpec.password,
                        monospaced: true
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "SNI 域名",
                        placeholder: extraSpec.server.isEmpty ? "选填，默认同服务器地址" : extraSpec.server,
                        text: $extraSpec.sni,
                        monospaced: true
                    )
                    if isAdvancedTier {
                        SurfaceDivider(leadingInset: 0)
                        GuidedPickerRow(title: "QUIC 拥塞控制") {
                            Picker("CC", selection: $extraSpec.congestionControl) {
                                Text("BBR").tag("bbr")
                                Text("Cubic").tag("cubic")
                                Text("NewReno").tag("new_reno")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        SurfaceDivider(leadingInset: 0)
                        GuidedPickerRow(title: "UDP 转发模式") {
                            Picker("UDP", selection: $extraSpec.udpRelayMode) {
                                Text(tr("Native (原生数据报)")).tag("native")
                                Text(tr("QUIC Stream (流封装)")).tag("quic")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "0-RTT 快速握手",
                            subtitle: "缩短 QUIC 重连首包耗时",
                            isOn: $extraSpec.zeroRTTHandshake
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "ALPN",
                            placeholder: "h3",
                            text: Binding(
                                get: { extraSpec.alpn.joined(separator: ",") },
                                set: { raw in
                                    let list = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                                    extraSpec.alpn = list.isEmpty ? ["h3"] : list
                                }
                            ),
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "心跳保活间隔",
                            placeholder: "10s（留空默认 10s）",
                            text: $extraSpec.tuicHeartbeat,
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "禁止发送 SNI (disable_sni)",
                            isOn: $extraSpec.disableSNI
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "跳过 TLS 证书验证",
                            subtitle: "仅自签测试证书需要开启",
                            isOn: $extraSpec.skipCertVerify
                        )
                    }

                case .anytls:
                    GuidedInputRow(
                        title: "AnyTLS 密码",
                        placeholder: "输入服务端 AnyTLS 认证密码",
                        text: $extraSpec.password,
                        monospaced: true
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "SNI 域名",
                        placeholder: extraSpec.server.isEmpty ? "选填，默认同服务器地址" : extraSpec.server,
                        text: $extraSpec.sni,
                        monospaced: true
                    )
                    if isAdvancedTier {
                        SurfaceDivider(leadingInset: 0)
                        GuidedPickerRow(title: "uTLS 浏览器指纹") {
                            Picker("uTLS", selection: $extraSpec.utlsFingerprint) {
                                ForEach(["chrome", "safari", "ios", "firefox", "edge", "auto", "random", ""], id: \.self) { fp in
                                    Text(fp.isEmpty ? tr("系统默认") : fp).tag(fp)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "最小空闲保活会话",
                            placeholder: "0",
                            text: Binding(
                                get: { "\(extraSpec.minIdleSession)" },
                                set: { extraSpec.minIdleSession = max(0, min(32, Int($0.filter(\.isNumber)) ?? 0)) }
                            ),
                            monospaced: true,
                            keyboard: .number
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "ALPN",
                            placeholder: "选填，如 h2,http/1.1",
                            text: Binding(
                                get: { extraSpec.alpn.filter { $0.lowercased() != "h3" }.joined(separator: ",") },
                                set: { raw in
                                    extraSpec.alpn = raw
                                        .split(separator: ",")
                                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                        .filter { !$0.isEmpty && $0.lowercased() != "h3" }
                                }
                            ),
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "禁止发送 SNI (disable_sni)",
                            isOn: $extraSpec.disableSNI
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "跳过 TLS 证书验证",
                            isOn: $extraSpec.skipCertVerify
                        )
                    }

                case .ssh:
                    GuidedInputRow(
                        title: "SSH 用户名",
                        placeholder: "root",
                        text: $extraSpec.sshUser,
                        monospaced: true
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedSegmentedOptionRow(
                        title: "主要认证方式",
                        items: [
                            .init(value: false, title: tr("密码登录")),
                            .init(value: true, title: tr("PEM 私钥")),
                        ],
                        selection: $sshUsePrivateKey
                    )
                    SurfaceDivider(leadingInset: 0)
                    if sshUsePrivateKey {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(tr("SSH 私钥 (PEM)"))
                                    .font(AppTheme.rowTitleFont)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                miniInlineActionPill(title: "粘贴私钥") {
                                    if let clip = PlatformClipboard.getString() {
                                        extraSpec.sshPrivateKeyPEM = clip
                                    }
                                }
                            }
                            TextEditor(text: $extraSpec.sshPrivateKeyPEM)
                                .font(.system(size: 12, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 110)
                                .padding(8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                )
                        }
                        .padding(.vertical, 6)

                        if isAdvancedTier {
                            SurfaceDivider(leadingInset: 0)
                            GuidedInputRow(
                                title: "私钥口令 (Passphrase)",
                                placeholder: "选填，无口令留空",
                                text: $extraSpec.sshPrivateKeyPassphrase,
                                monospaced: true
                            )
                            SurfaceDivider(leadingInset: 0)
                            GuidedInputRow(
                                title: "附加登录密码 (双因子选填)",
                                placeholder: "选填，服务端要求公钥+密码双认证时填写",
                                text: $extraSpec.password,
                                monospaced: true
                            )
                        }
                    } else {
                        GuidedInputRow(
                            title: "SSH 登录密码",
                            placeholder: "输入服务器 SSH 密码",
                            text: $extraSpec.password,
                            monospaced: true
                        )
                    }
                    if isAdvancedTier {
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "服务端公钥固定 (Host Key)",
                            placeholder: "选填，如 ssh-ed25519 AAAAC3...",
                            text: Binding(
                                get: { extraSpec.sshHostKeys.joined(separator: ", ") },
                                set: { raw in
                                    extraSpec.sshHostKeys = raw
                                        .split(separator: ",")
                                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                        .filter { !$0.isEmpty }
                                }
                            ),
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "客户端版本标识",
                            placeholder: "选填，如 SSH-2.0-OpenSSH_9.8",
                            text: $extraSpec.sshClientVersion,
                            monospaced: true
                        )
                    }

                case .shadowtls:
                    if extraSpec.shadowTLSVersion > 1 {
                        GuidedInputRow(
                            title: "ShadowTLS 握手密码",
                            placeholder: "外层 TLS 伪装握手密码",
                            text: $extraSpec.password,
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                    }
                    GuidedInputRow(
                        title: "伪装目标域名 (SNI)",
                        placeholder: "如 www.apple.com 或 cloudflare.com",
                        text: $extraSpec.sni,
                        monospaced: true
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedPickerRow(title: "内层 SS 加密套件") {
                        Picker("SS", selection: $extraSpec.innerSSMethod) {
                            ForEach(VisualOutboundDraft.ssMethods.filter { $0 != "none" }, id: \.self) { m in
                                Text(m).tag(m)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "内层 SS 密码 / 密钥",
                        placeholder: "内层 Shadowsocks 密码或 Base64 密钥（支持 iPSK:uPSK）",
                        text: $extraSpec.innerSSPassword,
                        monospaced: true
                    ) {
                        if extraSpec.innerSSMethod.hasPrefix("2022-") {
                            miniInlineActionPill(title: "生成") {
                                let bytes = extraSpec.innerSSMethod.contains("128") ? 16 : 32
                                extraSpec.innerSSPassword = Self.generateRandomBase64Key(byteCount: bytes)
                            }
                        }
                    }
                    if isAdvancedTier {
                        SurfaceDivider(leadingInset: 0)
                        GuidedPickerRow(title: "ShadowTLS 协议版本") {
                            Picker("Version", selection: $extraSpec.shadowTLSVersion) {
                                Text("v3 (推荐)").tag(3)
                                Text("v2").tag(2)
                                Text("v1").tag(1)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        SurfaceDivider(leadingInset: 0)
                        GuidedPickerRow(title: "uTLS 浏览器指纹") {
                            Picker("uTLS", selection: $extraSpec.utlsFingerprint) {
                                ForEach(["chrome", "safari", "ios", "firefox", "edge", "random", ""], id: \.self) { fp in
                                    Text(fp.isEmpty ? tr("系统默认") : fp).tag(fp)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        SurfaceDivider(leadingInset: 0)
                        GuidedInputRow(
                            title: "ALPN",
                            placeholder: "选填，如 h2,http/1.1",
                            text: Binding(
                                get: { extraSpec.alpn.filter { $0.lowercased() != "h3" }.joined(separator: ",") },
                                set: { raw in
                                    extraSpec.alpn = raw
                                        .split(separator: ",")
                                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                        .filter { !$0.isEmpty && $0.lowercased() != "h3" }
                                }
                            ),
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "禁止发送 SNI (disable_sni)",
                            isOn: $extraSpec.disableSNI
                        )
                        SurfaceDivider(leadingInset: 0)
                        GuidedToggleRow(
                            title: "跳过 TLS 证书验证",
                            isOn: $extraSpec.skipCertVerify
                        )
                    }
                }
            }
        }
    }

    // MARK: - 2. Enterprise VPN Visual Section (OpenVPN / Apple IKEv2 / Cisco IPsec / L2TP)

    private var enterpriseVPNVisualSection: some View {
        VStack(spacing: 16) {
            SurfaceGroup(title: "企业与标准 VPN 协议") {
                GuidedSegmentedOptionRow(
                    title: "VPN 隧道标准",
                    items: [
                        .init(value: SuperRayEngineKind.openVPN, title: "OpenVPN"),
                        .init(value: SuperRayEngineKind.appleIKEv2, title: "IKEv2"),
                        .init(value: SuperRayEngineKind.appleCiscoIPSec, title: "Cisco IPsec"),
                        .init(value: SuperRayEngineKind.systemL2TP, title: "L2TP"),
                    ],
                    selection: $enterpriseSubKind
                )

                SurfaceDivider(leadingInset: 0)

                switch enterpriseSubKind {
                case .openVPN:
                    openVPNFieldsContent
                case .appleIKEv2:
                    ikev2FieldsContent
                case .appleCiscoIPSec:
                    ciscoIPSecFieldsContent
                default:
                    l2tpFieldsContent
                }
            }
        }
    }

    @ViewBuilder
    private var openVPNFieldsContent: some View {
        GuidedSegmentedOptionRow(
            title: "配置填写方式",
            items: [
                .init(value: true, title: tr("导入 .ovpn 配置")),
                .init(value: false, title: tr("表单填写")),
            ],
            selection: Binding(
                get: { openVPNUseRawText },
                set: { useRaw in
                    openVPNUseRawText = useRaw
                    openVPNSpec.useRawOVPNText = useRaw
                    if !useRaw {
                        openVPNSpec.hydrateFieldsFromRawOVPNIfNeeded()
                    }
                }
            )
        )

        SurfaceDivider(leadingInset: 0)

        if openVPNUseRawText {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(tr("OpenVPN (.ovpn) 配置"))
                        .font(AppTheme.rowTitleFont)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    miniInlineActionPill(title: "选择文件") {
                        showingOVPNFileImporter = true
                    }
                    miniInlineActionPill(title: "粘贴") {
                        if let clip = PlatformClipboard.getString() {
                            openVPNSpec.rawOVPNText = clip
                        }
                    }
                }
                TextEditor(text: $openVPNSpec.rawOVPNText)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 150)
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                            }
                    )
            }
            .padding(.vertical, 6)
        } else {
            GuidedInputRow(
                title: "服务器地址",
                placeholder: "vpn.company.com",
                text: Binding(
                    get: { openVPNSpec.remoteHost },
                    set: {
                        openVPNSpec.useRawOVPNText = false
                        openVPNSpec.remoteHost = $0
                    }
                ),
                monospaced: true,
                keyboard: .url
            )
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "端口",
                placeholder: "1194",
                text: Binding(
                    get: { "\(openVPNSpec.remotePort)" },
                    set: {
                        openVPNSpec.useRawOVPNText = false
                        openVPNSpec.remotePort = max(1, min(65535, Int($0.filter(\.isNumber)) ?? 1194))
                    }
                ),
                monospaced: true,
                keyboard: .number
            )
            SurfaceDivider(leadingInset: 0)
            GuidedSegmentedOptionRow(
                title: "传输协议",
                items: [
                    .init(value: "UDP", title: "UDP"),
                    .init(value: "TCP", title: "TCP"),
                ],
                selection: Binding(
                    get: { openVPNSpec.transportProtocol.uppercased() },
                    set: {
                        openVPNSpec.useRawOVPNText = false
                        openVPNSpec.transportProtocol = $0
                    }
                )
            )
            SurfaceDivider(leadingInset: 0)
            GuidedPickerRow(title: "数据通道加密") {
                Picker("Cipher", selection: $openVPNSpec.cipher) {
                    Text("AES-256-GCM").tag("AES-256-GCM")
                    Text("AES-192-GCM").tag("AES-192-GCM")
                    Text("AES-128-GCM").tag("AES-128-GCM")
                    Text("CHACHA20-POLY1305").tag("CHACHA20-POLY1305")
                    Text("AES-256-CBC").tag("AES-256-CBC")
                    Text("AES-128-CBC").tag("AES-128-CBC")
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
            SurfaceDivider(leadingInset: 0)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(tr("CA 根证书 (<ca> PEM)"))
                        .font(AppTheme.rowTitleFont)
                    Spacer()
                    miniInlineActionPill(title: "粘贴证书") {
                        if let clip = PlatformClipboard.getString() {
                            openVPNSpec.rawOVPNText = ""
                            openVPNSpec.caCertPEM = clip
                        }
                    }
                }
                TextEditor(text: $openVPNSpec.caCertPEM)
                    .font(.system(size: 11.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 88)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8.5).fill(AppTheme.subtleFill(for: colorScheme)))
            }
            .padding(.vertical, 6)

            if isAdvancedTier {
                SurfaceDivider(leadingInset: 0)
                GuidedPickerRow(title: "HMAC 摘要算法 (auth)") {
                    Picker("Digest", selection: $openVPNSpec.digest) {
                        Text("SHA256").tag("SHA256")
                        Text("SHA512").tag("SHA512")
                        Text("SHA384").tag("SHA384")
                        Text("SHA1").tag("SHA1")
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                SurfaceDivider(leadingInset: 0)
                GuidedPickerRow(title: "控制通道静态密钥保护") {
                    Picker("TLSWrap", selection: $openVPNSpec.tlsWrapDirective) {
                        Text(tr("无 (None)")).tag("none")
                        Text("tls-crypt").tag("tls-crypt")
                        Text("tls-auth").tag("tls-auth")
                        Text("tls-crypt-v2").tag("tls-crypt-v2")
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                if openVPNSpec.tlsWrapDirective != "none" {
                    if openVPNSpec.tlsWrapDirective == "tls-auth" {
                        SurfaceDivider(leadingInset: 0)
                        GuidedPickerRow(title: "密钥方向 (key-direction)") {
                            Picker("KeyDir", selection: $openVPNSpec.keyDirection) {
                                Text(tr("1 (标准客户端)")).tag("1")
                                Text("0").tag("0")
                                Text(tr("双向 (无 key-direction)")).tag("bidirectional")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                    }
                    SurfaceDivider(leadingInset: 0)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("OpenVPN Static Key (\(openVPNSpec.tlsWrapDirective))")
                                .font(AppTheme.rowTitleFont)
                            Spacer()
                            miniInlineActionPill(title: "粘贴密钥") {
                                if let clip = PlatformClipboard.getString() {
                                    openVPNSpec.rawOVPNText = ""
                                    openVPNSpec.tlsWrapKeyPEM = clip
                                }
                            }
                        }
                        TextEditor(text: $openVPNSpec.tlsWrapKeyPEM)
                            .font(.system(size: 11.5, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 78)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 8.5).fill(AppTheme.subtleFill(for: colorScheme)))
                    }
                    .padding(.vertical, 5)
                }
                SurfaceDivider(leadingInset: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("客户端证书 (<cert> PEM，选填)"))
                        .font(AppTheme.rowTitleFont)
                    TextEditor(text: $openVPNSpec.clientCertPEM)
                        .font(.system(size: 11.5, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 72)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8.5).fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .padding(.vertical, 5)

                SurfaceDivider(leadingInset: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("客户端私钥 (<key> PEM，选填)"))
                        .font(AppTheme.rowTitleFont)
                    TextEditor(text: $openVPNSpec.clientKeyPEM)
                        .font(.system(size: 11.5, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 72)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8.5).fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .padding(.vertical, 5)
            }
        }

        if isAdvancedTier {
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "私钥口令 (选填)",
                placeholder: "加密客户端私钥 Passphrase（无口令留空）",
                text: $openVPNSpec.clientKeyPassphrase,
                monospaced: true
            )
        }

        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "认证用户名",
            placeholder: "选填（auth-user-pass 账号）",
            text: $openVPNSpec.username,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "认证密码",
            placeholder: "选填",
            text: $openVPNSpec.password,
            monospaced: true
        )
    }

    @ViewBuilder
    private var ikev2FieldsContent: some View {
        GuidedInputRow(
            title: "服务器地址",
            placeholder: "ikev2.company.com",
            text: $systemVPNSpec.serverAddress,
            monospaced: true,
            keyboard: .url
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "远程 ID (Remote ID)",
            placeholder: systemVPNSpec.serverAddress.isEmpty ? "留空默认同服务器地址" : systemVPNSpec.serverAddress,
            text: $systemVPNSpec.remoteIdentifier,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedPickerRow(title: "认证方式") {
            Picker("Auth", selection: $systemVPNSpec.authStyle) {
                ForEach(IPSecAuthenticationStyle.allCases) { style in
                    Text(tr(style.displayTitle)).tag(style)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
        SurfaceDivider(leadingInset: 0)

        switch systemVPNSpec.authStyle {
        case .eapUsernamePassword:
            GuidedInputRow(
                title: "EAP 用户名",
                placeholder: "输入账号用户名",
                text: $systemVPNSpec.username,
                monospaced: true
            )
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "EAP 密码",
                placeholder: "输入账号密码",
                text: $systemVPNSpec.password,
                monospaced: true
            )
        case .sharedSecretPSK:
            GuidedInputRow(
                title: "预共享密钥 (PSK)",
                placeholder: "输入 IPsec Shared Secret",
                text: $systemVPNSpec.sharedSecret,
                monospaced: true
            )
        case .certificatePKCS12:
            GuidedInputRow(
                title: "PKCS#12 证书 (Base64)",
                placeholder: "粘贴 .p12 证书 Base64 数据",
                text: $systemVPNSpec.pkcs12Base64,
                monospaced: true
            )
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "证书导入密码",
                placeholder: "输入 .p12 密码",
                text: $systemVPNSpec.pkcs12Passphrase,
                monospaced: true
            )
        }

        if isAdvancedTier {
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "本地 ID (Local ID)",
                placeholder: "选填，客户端身份标识",
                text: $systemVPNSpec.localIdentifier,
                monospaced: true
            )
            SurfaceDivider(leadingInset: 0)
            GuidedPickerRow(title: "SA 加密套件") {
                Picker("Suite", selection: $systemVPNSpec.ikeEncryption) {
                    Text(tr("自动协商 (兼容主流服务端)")).tag("Auto")
                    Text("AES-256-GCM (MODP-2048)").tag("AES-256-GCM")
                    Text("AES-256-GCM (ECP-256)").tag("AES-256-ECP256")
                    Text("AES-256-GCM (ECP-384)").tag("AES-256-GCM-ECP384")
                    Text("AES-128-GCM").tag("AES-128-GCM")
                    Text("ChaCha20Poly1305").tag("ChaCha20Poly1305")
                    Text("AES-256-CBC").tag("AES-256")
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
            SurfaceDivider(leadingInset: 0)
            GuidedToggleRow(
                title: "完美前向保密 (PFS)",
                isOn: $systemVPNSpec.enablePFS
            )
            SurfaceDivider(leadingInset: 0)
            GuidedToggleRow(
                title: "MOBIKE 网络漫游",
                subtitle: "Wi-Fi 与蜂窝切换时无缝保持隧道",
                isOn: $systemVPNSpec.enableMOBIKE
            )
            SurfaceDivider(leadingInset: 0)
            GuidedToggleRow(
                title: "接管所有网络流量",
                isOn: $systemVPNSpec.sendAllTraffic
            )
        }
    }

    @ViewBuilder
    private var ciscoIPSecFieldsContent: some View {
        GuidedInputRow(
            title: "服务器地址",
            placeholder: "vpn.enterprise.com",
            text: $systemVPNSpec.serverAddress,
            monospaced: true,
            keyboard: .url
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "XAuth 用户名",
            placeholder: "输入企业 VPN 账号",
            text: $systemVPNSpec.username,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "XAuth 密码",
            placeholder: "输入企业 VPN 密码",
            text: $systemVPNSpec.password,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "群组名称 (Group Name)",
            placeholder: "选填，Cisco IPsec Group Name",
            text: $systemVPNSpec.localIdentifier,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        if systemVPNSpec.authStyle == .certificatePKCS12 {
            GuidedInputRow(
                title: "PKCS#12 证书 (Base64)",
                placeholder: "粘贴 .p12 证书 Base64 数据",
                text: $systemVPNSpec.pkcs12Base64,
                monospaced: true
            )
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "证书导入密码",
                placeholder: "输入 .p12 密码",
                text: $systemVPNSpec.pkcs12Passphrase,
                monospaced: true
            )
        } else {
            GuidedInputRow(
                title: "群组预共享密钥 (PSK)",
                placeholder: "输入 IPsec Shared Secret",
                text: $systemVPNSpec.sharedSecret,
                monospaced: true
            )
        }
        if isAdvancedTier {
            SurfaceDivider(leadingInset: 0)
            GuidedSegmentedOptionRow(
                title: "认证凭证",
                items: [
                    .init(value: IPSecAuthenticationStyle.sharedSecretPSK, title: tr("群组 PSK")),
                    .init(value: IPSecAuthenticationStyle.certificatePKCS12, title: tr("PKCS#12 证书")),
                ],
                selection: $systemVPNSpec.authStyle
            )
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "远程 ID (Remote ID)",
                placeholder: "选填，服务端标识",
                text: $systemVPNSpec.remoteIdentifier,
                monospaced: true
            )
            SurfaceDivider(leadingInset: 0)
            GuidedToggleRow(
                title: "接管所有网络流量",
                isOn: $systemVPNSpec.sendAllTraffic
            )
        }
    }

    @ViewBuilder
    private var l2tpFieldsContent: some View {
        GuidedInputRow(
            title: "L2TP 服务器地址",
            placeholder: "l2tp.example.com",
            text: $systemVPNSpec.serverAddress,
            monospaced: true,
            keyboard: .url
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "账号用户名",
            placeholder: "输入 L2TP 用户名",
            text: $systemVPNSpec.username,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "账号密码",
            placeholder: "输入 L2TP 密码",
            text: $systemVPNSpec.password,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedInputRow(
            title: "IPsec 预共享密钥",
            placeholder: "输入 L2TP/IPsec Secret 密钥",
            text: $systemVPNSpec.sharedSecret,
            monospaced: true
        )
        SurfaceDivider(leadingInset: 0)
        GuidedToggleRow(
            title: "接管所有网络流量",
            subtitle: "对应系统 VPN 中的「发送所有流量」选项",
            isOn: $systemVPNSpec.sendAllTraffic
        )

        if !systemVPNSpec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            SurfaceDivider(leadingInset: 0)
            Button {
                var specCopy = systemVPNSpec
                specCopy.superrayEngine = .systemL2TP
                do {
                    let displayTitle = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "L2TP · \(specCopy.serverAddress)"
                        : name
                    _ = try SystemIPSecVPNService.shared.installOrLaunchL2TPProfile(
                        nodeName: displayTitle,
                        nodeID: existingNode?.id ?? UUID(),
                        spec: specCopy
                    )
                    store.showBanner(tr("已唤起系统 L2TP 描述文件安装器，也可点击右上角保存进节点列表随时调用"), tone: .info)
                } catch {
                    validationMessage = error.localizedDescription
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text(tr("安装系统 L2TP 描述文件"))
                        .font(.system(size: 13, weight: .semibold))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9.5)
                .padding(.horizontal, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.11))
                )
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 3. Tor Onion Routing Visual Section (`tor-nolzma.xcframework`)

    private static let popularTorExitCountries = ["CH", "NL", "DE", "IS", "SE", "US"]

    private var torOnionVisualSection: some View {
        let bridgeCandidates = store.directOutboundNodes.filter { $0.id != existingNode?.id }

        return VStack(spacing: 16) {
            SurfaceGroup(title: "洋葱路由") {
                GuidedPickerRow(
                    title: "前置跳板节点",
                    stackOnCompactPhone: true,
                    help: FieldHelpSpec(
                        title: "前置跳板节点",
                        meaning: "无法直连洋葱网络时，选择一个已有节点作为前置跳板连接。",
                        example: "任选一个低延迟可用节点",
                        nextStep: "受限网络建议选择一个前置节点；可直连时选「无（直连）」。"
                    )
                ) {
                    Picker(
                        tr("前置跳板节点"),
                        selection: Binding(
                            get: { torSpec.frontProxyNodeID },
                            set: { torSpec.frontProxyNodeID = $0 }
                        )
                    ) {
                        Text(tr("无（直连）")).tag(Optional<UUID>.none)
                        ForEach(bridgeCandidates) { candidate in
                            Text("\(candidate.name) (\(candidate.protocolName))").tag(Optional<UUID>.some(candidate.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 235)
                }

                SurfaceDivider(leadingInset: 0)

                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("优先出口国家 / 地区"))
                                .font(AppTheme.rowTitleFont)
                            Text(tr("可多选，留空则全球随机分配"))
                                .font(AppTheme.metaFont)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        if !torSpec.exitCountryCodes.isEmpty {
                            miniInlineActionPill(title: "清空") {
                                torSpec.exitCountryCodes = []
                                customTorExitCodesText = ""
                            }
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(Self.popularTorExitCountries, id: \.self) { code in
                                let active = torSpec.exitCountryCodes.contains(code)
                                Button {
                                    HapticsManager.playLightTap()
                                    if active {
                                        torSpec.exitCountryCodes.removeAll { $0 == code }
                                    } else {
                                        torSpec.exitCountryCodes.append(code)
                                    }
                                    customTorExitCodesText = torSpec.exitCountryCodes.joined(separator: ",")
                                } label: {
                                    HStack(spacing: 5) {
                                        RegionFlagBadge(code: code, width: 18, height: 12, cornerRadius: 2.5)
                                        Text("\(GeoIPRegionCatalog.displayName(for: code)) \(code)")
                                            .font(.system(size: 11.5, weight: .medium))
                                    }
                                    .foregroundStyle(active ? Color.white : Color.primary)
                                    .padding(.horizontal, 9.5)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(active ? SuperRayBrandPalette.themeBlueLight : AppTheme.subtleFill(for: colorScheme))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.vertical, 8)

                SurfaceDivider(leadingInset: 0)

                GuidedToggleRow(
                    title: "解析 .onion 域名",
                    subtitle: "支持浏览器直接访问 *.onion 地址",
                    isOn: $torSpec.enableOnionDNSMapping
                )

                if isAdvancedTier {
                    SurfaceDivider(leadingInset: 0)
                    GuidedInputRow(
                        title: "自定义出口代码",
                        placeholder: "如 CH,NL,IS（逗号分隔）",
                        text: Binding(
                            get: { customTorExitCodesText },
                            set: { text in
                                customTorExitCodesText = text
                                torSpec.exitCountryCodes = text
                                    .split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                                    .filter { $0.count == 2 }
                            }
                        ),
                        monospaced: true
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedToggleRow(
                        title: "严格锁定出口国家 (StrictNodes)",
                        subtitle: "绝不回退至未勾选的其他国家出口",
                        isOn: $torSpec.strictExitNodes
                    )
                    SurfaceDivider(leadingInset: 0)
                    GuidedToggleRow(
                        title: "按目标域名隔离独立洋葱电路",
                        subtitle: "不同网站自动走不同的三跳链路，防止跨站身份关联",
                        isOn: $torSpec.isolateDestinationAddress
                    )
                    SurfaceDivider(leadingInset: 0)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("自定义 Tor Bridge 网桥（选填，每行一条）"))
                            .font(AppTheme.rowTitleFont)
                        TextEditor(
                            text: Binding(
                                get: { customTorBridgesText },
                                set: { text in
                                    customTorBridgesText = text
                                    torSpec.customBridges = text
                                        .components(separatedBy: .newlines)
                                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                        .filter { !$0.isEmpty }
                                }
                            )
                        )
                        .font(.system(size: 11.5, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 72)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8.5).fill(AppTheme.subtleFill(for: colorScheme)))
                    }
                    .padding(.vertical, 5)
                }
            }
        }
    }

    // MARK: - Basic -> Advanced Quick Expand Card

    private var expandToAdvancedCalloutCard: some View {
        Button {
            HapticsManager.playLightTap()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                editorTier = .advanced
            }
        } label: {
            HStack(spacing: 12) {
                TonalIconWell(systemImage: "slider.horizontal.3")

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(tr("高级参数"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)

                        if visualDraft.hasNonDefaultAdvancedOptions {
                            Text(tr("已配置"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.13))
                                )
                        }
                    }

                    Text(tr("流控、伪装域名、指纹、混淆与多路复用"))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
            )
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var unsupportedVisualFallbackCard: some View {
        SurfaceGroup(
            contentPadding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        ) {
            HStack(spacing: 12) {
                TonalIconWell(systemImage: "curlybraces")
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("当前配置包含完整自定义拓扑或扩展协议字段，请使用 JSON 源码模式编辑"))
                        .font(AppTheme.rowTitleMediumFont)
                        .foregroundStyle(.primary)
                    Button {
                        editorTier = .rawJSON
                    } label: {
                        Text(tr("切换至 JSON 源码"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
        }
    }

    // MARK: - Raw JSON Mode Sections

    private var rawJSONConfigKindSection: some View {
        SurfaceGroup(title: "节点信息与源码类型") {
            GuidedInputRow(
                title: "节点名称",
                placeholder: "选填，留空自动命名",
                text: $name
            )
            SurfaceDivider(leadingInset: 0)
            GuidedInputRow(
                title: "所属分组",
                placeholder: "默认分组",
                text: $groupName
            )
            SurfaceDivider(leadingInset: 0)
            GuidedSegmentedOptionRow(
                title: "JSON 结构类型",
                items: [
                    .init(value: NodeConfigKind.outbound, title: NodeConfigKind.outbound.badgeTitle),
                    .init(value: NodeConfigKind.rawFullConfig, title: NodeConfigKind.rawFullConfig.badgeTitle),
                ],
                selection: $kind,
                help: FieldHelpSpec(
                    title: "单节点 Outbound vs 完整 Xray 配置",
                    meaning: "「节点」对应单个 Outbound 对象（自动接入 SuperRay 分流与负载均衡）；「完整配置」对应包含 inbounds/routing/outbounds 的完整 config.json。",
                    example: "节点 (Outbound)",
                    nextStep: "常规节点请选择「节点」；仅当您需要完全接管 Xray 全量路由拓扑时选「完整配置」。"
                )
            )
        }
    }

    private var isCurrentJSONValidObject: Bool {
        guard let data = jsonText.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
              !data.isEmpty,
              let obj = try? JSONSerialization.jsonObject(with: data) else {
            return false
        }
        return obj is [String: Any]
    }

    private var rawJSONEditorSection: some View {
        let validSyntax = isCurrentJSONValidObject
        #if os(macOS)
        let editorMinHeight: CGFloat = 310
        #else
        let editorMinHeight: CGFloat = 240
        #endif

        return SurfaceGroup(
            title: "JSON 配置",
            contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 14, trailing: 14)
        ) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(validSyntax ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)

                    Text(kind == .outbound ? "outbound.json" : "config.json")
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.primary)

                    Text(validSyntax ? tr("语法正常") : tr("待完善 JSON"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(validSyntax ? Color.green : Color.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill((validSyntax ? Color.green : Color.orange).opacity(0.12))
                        )
                }

                Spacer(minLength: 8)

                Button {
                    prettifyJSON()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(tr("格式化"))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                }
                .buttonStyle(.plain)

                Button {
                    PlatformClipboard.setString(jsonText)
                    store.showBanner(tr("已复制 JSON"), tone: .success)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(tr("复制"))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)

            TextEditor(text: $jsonText)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(.primary)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, minHeight: editorMinHeight)
                .padding(11)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                        }
                )
                .autocorrectionDisabled()
                .disableAutocapitalizationIfSupported()
        }
    }

    // MARK: - Helpers & Actions

    private func miniInlineActionPill(title: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.playLightTap()
            action()
        } label: {
            Text(tr(title))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                )
        }
        .buttonStyle(.plain)
    }

    private func applySmartDefaultsWhenSwitchingProtocol(
        from oldProto: VisualOutboundProtocol,
        to newProto: VisualOutboundProtocol
    ) {
        let trimmedPort = visualDraft.portText.trimmingCharacters(in: .whitespaces)
        if trimmedPort.isEmpty || VisualOutboundDraft.standardDefaultPorts.contains(trimmedPort) || trimmedPort == oldProto.defaultPort {
            visualDraft.portText = newProto.defaultPort
        }

        switch newProto {
        case .vless:
            if visualDraft.security == .none {
                visualDraft.security = .reality
            }
            if visualDraft.vlessFlow.isEmpty && visualDraft.network == .tcp {
                visualDraft.vlessFlow = "xtls-rprx-vision"
            }
            if visualDraft.alpnText == "h3" {
                visualDraft.alpnText = "h2,http/1.1"
            }
        case .vmess, .trojan:
            if visualDraft.security == .reality || (newProto == .trojan && visualDraft.security == .none) {
                visualDraft.security = .tls
            }
            if visualDraft.alpnText == "h3" {
                visualDraft.alpnText = "h2,http/1.1"
            }
        case .hysteria2, .masque:
            visualDraft.security = .tls
            visualDraft.alpnText = "h3"
        case .shadowsocks, .wireguard:
            visualDraft.network = .tcp
            visualDraft.security = .none
        case .socks, .http:
            if visualDraft.security == .reality {
                visualDraft.security = .none
            }
        }
    }

    private func syncActiveVisualModelToJSON() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]

        switch engineFamily {
        case .xrayCore:
            jsonText = visualDraft.buildJSONString(preservingFrom: jsonText)
        case .extraCore:
            if let data = try? encoder.encode(extraSpec),
               let str = String(data: data, encoding: .utf8) {
                jsonText = str
            }
        case .enterpriseVPN:
            if enterpriseSubKind == .openVPN {
                if let data = try? encoder.encode(openVPNSpec),
                   let str = String(data: data, encoding: .utf8) {
                    jsonText = str
                }
            } else {
                var spec = systemVPNSpec
                spec.superrayEngine = enterpriseSubKind
                if let data = try? encoder.encode(spec),
                   let str = String(data: data, encoding: .utf8) {
                    jsonText = str
                }
            }
        case .torOnion:
            if let data = try? encoder.encode(torSpec),
               let str = String(data: data, encoding: .utf8) {
                jsonText = str
            }
        }
    }

    private func restoreVisualStateFromCurrentJSON() {
        suppressVisualSync = true
        defer { suppressVisualSync = false }

        let detected = MultiEngineEnvelopeParser.detectEngine(from: jsonText)
        switch detected {
        case .extraCore:
            if let spec = MultiEngineEnvelopeParser.decodeExtraCore(from: jsonText) {
                engineFamily = .extraCore
                extraSpec = spec
                sshUsePrivateKey = !spec.sshPrivateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                visualSupported = true
                return
            }
        case .torOnion:
            if let spec = MultiEngineEnvelopeParser.decodeTor(from: jsonText) {
                engineFamily = .torOnion
                torSpec = spec
                customTorExitCodesText = spec.exitCountryCodes.joined(separator: ",")
                customTorBridgesText = spec.customBridges.joined(separator: "\n")
                visualSupported = true
                return
            }
        case .openVPN:
            if let spec = MultiEngineEnvelopeParser.decodeOpenVPN(from: jsonText) {
                engineFamily = .enterpriseVPN
                enterpriseSubKind = .openVPN
                openVPNSpec = spec
                openVPNUseRawText = spec.useRawOVPNText && !spec.rawOVPNText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                visualSupported = true
                return
            }
        case .appleIKEv2, .appleCiscoIPSec, .systemL2TP:
            if let spec = MultiEngineEnvelopeParser.decodeNativeSystemVPN(from: jsonText) {
                engineFamily = .enterpriseVPN
                enterpriseSubKind = detected
                systemVPNSpec = spec
                visualSupported = true
                return
            }
        case .xray:
            if let parsed = VisualOutboundDraft.parse(from: jsonText) {
                engineFamily = .xrayCore
                visualDraft = parsed
                visualSupported = true
                return
            }
        }
        visualSupported = false
    }

    private func bootstrapInitialState() {
        suppressVisualSync = true
        defer { suppressVisualSync = false }

        if let existingNode {
            name = existingNode.name
            groupName = existingNode.groupName
            kind = existingNode.kind == .loadBalancer ? .outbound : existingNode.kind
            jsonText = existingNode.jsonText
            if kind == .rawFullConfig {
                editorTier = .rawJSON
                visualSupported = false
            } else {
                restoreVisualStateFromCurrentJSON()
                editorTier = visualSupported ? .basic : .rawJSON
            }
        } else if jsonText.isEmpty {
            name = ""
            groupName = "默认分组"
            kind = .outbound
            engineFamily = .xrayCore
            visualDraft = VisualOutboundDraft()
            visualSupported = true
            editorTier = .basic
            jsonText = visualDraft.buildJSONString(preservingFrom: "")
        }
    }

    private func fillFormFromClipboardLink() async {
        guard let raw = PlatformClipboard.getString()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            validationMessage = tr("剪贴板为空，请先复制节点链接、.ovpn 或 JSON 配置。")
            return
        }

        // 0. OpenVPN `.ovpn` text in clipboard
        if SubscriptionService.looksLikeOpenVPNConfig(raw) {
            suppressVisualSync = true
            kind = .outbound
            engineFamily = .enterpriseVPN
            enterpriseSubKind = .openVPN
            openVPNUseRawText = true
            openVPNSpec = OpenVPNNodeSpec(rawOVPNText: raw)
            visualSupported = true
            if editorTier == .rawJSON { editorTier = .basic }
            syncActiveVisualModelToJSON()
            suppressVisualSync = false
            validationMessage = nil
            store.showBanner(tr("已识别并填入 OpenVPN (.ovpn) 配置"), tone: .success)
            return
        }

        // 0b. ExtraCore share links (`tuic://`, `anytls://`, `ssh://`, `shadowtls://`)
        let lowerRaw = raw.lowercased()
        if lowerRaw.hasPrefix("tuic://") || lowerRaw.hasPrefix("anytls://") || lowerRaw.hasPrefix("ssh://") || lowerRaw.hasPrefix("shadowtls://") {
            if let parsedNode = SubscriptionService.parseExtraCoreShareLink(raw) {
                name = parsedNode.name
                jsonText = parsedNode.jsonText
                kind = .outbound
                restoreVisualStateFromCurrentJSON()
                if editorTier == .rawJSON { editorTier = .basic }
                validationMessage = nil
                store.showBanner(tr("已识别扩展协议分享链接并填入表单"), tone: .success)
                return
            }
        }

        // 1. Direct JSON object check (supports Multi-Engine Envelopes, single Outbound JSON, and Full Raw Xray Config JSON!)
        if raw.hasPrefix("{"),
           let rawData = raw.data(using: .utf8),
           let rawObj = (try? JSONSerialization.jsonObject(with: rawData)) as? [String: Any] {
            if MultiEngineEnvelopeParser.detectEngine(from: raw) != .xray {
                jsonText = raw
                kind = .outbound
                restoreVisualStateFromCurrentJSON()
                validationMessage = nil
                store.showBanner(tr("已识别节点配置并填入表单"), tone: .success)
                return
            }
            if rawObj["outbounds"] != nil || rawObj["inbounds"] != nil {
                // Full Xray Raw Config JSON
                if let pretty = try? JSONSerialization.data(
                    withJSONObject: rawObj,
                    options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                ), let prettyStr = String(data: pretty, encoding: .utf8) {
                    kind = .rawFullConfig
                    editorTier = .rawJSON
                    visualSupported = false
                    jsonText = prettyStr
                    validationMessage = nil
                    store.showBanner(tr("已识别并填入完整 Xray JSON 配置"), tone: .success)
                    return
                }
            }
            if let parsedDirect = VisualOutboundDraft.parse(from: raw) {
                suppressVisualSync = true
                kind = .outbound
                engineFamily = .xrayCore
                visualDraft = parsedDirect
                visualSupported = true
                jsonText = parsedDirect.buildJSONString(preservingFrom: raw)
                if let tag = rawObj["tag"] as? String, !tag.isEmpty, tag != "proxy" {
                    name = tag
                }
                suppressVisualSync = false
                validationMessage = nil
                store.showBanner(tr("已将剪贴板参数填入表单，可继续检查和修改"), tone: .success)
                return
            } else if let pretty = try? JSONSerialization.data(
                withJSONObject: rawObj,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            ), let prettyStr = String(data: pretty, encoding: .utf8) {
                jsonText = prettyStr
                visualSupported = false
                editorTier = .rawJSON
                validationMessage = nil
                store.showBanner(tr("已将剪贴板 JSON 填入源码编辑器"), tone: .success)
                return
            }
        }
        // 2. Unified Share Link / WireGuard .conf / Multi-Protocol Parsing via SubscriptionService
        do {
            let importedNodes = try await SubscriptionService.parseImportContent(raw)
            guard let firstNode = importedNodes.first else {
                validationMessage = tr("未能从剪贴板识别出有效的节点格式。")
                return
            }
            if !firstNode.name.isEmpty {
                name = firstNode.name
            }
            jsonText = firstNode.jsonText
            kind = firstNode.kind == .loadBalancer ? .outbound : firstNode.kind
            restoreVisualStateFromCurrentJSON()
            if visualSupported {
                syncActiveVisualModelToJSON()
                if editorTier == .rawJSON { editorTier = .basic }
                validationMessage = nil
                store.showBanner(tr("已识别并填入表单，可继续调整各项参数"), tone: .success)
            } else {
                editorTier = .rawJSON
                validationMessage = nil
            }
        } catch {
            validationMessage = tr("剪贴板不是有效的节点链接，请直接在下方表单手动填写。")
        }
    }

    private func prettifyJSON() {
        guard let data = jsonText.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(
                  withJSONObject: obj,
                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let str = String(data: pretty, encoding: .utf8) else {
            validationMessage = tr("JSON 语法格式有误，请检查括号与引号。")
            return
        }
        validationMessage = nil
        jsonText = str
    }

    private func validateMultiEngineVisualGuidance() -> String? {
        switch engineFamily {
        case .xrayCore:
            return visualDraft.validateUserGuidance()
        case .extraCore:
            if extraSpec.server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return tr("请填写服务器地址（域名或 IP）。")
            }
            switch extraSpec.proto {
            case .tuic:
                if extraSpec.uuid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return tr("请填写 TUIC v5 用户 UUID。")
                }
            case .anytls:
                if extraSpec.password.isEmpty {
                    return tr("请填写 AnyTLS 认证密码。")
                }
            case .ssh:
                if sshUsePrivateKey {
                    if extraSpec.sshPrivateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return tr("请粘贴或填写 SSH PEM 私钥。")
                    }
                } else if extraSpec.password.isEmpty {
                    return tr("请填写 SSH 登录密码，或切换为 PEM 私钥认证。")
                }
            case .shadowtls:
                if extraSpec.innerSSPassword.isEmpty || (extraSpec.shadowTLSVersion > 1 && extraSpec.password.isEmpty) {
                    return tr("请完整填写 ShadowTLS 外层握手密码与内层 Shadowsocks 密码。")
                }
            }
            return nil
        case .enterpriseVPN:
            if enterpriseSubKind == .openVPN {
                if openVPNUseRawText {
                    if openVPNSpec.rawOVPNText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return tr("请导入或粘贴 .ovpn 配置文件内容。")
                    }
                } else {
                    if openVPNSpec.remoteHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return tr("请填写 OpenVPN 服务器地址。")
                    }
                    if openVPNSpec.caCertPEM.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return tr("表单创建 OpenVPN 节点时，请粘贴服务端 CA 根证书 PEM。")
                    }
                }
                return nil
            } else {
                if systemVPNSpec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return tr("请填写 VPN 服务器地址。")
                }
                return nil
            }
        case .torOnion:
            return nil
        }
    }

    private func saveNode() async {
        if isVisualMode && visualSupported {
            if let guidanceError = validateMultiEngineVisualGuidance() {
                HapticsManager.playConnectFailure()
                validationMessage = guidanceError
                return
            }
            if engineFamily == .extraCore && extraSpec.proto == .ssh {
                if !sshUsePrivateKey {
                    extraSpec.sshPrivateKeyPEM = ""
                    extraSpec.sshPrivateKeyPassphrase = ""
                }
            }
            if engineFamily == .enterpriseVPN {
                if enterpriseSubKind == .openVPN {
                    openVPNSpec.useRawOVPNText = openVPNUseRawText
                    if !openVPNUseRawText {
                        openVPNSpec.rawOVPNContent = ""
                    }
                } else if enterpriseSubKind == .appleIKEv2 {
                    if systemVPNSpec.authStyle == .eapUsernamePassword || systemVPNSpec.authStyle == .sharedSecretPSK {
                        systemVPNSpec.pkcs12Base64 = ""
                    }
                } else if enterpriseSubKind == .appleCiscoIPSec {
                    if systemVPNSpec.authStyle != .certificatePKCS12 {
                        systemVPNSpec.authStyle = .sharedSecretPSK
                        systemVPNSpec.pkcs12Base64 = ""
                    }
                }
            }
            syncActiveVisualModelToJSON()
        }

        let resolvedName: String = {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
            if isVisualMode && visualSupported {
                switch engineFamily {
                case .xrayCore:
                    let host = visualDraft.address.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !host.isEmpty {
                        return "\(visualDraft.proto.displayTitle) · \(host)"
                    }
                case .extraCore:
                    let host = extraSpec.server.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !host.isEmpty {
                        return "\(extraSpec.proto.displayName) · \(host)"
                    }
                case .enterpriseVPN:
                    if enterpriseSubKind == .openVPN {
                        let h = openVPNSpec.remoteHost.trimmingCharacters(in: .whitespacesAndNewlines)
                        return h.isEmpty ? tr("OpenVPN 隧道") : "OpenVPN · \(h)"
                    }
                    let h = systemVPNSpec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                    return "\(enterpriseSubKind.badgeLabel) · \(h)"
                case .torOnion:
                    if !torSpec.exitCountryCodes.isEmpty {
                        return trFormat("Tor 洋葱路由 (%@)", torSpec.exitCountryCodes.joined(separator: "/"))
                    }
                    return tr("Tor 洋葱路由 (.onion)")
                }
            }
            return ""
        }()

        isSaving = true
        validationMessage = nil
        defer { isSaving = false }
        do {
            try await store.addOrUpdateManualNode(
                existingID: existingNode?.id,
                name: resolvedName,
                kind: kind,
                jsonText: jsonText,
                groupName: groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "默认分组" : groupName
            )
            dismiss()
        } catch {
            HapticsManager.playConnectFailure()
            validationMessage = error.localizedDescription
        }
    }

    private static func generateRandomBase64Key(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return Data(bytes).base64EncodedString()
    }
}

// MARK: - Bulletproof CPU-Rasterized sRGB QR Code Renderer (Zero Metal GPU / Template-Tint Blackout)

enum SuperRayQRCodeImageRenderer {
    private static let sRGBColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let softwareCIContext = CIContext(options: [
        .useSoftwareRenderer: true,
        .workingColorSpace: sRGBColorSpace,
        .outputColorSpace: sRGBColorSpace,
    ])

    static func makeCrispQRCGImage(from text: String, targetPixelSize: Int = 720) -> CGImage? {
        let utf8 = Data(text.utf8)
        guard !utf8.isEmpty else { return nil }

        // Automatically use "L" (up to 2,953 bytes) for larger multi-node configs, "M" for compact links
        let correction = utf8.count <= 1800 ? "M" : "L"

        let qrFilter = CIFilter.qrCodeGenerator()
        qrFilter.message = utf8
        qrFilter.correctionLevel = correction
        guard let rawCI = qrFilter.outputImage else { return nil }

        let falseColor = CIFilter.falseColor()
        falseColor.inputImage = rawCI
        falseColor.color0 = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
        falseColor.color1 = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let coloredCI = falseColor.outputImage ?? rawCI

        let extent = coloredCI.extent.integral
        guard extent.width > 0, extent.height > 0,
              let baseModuleCG = softwareCIContext.createCGImage(coloredCI, from: extent) else {
            return nil
        }

        let modules = max(1, baseModuleCG.width)
        let scaleFactor = max(4, targetPixelSize / modules)
        let outDim = modules * scaleFactor

        guard let bitmap = CGContext(
            data: nil,
            width: outDim,
            height: outDim,
            bitsPerComponent: 8,
            bytesPerRow: outDim * 4,
            space: sRGBColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return baseModuleCG
        }

        bitmap.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: outDim, height: outDim))
        bitmap.interpolationQuality = .none
        bitmap.draw(baseModuleCG, in: CGRect(x: 0, y: 0, width: outDim, height: outDim))
        return bitmap.makeImage()
    }

    /// Renders a `CGImage` into a SwiftUI `Image` explicitly locked to `.original` (non-template) mode
    /// so UIKit / AppKit buttons, dark mode, or navigation containers can NEVER tint the QR code solid black.
    @ViewBuilder
    static func originalQRView(cgImage: CGImage, displaySize: CGFloat) -> some View {
        #if os(iOS)
        let uiImg = UIImage(cgImage: cgImage).withRenderingMode(.alwaysOriginal)
        Image(uiImage: uiImg)
            .renderingMode(.original)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: displaySize, height: displaySize)
        #elseif os(macOS)
        let nsImg: NSImage = {
            let img = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            img.isTemplate = false
            return img
        }()
        Image(nsImage: nsImg)
            .renderingMode(.original)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: displaySize, height: displaySize)
        #endif
    }
}

// MARK: - Dedicated Node Share & High-Resolution QR Code Export Sheet / Card

struct NodeShareExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let node: ServerNode

    @State private var showingQRShowcaseOverlay = false
    @State private var qrOverlayMode: NodeShareExportCardView.ShareChannelMode = .superRayExclusive

    var body: some View {
        AdaptiveModalSheet(
            title: tr("分享与二维码"),
            cancelTitle: tr("关闭"),
            onCancel: { dismiss() }
        ) {
            CenteredPageScroll {
                NodeShareExportCardView(
                    node: node,
                    showsInlineQRPreview: true,
                    externalMode: $qrOverlayMode,
                    onShowLargeQR: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            showingQRShowcaseOverlay = true
                        }
                    }
                )
            }
        }
        .overlay {
            if showingQRShowcaseOverlay {
                QRCodeLargeShowcaseOverlay(
                    node: node,
                    mode: $qrOverlayMode,
                    onClose: {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                            showingQRShowcaseOverlay = false
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .adaptiveSheetFrame(minWidth: 500, idealWidth: 560, minHeight: 540, idealHeight: 640)
    }
}

struct NodeShareExportCardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum ShareChannelMode: String, Identifiable {
        case superRayExclusive
        case universalStandard

        var id: String { rawValue }
    }

    let node: ServerNode
    var showsInlineQRPreview: Bool = true
    var externalMode: Binding<ShareChannelMode>? = nil
    var onShowLargeQR: (() -> Void)? = nil

    @State private var internalMode: ShareChannelMode = .superRayExclusive
    @State private var isExportingQR = false
    @State private var fallbackLocalOverlay = false

    private var modeBinding: Binding<ShareChannelMode> {
        externalMode ?? $internalMode
    }

    private var mode: ShareChannelMode {
        modeBinding.wrappedValue
    }

    private var cleanUniversalLink: String? {
        guard let link = node.shareLink?.trimmingCharacters(in: .whitespacesAndNewlines),
              !link.isEmpty else {
            return nil
        }
        return link
    }

    private var exclusiveDeepLinkURL: URL? {
        SuperRayShareCodec.makeExclusiveNodeURL(for: node, allNodes: store.nodes)
    }

    fileprivate static func resolveShareString(
        for node: ServerNode,
        allNodes: [ServerNode],
        mode: ShareChannelMode
    ) -> String {
        let cleanUniv = node.shareLink?.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .universalStandard, let u = cleanUniv, !u.isEmpty {
            return u
        }
        if let excl = SuperRayShareCodec.makeExclusiveNodeURL(for: node, allNodes: allNodes)?.absoluteString,
           !excl.isEmpty {
            return excl
        }
        return cleanUniv ?? ""
    }

    private var activeShareString: String {
        Self.resolveShareString(for: node, allNodes: store.nodes, mode: mode)
    }

    private var activeQRCGImage: CGImage? {
        guard !activeShareString.isEmpty else { return nil }
        return SuperRayQRCodeImageRenderer.makeCrispQRCGImage(from: activeShareString, targetPixelSize: 560)
    }

    private func triggerShowLargeQR() {
        HapticsManager.playLightTap()
        if let onShowLargeQR {
            onShowLargeQR()
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                fallbackLocalOverlay = true
            }
        }
    }

    var body: some View {
        SurfaceGroup(
            title: "分享与导出",
            footer: mode == .superRayExclusive
                ? "携带 SuperRay 专属唤醒参数：苹果设备通过隔空投送 (AirDrop)、信息或系统原相机扫码接收后，直接唤醒 SuperRay 自动添加，绝不会乱跳到其他软件。"
                : "通用标准协议链接：适合跨平台导出给非苹果设备或其他第三方客户端扫码识别。",
            contentPadding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        ) {
            VStack(spacing: 14) {
                // 1. Format Switcher: `SuperRay 专属 (防串跳)` vs `通用标准协议`
                if cleanUniversalLink != nil {
                    GlassSegmentedBar(
                        items: [
                            .init(value: ShareChannelMode.superRayExclusive, title: tr("SuperRay 专属 (防串跳)")),
                            .init(value: ShareChannelMode.universalStandard, title: tr("通用标准协议")),
                        ],
                        selection: modeBinding,
                        expandsToFillWidth: true,
                        verticalItemPadding: 6.5,
                        fontSize: 12.5
                    )
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 12, weight: .semibold))
                        Text(tr("SuperRay 专属分享协议 · 苹果设备直达唤醒"))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12))
                    )
                }

                // 2. Crisp Branded QR Code Card Preview (Uses non-Button onTapGesture + .alwaysOriginal so NEVER tinted black!)
                if showsInlineQRPreview {
                    if let qrCG = activeQRCGImage {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                SuperRayMarkShape()
                                    .fill(Color(red: 0.024, green: 0.435, blue: 0.941))
                                    .frame(width: 18, height: 14)
                                Text("SuperRay")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(Color(red: 0.024, green: 0.435, blue: 0.941))
                                if mode == .superRayExclusive {
                                    Text(tr("专属直达"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6.5)
                                        .padding(.vertical, 2)
                                        .background(
                                            Capsule().fill(Color(red: 0.024, green: 0.435, blue: 0.941))
                                        )
                                }
                            }

                            SuperRayQRCodeImageRenderer.originalQRView(cgImage: qrCG, displaySize: 182)
                                .padding(10)
                                .background(Color.white)

                            Text(node.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.black.opacity(0.88))
                                .lineLimit(1)

                            Text(
                                mode == .superRayExclusive
                                    ? tr("iPhone / iPad 系统相机或 SuperRay 扫码直达导入")
                                    : tr("兼容标准 Xray 客户端扫码导入")
                            )
                            .font(.system(size: 11))
                            .foregroundStyle(Color.black.opacity(0.54))
                            .lineLimit(1)
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 18)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.white)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.09), lineWidth: 0.85)
                                )
                                .shadow(
                                    color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06),
                                    radius: 10,
                                    x: 0,
                                    y: 4
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .onTapGesture {
                            triggerShowLargeQR()
                        }
                    } else {
                        qrOversizedFallbackNotice
                    }
                }

                // 3. Preview Link String
                if !activeShareString.isEmpty {
                    Text(activeShareString)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                        )
                }

                // 4. Primary Share & QR Code Display / Save Action Matrix
                #if os(macOS)
                macActionButtons
                #else
                iosActionButtons
                #endif
            }
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $fallbackLocalOverlay) {
            QRCodeLargeShowcaseOverlay(
                node: node,
                mode: modeBinding,
                onClose: { fallbackLocalOverlay = false }
            )
        }
    }

    private var qrOversizedFallbackNotice: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.zipper")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
            Text(tr("当前节点配置体积较大，超出单张二维码容量上限"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
            Text(tr("请使用下方「苹果系统分享」或「专属文件包」直接完整传输"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
        )
    }

    // MARK: - iOS / iPadOS Actions (AirDrop Exclusive Wake-Up + Save QR to Photos + Share QR Image + `.superray` File)

    #if os(iOS)
    private var iosActionButtons: some View {
        VStack(spacing: 10) {
            // Primary Row: Apple System Share (AirDrop / Messages direct wake-up) + Copy Link
            HStack(spacing: 10) {
                Button {
                    shareAppleSystemDirect()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "airplayaudio")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(mode == .superRayExclusive ? tr("苹果系统分享") : tr("系统分享"))
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(SuperRayBrandPalette.themeBlueLight)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    copyActiveShareLink()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(tr("复制链接"))
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                            }
                    )
                }
                .buttonStyle(.plain)
            }

            // Secondary Row: Save QR to Photos + Display Large QR Code + Share `.superray` Package File
            HStack(spacing: 8) {
                Button {
                    Task { await saveQRPosterToIOSPhotos() }
                } label: {
                    iosSecondaryActionTile(
                        title: tr("保存二维码"),
                        icon: "square.and.arrow.down"
                    )
                }
                .buttonStyle(.plain)
                .disabled(isExportingQR)

                Button {
                    triggerShowLargeQR()
                } label: {
                    iosSecondaryActionTile(
                        title: tr("显示二维码图"),
                        icon: "qrcode"
                    )
                }
                .buttonStyle(.plain)

                Button {
                    shareExclusivePackageFileOnIOS()
                } label: {
                    iosSecondaryActionTile(
                        title: tr("专属文件包"),
                        icon: "doc.badge.arrow.up"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func iosSecondaryActionTile(title: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                }
        )
    }

    private func shareAppleSystemDirect() {
        HapticsManager.playLightTap()
        if mode == .superRayExclusive, let deepURL = exclusiveDeepLinkURL {
            // Sharing a native `URL` with `superray://` scheme causes AirDrop on receiving iPhone/iPad/Mac
            // to directly wake up and launch `SuperRay` without jumping to any other proxy app!
            Self.presentIOSActivitySheet(items: [deepURL])
        } else if !activeShareString.isEmpty {
            Self.presentIOSActivitySheet(items: [activeShareString])
        }
    }

    private func saveQRPosterToIOSPhotos() async {
        HapticsManager.playLightTap()
        guard let uiImage = renderHighResQRPosterUIImage() else {
            store.showBanner(tr("生成二维码图片失败"), tone: .error)
            return
        }
        isExportingQR = true
        defer { isExportingQR = false }

        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            store.showBanner(tr("请在系统设置中开启相册保存权限"), tone: .error)
            return
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: uiImage)
            }
            store.showBanner(tr("高清二维码已保存至系统相册"), tone: .success)
        } catch {
            store.showBanner("\(tr("保存二维码失败"))：\(error.localizedDescription)", tone: .error)
        }
    }

    private func shareExclusivePackageFileOnIOS() {
        HapticsManager.playLightTap()
        do {
            let pkgURL = try SuperRayShareCodec.writeTemporaryPackageFile(
                for: [node],
                allNodes: store.nodes,
                filenameStem: sanitizedFilenameStem
            )
            Self.presentIOSActivitySheet(items: [pkgURL])
        } catch {
            store.showBanner("\(tr("生成专属分享包失败"))：\(error.localizedDescription)", tone: .error)
        }
    }

    private static func presentIOSActivitySheet(items: [Any]) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let rootVC = scene.windows.first(where: \.isKeyWindow)?.rootViewController
            ?? scene.windows.first?.rootViewController else {
            return
        }
        var topVC = rootVC
        while let presented = topVC.presentedViewController {
            topVC = presented
        }
        let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = activityVC.popoverPresentationController {
            pop.sourceView = topVC.view
            pop.sourceRect = CGRect(
                x: topVC.view.bounds.midX,
                y: topVC.view.bounds.midY,
                width: 1,
                height: 1
            )
            pop.permittedArrowDirections = []
        }
        topVC.present(activityVC, animated: true)
    }

    private func renderHighResQRPosterUIImage() -> UIImage? {
        return Self.renderHighResPosterUIImage(
            node: node,
            shareString: activeShareString,
            isExclusiveMode: mode == .superRayExclusive
        )
    }

    fileprivate static func renderHighResPosterUIImage(
        node: ServerNode,
        shareString: String,
        isExclusiveMode: Bool
    ) -> UIImage? {
        guard let qrCG = SuperRayQRCodeImageRenderer.makeCrispQRCGImage(from: shareString, targetPixelSize: 800) else {
            return nil
        }
        let poster = ExportableQRPosterView(
            nodeName: node.name,
            nodeSubtitle: node.conciseMetadata,
            qrCGImage: qrCG,
            isExclusiveMode: isExclusiveMode
        )
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 3.0
        renderer.isOpaque = true
        return renderer.uiImage
    }
    #endif

    // MARK: - macOS Actions (AirDrop Exclusive Wake-Up + Export PNG + Copy QR Image + Export `.superray` File)

    #if os(macOS)
    private var macActionButtons: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                MacNativeSystemShareButton(
                    title: mode == .superRayExclusive ? tr("苹果系统分享 (直达)") : tr("系统分享"),
                    itemsProvider: {
                        if mode == .superRayExclusive, let deepURL = exclusiveDeepLinkURL {
                            return [deepURL]
                        }
                        return activeShareString.isEmpty ? [] : [activeShareString]
                    }
                )

                Button {
                    copyActiveShareLink()
                } label: {
                    Label(tr("复制链接"), systemImage: "doc.on.doc")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 35)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.subtleFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                }
                        )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Button {
                    exportQRPosterPNGOnMac()
                } label: {
                    macSecondaryButtonLabel(title: tr("保存二维码"), icon: "square.and.arrow.down")
                }
                .buttonStyle(.plain)

                Button {
                    triggerShowLargeQR()
                } label: {
                    macSecondaryButtonLabel(title: tr("显示二维码图"), icon: "qrcode")
                }
                .buttonStyle(.plain)

                Button {
                    exportSuperRayPackageOnMac()
                } label: {
                    macSecondaryButtonLabel(title: tr("专属文件包"), icon: "doc.badge.arrow.up")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func macSecondaryButtonLabel(title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 33)
        .background(
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                }
        )
    }

    private func renderHighResQRPosterPNGDataOnMac() -> (NSImage, Data)? {
        return Self.renderHighResPosterPNGOnMac(
            node: node,
            shareString: activeShareString,
            isExclusiveMode: mode == .superRayExclusive
        )
    }

    fileprivate static func renderHighResPosterPNGOnMac(
        node: ServerNode,
        shareString: String,
        isExclusiveMode: Bool
    ) -> (NSImage, Data)? {
        guard let qrCG = SuperRayQRCodeImageRenderer.makeCrispQRCGImage(from: shareString, targetPixelSize: 800) else {
            return nil
        }
        let poster = ExportableQRPosterView(
            nodeName: node.name,
            nodeSubtitle: node.conciseMetadata,
            qrCGImage: qrCG,
            isExclusiveMode: isExclusiveMode
        )
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 3.0
        renderer.isOpaque = true
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }
        return (nsImage, pngData)
    }

    private func exportQRPosterPNGOnMac() {
        guard let (_, pngData) = renderHighResQRPosterPNGDataOnMac() else {
            store.showBanner(tr("生成二维码图片失败"), tone: .error)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(sanitizedFilenameStem)-二维码.png"
        panel.title = tr("导出二维码图片")
        if panel.runModal() == .OK, let destURL = panel.url {
            do {
                try pngData.write(to: destURL, options: .atomic)
                store.showBanner(tr("高清二维码图片已导出"), tone: .success)
            } catch {
                store.showBanner("\(tr("导出失败"))：\(error.localizedDescription)", tone: .error)
            }
        }
    }

    private func exportSuperRayPackageOnMac() {
        do {
            let pkgData = try SuperRayShareCodec.makePackageData(
                for: [node],
                allNodes: store.nodes,
                title: node.name
            )
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.superRayPackage]
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = "\(sanitizedFilenameStem).superray"
            panel.title = tr("导出 SuperRay 专属分享文件")
            if panel.runModal() == .OK, let destURL = panel.url {
                try pkgData.write(to: destURL, options: .atomic)
                store.showBanner(tr("SuperRay 专属分享文件已导出"), tone: .success)
            }
        } catch {
            store.showBanner("\(tr("导出失败"))：\(error.localizedDescription)", tone: .error)
        }
    }
    #endif

    // MARK: - Shared Helpers

    private var sanitizedFilenameStem: String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = node.name
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "SuperRay-Node" : "SuperRay-\(String(cleaned.prefix(36)))"
    }

    private func copyActiveShareLink() {
        HapticsManager.playLightTap()
        guard !activeShareString.isEmpty else { return }
        PlatformClipboard.setString(activeShareString)
        store.showBanner(
            mode == .superRayExclusive
                ? tr("已复制 SuperRay 专属分享链接")
                : tr("已复制通用协议分享链接"),
            tone: .success
        )
    }
}

// MARK: - Glitch-Free Root-Level QR Code Poster Showcase Overlay (`显示二维码图`)

struct QRCodeLargeShowcaseOverlay: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    let node: ServerNode
    @Binding var mode: NodeShareExportCardView.ShareChannelMode
    let onClose: () -> Void

    @State private var isSavingImage = false
    #if os(iOS)
    @State private var previousBrightness: CGFloat?
    #endif

    private var hasUniversalLink: Bool {
        guard let link = node.shareLink?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return !link.isEmpty
    }

    private var activeShareString: String {
        NodeShareExportCardView.resolveShareString(for: node, allNodes: store.nodes, mode: mode)
    }

    private var qrCGImage: CGImage? {
        SuperRayQRCodeImageRenderer.makeCrispQRCGImage(from: activeShareString, targetPixelSize: 780)
    }

    var body: some View {
        ZStack {
            // Frosted dimmed backdrop (tap outside to close)
            Color.black.opacity(colorScheme == .dark ? 0.72 : 0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }

            GeometryReader { geo in
                ScrollView(.vertical, showsIndicators: false) {
                    qrShowcaseFloatingCard
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
            }
        }
        #if os(iOS)
        .onAppear {
            if let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen {
                let current = screen.brightness
                if current < 0.90 {
                    previousBrightness = current
                    screen.brightness = 0.92
                }
            }
        }
        .onDisappear {
            if let prev = previousBrightness,
               let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen {
                screen.brightness = prev
                previousBrightness = nil
            }
        }
        #endif
    }

    private var qrShowcaseFloatingCard: some View {
        VStack(spacing: 16) {
                // Top Bar inside floating showcase card
                HStack(spacing: 12) {
                    Text(tr("二维码图"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Button {
                        HapticsManager.playLightTap()
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        Circle().strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("关闭"))
                }

                if hasUniversalLink {
                    GlassSegmentedBar(
                        items: [
                            .init(value: NodeShareExportCardView.ShareChannelMode.superRayExclusive, title: tr("SuperRay 专属 (防串跳)")),
                            .init(value: NodeShareExportCardView.ShareChannelMode.universalStandard, title: tr("通用标准协议")),
                        ],
                        selection: $mode,
                        expandsToFillWidth: true,
                        verticalItemPadding: 6.5,
                        fontSize: 12.5
                    )
                }

                if let qrCG = qrCGImage {
                    ExportableQRPosterView(
                        nodeName: node.name,
                        nodeSubtitle: node.conciseMetadata,
                        qrCGImage: qrCG,
                        isExclusiveMode: mode == .superRayExclusive
                    )
                    .environment(\.colorScheme, .light)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.09), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 5)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.zipper")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        Text(tr("当前节点配置体积较大，超出单张二维码容量上限"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                        Text(tr("请返回使用「苹果系统分享」或「专属文件包」直接发送"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                    .frame(maxWidth: 340)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                    )
                }

                if qrCGImage != nil {
                    Button {
                        Task { await saveCurrentQRPoster() }
                    } label: {
                        Label(tr("保存二维码"), systemImage: "square.and.arrow.down")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: 240)
                            .frame(height: 40)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(SuperRayBrandPalette.themeBlueLight)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isSavingImage)
                }
            }
            .padding(20)
            .frame(maxWidth: 404)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.9)
                    )
                    .shadow(color: Color.black.opacity(0.38), radius: 28, x: 0, y: 12)
            )
            .padding(.horizontal, 20)
    }

    @MainActor
    private func saveCurrentQRPoster() async {
        HapticsManager.playLightTap()
        isSavingImage = true
        defer { isSavingImage = false }

        #if os(iOS)
        guard let uiImage = NodeShareExportCardView.renderHighResPosterUIImage(
            node: node,
            shareString: activeShareString,
            isExclusiveMode: mode == .superRayExclusive
        ) else {
            store.showBanner(tr("生成二维码图片失败"), tone: .error)
            return
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            store.showBanner(tr("请在系统设置中开启相册保存权限"), tone: .error)
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: uiImage)
            }
            store.showBanner(tr("高清二维码已保存至系统相册"), tone: .success)
        } catch {
            store.showBanner("\(tr("保存二维码失败"))：\(error.localizedDescription)", tone: .error)
        }
        #elseif os(macOS)
        guard let (_, pngData) = NodeShareExportCardView.renderHighResPosterPNGOnMac(
            node: node,
            shareString: activeShareString,
            isExclusiveMode: mode == .superRayExclusive
        ) else {
            store.showBanner(tr("生成二维码图片失败"), tone: .error)
            return
        }
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleanName = node.name.components(separatedBy: invalid).joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = cleanName.isEmpty ? "SuperRay-Node" : "SuperRay-\(String(cleanName.prefix(36)))"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(stem)-二维码.png"
        panel.title = tr("导出二维码图片")
        if panel.runModal() == .OK, let destURL = panel.url {
            do {
                try pngData.write(to: destURL, options: .atomic)
                store.showBanner(tr("高清二维码图片已导出"), tone: .success)
            } catch {
                store.showBanner("\(tr("导出失败"))：\(error.localizedDescription)", tone: .error)
            }
        }
        #endif
    }
}

// MARK: - High-Resolution Exportable Branded QR Poster Card (Rendered at 3x Retina Scale -> 1080px PNG)

private struct ExportableQRPosterView: View {
    let nodeName: String
    let nodeSubtitle: String
    let qrCGImage: CGImage
    let isExclusiveMode: Bool

    private let brandBlue = Color(red: 0.024, green: 0.435, blue: 0.941)

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                SuperRayMarkShape()
                    .fill(brandBlue)
                    .frame(width: 24, height: 18.5)

                Text("SuperRay")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(brandBlue)

                if isExclusiveMode {
                    Text(tr("专属直达"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(brandBlue))
                }
            }
            .padding(.top, 6)

            SuperRayQRCodeImageRenderer.originalQRView(cgImage: qrCGImage, displaySize: 236)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                        )
                )

            VStack(spacing: 5) {
                Text(nodeName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.90))
                    .lineLimit(1)
                    .padding(.horizontal, 12)

                Text(nodeSubtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.black.opacity(0.54))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
            }

            Text(
                isExclusiveMode
                    ? tr("苹果设备使用系统相机或 SuperRay 扫码直达导入")
                    : tr("使用 SuperRay 或兼容 Xray 客户端扫码导入")
            )
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(brandBlue)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(brandBlue.opacity(0.10))
            )
            .padding(.bottom, 4)
        }
        .padding(24)
        .frame(width: 360)
        .background(Color.white)
    }
}

#if os(macOS)
private struct MacNativeSystemShareButton: View {
    let title: String
    let itemsProvider: () -> [Any]

    var body: some View {
        Button {
            let items = itemsProvider()
            guard !items.isEmpty,
                  let window = NSApplication.shared.keyWindow ?? NSApplication.shared.mainWindow,
                  let contentView = window.contentView else {
                return
            }
            let picker = NSSharingServicePicker(items: items)
            let anchorRect = CGRect(
                x: contentView.bounds.midX - 40,
                y: contentView.bounds.midY,
                width: 80,
                height: 24
            )
            picker.show(relativeTo: anchorRect, of: contentView, preferredEdge: .minY)
        } label: {
            Label(title, systemImage: "square.and.arrow.up")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 35)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(SuperRayBrandPalette.themeBlueLight)
                )
        }
        .buttonStyle(.plain)
    }
}
#endif
