import Combine
import Darwin
import Foundation
import NetworkExtension
import Security
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

// MARK: - Keychain Persistent Reference Vault for Apple NEVPNProtocolIKEv2 & NEVPNProtocolIPSec

public enum IPSecKeychainVault {
    private static let serviceName = "com.superray.app.ipsec.vault"

    public static func storePersistentSecret(accountKey: String, secret: String) -> Data? {
        guard !secret.isEmpty, let secretData = secret.data(using: .utf8) else {
            return nil
        }

        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountKey,
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountKey,
            kSecValueData as String: secretData,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecReturnPersistentRef as String: true,
        ]

        var result: CFTypeRef?
        let status = SecItemAdd(addQuery as CFDictionary, &result)
        if status == errSecSuccess, let refData = result as? Data {
            return refData
        }

        // Fallback lookup if already present
        let fetchQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountKey,
            kSecReturnPersistentRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var fetched: CFTypeRef?
        if SecItemCopyMatching(fetchQuery as CFDictionary, &fetched) == errSecSuccess,
           let refData = fetched as? Data {
            return refData
        }
        return nil
    }
}

// MARK: - Apple XNU Kernel Native IKEv2 / Cisco IPsec & System L2TP Provisioning Service

@MainActor
public final class SystemIPSecVPNService {
    public static let shared = SystemIPSecVPNService()

    public var onStatusChange: ((SuperRayConnectionStatus, Date?, String?) -> Void)?

    private let vpnManager = NEVPNManager.shared()
    private var statusCancellable: AnyCancellable?
    private var isManagingActiveSession = false
    private var l2tpHTTPServerFD: Int32 = -1

    private init() {
        #if !targetEnvironment(simulator)
        statusCancellable = NotificationCenter.default
            .publisher(for: .NEVPNStatusDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self, self.isManagingActiveSession else { return }
                if let conn = notification.object as? NEVPNConnection,
                   conn !== self.vpnManager.connection {
                    return
                }
                self.broadcastCurrentStatus()
            }
        #endif
    }

    public var isCurrentlyActive: Bool {
        guard isManagingActiveSession else { return false }
        let st = vpnManager.connection.status
        return st == .connected || st == .connecting || st == .reasserting
    }

    public func startNativeIPSec(nodeName: String, nodeID: UUID, spec: NativeSystemVPNNodeSpec) async throws {
        let cleanServer = spec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanServer.isEmpty else {
            throw NSError(
                domain: "SystemIPSecVPN",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: tr("请先填写有效的 VPN 服务器域名或 IP 地址。")]
            )
        }

        #if targetEnvironment(simulator)
        throw NSError(
            domain: "SystemIPSecVPN",
            code: -2,
            userInfo: [NSLocalizedDescriptionKey: tr("iOS 模拟器不支持系统内核级 IKEv2 / IPsec 网卡，请在 iPhone / iPad 真机或 Mac 上连接。")]
        )
        #else
        try await vpnManager.loadFromPreferences()

        let vpnProto: NEVPNProtocol
        switch spec.superrayEngine {
        case .appleIKEv2:
            let ike = NEVPNProtocolIKEv2()
            ike.serverAddress = cleanServer
            let cleanRemoteID = spec.remoteIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            ike.remoteIdentifier = cleanRemoteID.isEmpty ? cleanServer : cleanRemoteID
            let cleanLocalID = spec.localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanLocalID.isEmpty {
                ike.localIdentifier = cleanLocalID
            }
            ike.enablePFS = spec.enablePFS
            ike.disableMOBIKE = !spec.enableMOBIKE
            ike.deadPeerDetectionRate = .medium

            if !spec.ikeEncryption.isEmpty && spec.ikeEncryption.caseInsensitiveCompare("Auto") != .orderedSame {
                applyIKEv2CryptoSuite(spec.ikeEncryption, to: ike.ikeSecurityAssociationParameters, isChildSA: false)
                applyIKEv2CryptoSuite(spec.ikeEncryption, to: ike.childSecurityAssociationParameters, isChildSA: true)
            }

            switch spec.authStyle {
            case .eapUsernamePassword:
                ike.useExtendedAuthentication = true
                ike.username = spec.username.trimmingCharacters(in: .whitespacesAndNewlines)
                ike.passwordReference = IPSecKeychainVault.storePersistentSecret(
                    accountKey: "ikev2-pwd-\(nodeID.uuidString)",
                    secret: spec.password
                )
                if !spec.sharedSecret.isEmpty {
                    ike.authenticationMethod = .sharedSecret
                    ike.sharedSecretReference = IPSecKeychainVault.storePersistentSecret(
                        accountKey: "ikev2-psk-\(nodeID.uuidString)",
                        secret: spec.sharedSecret
                    )
                } else {
                    ike.authenticationMethod = .none
                }

            case .sharedSecretPSK:
                ike.useExtendedAuthentication = false
                ike.authenticationMethod = .sharedSecret
                ike.sharedSecretReference = IPSecKeychainVault.storePersistentSecret(
                    accountKey: "ikev2-psk-\(nodeID.uuidString)",
                    secret: spec.sharedSecret
                )

            case .certificatePKCS12:
                ike.useExtendedAuthentication = false
                ike.authenticationMethod = .certificate
                if let p12Data = Data(base64Encoded: spec.pkcs12Base64.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    ike.identityData = p12Data
                    ike.identityDataPassword = spec.pkcs12Passphrase
                }
            }
            vpnProto = ike

        case .appleCiscoIPSec:
            let ipsec = NEVPNProtocolIPSec()
            ipsec.serverAddress = cleanServer
            ipsec.useExtendedAuthentication = true
            ipsec.username = spec.username.trimmingCharacters(in: .whitespacesAndNewlines)
            ipsec.passwordReference = IPSecKeychainVault.storePersistentSecret(
                accountKey: "cisco-pwd-\(nodeID.uuidString)",
                secret: spec.password
            )
            let groupName = spec.localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            if !groupName.isEmpty {
                ipsec.localIdentifier = groupName
            }
            let remoteID = spec.remoteIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            if !remoteID.isEmpty {
                ipsec.remoteIdentifier = remoteID
            }

            if spec.authStyle == .certificatePKCS12,
               let p12Data = Data(base64Encoded: spec.pkcs12Base64.trimmingCharacters(in: .whitespacesAndNewlines)) {
                ipsec.authenticationMethod = .certificate
                ipsec.identityData = p12Data
                ipsec.identityDataPassword = spec.pkcs12Passphrase
            } else {
                ipsec.authenticationMethod = .sharedSecret
                ipsec.sharedSecretReference = IPSecKeychainVault.storePersistentSecret(
                    accountKey: "cisco-psk-\(nodeID.uuidString)",
                    secret: spec.sharedSecret
                )
            }
            vpnProto = ipsec

        default:
            throw NSError(
                domain: "SystemIPSecVPN",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: tr("不支持的系统 IPsec 协议类型。")]
            )
        }

        vpnProto.disconnectOnSleep = false
        if #available(iOS 14.2, macOS 11.0, *) {
            if !spec.sendAllTraffic {
                vpnProto.includeAllNetworks = false
            } else {
                vpnProto.excludeLocalNetworks = true
            }
        }
        vpnManager.protocolConfiguration = vpnProto
        vpnManager.localizedDescription = "SuperRay · \(nodeName)"
        vpnManager.isEnabled = true

        try await vpnManager.saveToPreferences()
        try await vpnManager.loadFromPreferences()

        isManagingActiveSession = true
        onStatusChange?(.connecting, nil, nil)
        try vpnManager.connection.startVPNTunnel()
        broadcastCurrentStatus()
        #endif
    }

    public func stopNativeIPSec() {
        guard isManagingActiveSession else { return }
        vpnManager.connection.stopVPNTunnel()
        isManagingActiveSession = false
        onStatusChange?(.disconnected, nil, nil)
    }

    private func applyIKEv2CryptoSuite(
        _ suite: String,
        to params: NEVPNIKEv2SecurityAssociationParameters,
        isChildSA: Bool
    ) {
        switch suite {
        case "ChaCha20Poly1305":
            params.encryptionAlgorithm = .algorithmChaCha20Poly1305
            params.integrityAlgorithm = .SHA256
            params.diffieHellmanGroup = .group14
        case "AES-128-GCM":
            params.encryptionAlgorithm = .algorithmAES128GCM
            params.integrityAlgorithm = .SHA256
            params.diffieHellmanGroup = .group14
        case "AES-256":
            params.encryptionAlgorithm = .algorithmAES256
            params.integrityAlgorithm = .SHA256
            params.diffieHellmanGroup = .group14
        case "AES-256-ECP256":
            params.encryptionAlgorithm = .algorithmAES256GCM
            params.integrityAlgorithm = .SHA256
            params.diffieHellmanGroup = .group19
        case "AES-256-GCM-ECP384":
            params.encryptionAlgorithm = .algorithmAES256GCM
            params.integrityAlgorithm = .SHA384
            params.diffieHellmanGroup = .group20
        default:
            // Standard RFC 7296 / StrongSwan / Windows RRAS / RouterOS compatible AES-256-GCM + PRF-SHA256 + MODP-2048
            params.encryptionAlgorithm = .algorithmAES256GCM
            params.integrityAlgorithm = .SHA256
            params.diffieHellmanGroup = .group14
        }
        params.lifetimeMinutes = isChildSA ? 480 : 1440
    }

    private func broadcastCurrentStatus() {
        let conn = vpnManager.connection
        switch conn.status {
        case .connected:
            onStatusChange?(.connected, conn.connectedDate ?? Date(), nil)
        case .connecting, .reasserting:
            onStatusChange?(.connecting, nil, nil)
        case .disconnecting:
            onStatusChange?(.disconnecting, nil, nil)
        case .disconnected, .invalid:
            let wasManaging = isManagingActiveSession
            isManagingActiveSession = false
            if wasManaging {
                Task { @MainActor [weak self] in
                    let errText: String? = await withCheckedContinuation { continuation in
                        conn.fetchLastDisconnectError { err in
                            continuation.resume(returning: err?.localizedDescription)
                        }
                    }
                    self?.onStatusChange?(.disconnected, nil, errText)
                }
            } else {
                onStatusChange?(.disconnected, nil, nil)
            }
        @unknown default:
            onStatusChange?(.disconnected, nil, nil)
        }
    }

    // MARK: - Standards-Compliant Apple L2TP over IPsec `.mobileconfig` Generator & One-Click Installer

    public static func makeL2TPMobileConfigData(
        profileDisplayName: String,
        nodeID: UUID,
        spec: NativeSystemVPNNodeSpec
    ) throws -> Data {
        let cleanServer = spec.serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanServer.isEmpty else {
            throw NSError(
                domain: "SuperRayL2TP",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: tr("请先填写 L2TP 服务器地址。")]
            )
        }

        let cleanName = profileDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "SuperRay L2TP (\(cleanServer))"
            : profileDisplayName

        var pppDict: [String: Any] = [
            "CommRemoteAddress": cleanServer,
            "AuthName": spec.username.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        if !spec.password.isEmpty {
            pppDict["AuthPassword"] = spec.password
        }

        var ipsecDict: [String: Any] = [:]
        if let pskData = spec.sharedSecret.data(using: .utf8), !pskData.isEmpty {
            ipsecDict["AuthenticationMethod"] = "SharedSecret"
            ipsecDict["SharedSecret"] = pskData
        }

        var vpnPayload: [String: Any] = [
            "PayloadDisplayName": cleanName,
            "PayloadIdentifier": "com.superray.app.l2tp.payload.\(nodeID.uuidString.lowercased())",
            "PayloadType": "com.apple.vpn.managed",
            "PayloadUUID": nodeID.uuidString.uppercased(),
            "PayloadVersion": 1,
            "UserDefinedName": "SuperRay · \(cleanName)",
            "VPNType": "L2TP",
            "PPP": pppDict,
            "IPv4": [
                "OverridePrimary": spec.sendAllTraffic ? 1 : 0,
            ],
        ]
        if !ipsecDict.isEmpty {
            vpnPayload["IPSec"] = ipsecDict
        }

        let rootProfile: [String: Any] = [
            "PayloadContent": [vpnPayload],
            "PayloadDescription": tr("由 SuperRay 生成的标准 L2TP over IPsec 系统 VPN 配置描述文件"),
            "PayloadDisplayName": "SuperRay · \(cleanName)",
            "PayloadIdentifier": "com.superray.app.l2tp.profile.\(nodeID.uuidString.lowercased())",
            "PayloadOrganization": "SuperRay",
            "PayloadRemovalDisallowed": false,
            "PayloadType": "Configuration",
            "PayloadUUID": UUID().uuidString.uppercased(),
            "PayloadVersion": 1,
        ]

        return try PropertyListSerialization.data(
            fromPropertyList: rootProfile,
            format: .xml,
            options: 0
        )
    }

    public func installOrLaunchL2TPProfile(
        nodeName: String,
        nodeID: UUID,
        spec: NativeSystemVPNNodeSpec
    ) throws -> URL {
        let profileData = try Self.makeL2TPMobileConfigData(
            profileDisplayName: nodeName,
            nodeID: nodeID,
            spec: spec
        )

        let safeName = nodeName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fileName = (safeName.isEmpty ? "SuperRay-L2TP" : safeName) + ".mobileconfig"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try profileData.write(to: tempURL, options: .atomic)

        #if os(macOS)
        NSWorkspace.shared.open(tempURL)
        if let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Profiles-Settings.extension") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NSWorkspace.shared.open(settingsURL)
            }
        }
        #elseif os(iOS)
        // Serve `application/x-apple-aspen-config` over an ephemeral localhost HTTP responder for 60s
        // so Safari opens Apple's official native iOS / iPadOS VPN Configuration Profile install prompt!
        if let localURL = startEphemeralMobileConfigHTTPServer(profileData: profileData, fileName: fileName) {
            UIApplication.shared.open(localURL)
        }
        #endif

        return tempURL
    }

    #if os(iOS)
    private func startEphemeralMobileConfigHTTPServer(profileData: Data, fileName: String) -> URL? {
        if l2tpHTTPServerFD >= 0 {
            Darwin.shutdown(l2tpHTTPServerFD, SHUT_RDWR)
            l2tpHTTPServerFD = -1
        }

        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return nil }

        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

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
        guard bound == 0, Darwin.listen(fd, 8) == 0 else {
            Darwin.close(fd)
            return nil
        }

        var assignedAddr = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let gotName = withUnsafeMutablePointer(to: &assignedAddr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.getsockname(fd, sockPtr, &len)
            }
        }
        guard gotName == 0 else {
            Darwin.close(fd)
            return nil
        }

        let port = Int(UInt16(bigEndian: assignedAddr.sin_port))
        l2tpHTTPServerFD = fd

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let deadline = Date().addingTimeInterval(60)
            while Date() < deadline {
                var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                let prc = Darwin.poll(&pfd, 1, 2000)
                if prc < 0 { break }
                if prc == 0 { continue }

                var cAddr = sockaddr_in()
                var cLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let clientFD = withUnsafeMutablePointer(to: &cAddr) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                        Darwin.accept(fd, sockPtr, &cLen)
                    }
                }
                guard clientFD >= 0 else { break }

                var reqBuf = [UInt8](repeating: 0, count: 2048)
                _ = reqBuf.withUnsafeMutableBytes { raw in
                    Darwin.recv(clientFD, raw.baseAddress, raw.count, 0)
                }

                let header = [
                    "HTTP/1.1 200 OK",
                    "Content-Type: application/x-apple-aspen-config",
                    "Content-Disposition: attachment; filename=\"SuperRay-L2TP.mobileconfig\"",
                    "Content-Length: \(profileData.count)",
                    "Connection: close",
                    "",
                    "",
                ].joined(separator: "\r\n")

                var response = Data(header.utf8)
                response.append(profileData)
                _ = response.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        _ = Darwin.send(clientFD, base, response.count, 0)
                    }
                }
                Darwin.shutdown(clientFD, SHUT_RDWR)
                Darwin.close(clientFD)
            }
            Darwin.close(fd)
            Task { @MainActor [weak self] in
                if self?.l2tpHTTPServerFD == fd {
                    self?.l2tpHTTPServerFD = -1
                }
            }
        }

        return URL(string: "http://127.0.0.1:\(port)/SuperRay-L2TP.mobileconfig")
    }
    #endif
}
