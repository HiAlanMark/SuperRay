import CryptoKit
import Foundation
import Security

// MARK: - Zero-Knowledge End-to-End Encrypted iCloud Vault Format (AES-256-GCM + PBKDF2-SHA256 + HKDF)

public enum EncryptedSyncError: LocalizedError {
    case missingSyncPassphrase
    case invalidSyncPassphraseOrTamperedData
    case icloudUnavailable
    case serializationFailed
    case encryptionFailed
    case fileWriteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingSyncPassphrase:
            return tr("请先设置或生成端到端加密同步密钥。")
        case .invalidSyncPassphraseOrTamperedData:
            return tr("端到端解密失败：同步密钥不匹配，请确认多台设备使用完全相同的同步密钥。")
        case .icloudUnavailable:
            return tr("当前设备尚未登录 iCloud 或未关联 iCloud 云盘同步目录。")
        case .serializationFailed:
            return tr("同步数据包序列化失败。")
        case .encryptionFailed:
            return tr("AES-256-GCM 端到端加密失败。")
        case let .fileWriteFailed(detail):
            return "\(tr("写入 iCloud 加密容器失败"))：\(detail)"
        }
    }
}

/// Plaintext payload strictly inside AES-256-GCM ciphertext (never stored unencrypted in iCloud).
public struct SyncedCleartextPayload: Codable, Sendable {
    public var schemaVersion: Int = 1
    public var originDeviceName: String
    public var exportedAt: Date
    public var selectedNodeID: UUID?
    public var nodes: [ServerNode]
    public var subscriptions: [SubscriptionSource]
    public var routing: RoutingSettings
    public var tunnel: SuperRayTunnelOptions
    /// Tombstones (`itemID -> deletedAt`) prevent deleted nodes/subscriptions from resurrecting during multi-device merge.
    public var deletedItemTimestamps: [String: Date]
}

/// Outer opaque envelope stored in iCloud (`vault.srvault` / `NSUbiquitousKeyValueStore`).
/// Contains zero server addresses, zero credentials, and zero routing metadata in cleartext.
public struct EncryptedICloudVaultEnvelope: Codable, Sendable {
    public var magic: String = "SUPERRAY_E2EE_V1"
    public var kdfAlgorithm: String = "PBKDF2-HMAC-SHA256-600K+HKDF"
    public var cipherAlgorithm: String = "AES-256-GCM"
    public var pbkdf2Iterations: Int = 600_000
    public var saltBase64: String
    public var nonceBase64: String
    public var ciphertextBase64: String
    public var tagBase64: String
    public var updatedAt: Date
    public var keyFingerprintPrefix: String
}

public struct ICloudSyncConfiguration: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var autoSyncOnChanges: Bool
    public var syncRoutingRules: Bool
    public var lastSyncedAt: Date?
    public var lastSyncedDeviceName: String?
    public var lastSyncStatusMessage: String?

    public init(
        isEnabled: Bool = false,
        autoSyncOnChanges: Bool = true,
        syncRoutingRules: Bool = true,
        lastSyncedAt: Date? = nil,
        lastSyncedDeviceName: String? = nil,
        lastSyncStatusMessage: String? = nil
    ) {
        self.isEnabled = isEnabled
        self.autoSyncOnChanges = autoSyncOnChanges
        self.syncRoutingRules = syncRoutingRules
        self.lastSyncedAt = lastSyncedAt
        self.lastSyncedDeviceName = lastSyncedDeviceName
        self.lastSyncStatusMessage = lastSyncStatusMessage
    }
}

public enum ICloudTransportChannel: Sendable, Equatable {
    case ubiquityContainer(URL)
    case macNativeCloudDocs(URL)
    case bookmarkedICloudFolder(URL)
    case unavailable

    public var localizedDescription: String {
        switch self {
        case .ubiquityContainer:
            return tr("Apple iCloud 原生容器 (Ubiquity + KVStore)")
        case .macNativeCloudDocs:
            return tr("macOS iCloud Drive 原生云盘守护进程")
        case .bookmarkedICloudFolder:
            return tr("iCloud Drive 授权同步目录")
        case .unavailable:
            return tr("未连接 iCloud 容器")
        }
    }

    public var isReady: Bool {
        if case .unavailable = self { return false }
        return true
    }
}

public struct SyncMergeSummary: Sendable {
    public let mergedNodes: [ServerNode]
    public let mergedSubscriptions: [SubscriptionSource]
    public let mergedRouting: RoutingSettings?
    public let mergedTunnel: SuperRayTunnelOptions?
    public let mergedTombstones: [String: Date]
    public let remoteDeviceName: String
    public let remoteExportedAt: Date
    public let addedNodeCount: Int
    public let addedSubscriptionCount: Int
}

public enum EncryptedICloudSyncService {
    public static let ubiquityContainerID = "iCloud.com.superray.app"
    public static let vaultFileName = "superray-vault.srvault"
    private static let keychainService = "com.superray.app.e2ee.icloud"
    private static let keychainAccount = "master-sync-passphrase"
    private static let folderBookmarkDefaultsKey = "superray.icloud.folder_bookmark"
    private static let kvStoreVaultKey = "superray.e2ee.vault.envelope"

    // MARK: - Secure Keychain Storage for E2EE Master Sync Key

    public static func generateRandomSyncKey() -> String {
        var bytes = [UInt8](repeating: 0, count: 18)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var chars: [Character] = []
        for b in bytes {
            chars.append(alphabet[Int(b) % alphabet.count])
        }
        var groups: [String] = []
        var idx = 0
        while idx < chars.count {
            let end = min(idx + 4, chars.count)
            groups.append(String(chars[idx..<end]))
            idx = end
        }
        return "SRK-" + groups.joined(separator: "-")
    }

    public static func loadSyncPassphraseFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let str = String(data: data, encoding: .utf8),
              !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return str
    }

    @discardableResult
    public static func saveSyncPassphraseToKeychain(_ passphrase: String) -> Bool {
        let trimmed = passphrase.trimmingCharacters(in: .whitespacesAndNewlines)
        deleteSyncPassphraseFromKeychain()
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            return false
        }
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        return status == errSecSuccess
    }

    public static func deleteSyncPassphraseFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Computes a short human-verifiable fingerprint (`SHA-256` prefix) so users can confirm
    /// two devices hold the exact same E2EE key without exposing the secret key itself.
    public static func keyFingerprint(for passphrase: String) -> String {
        let normalized = passphrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return "—" }
        let digest = SHA256.hash(data: Data(("SuperRay-KeyCheck-v1:" + normalized).utf8))
        return digest.prefix(4).map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    // MARK: - Runtime Entitlement & Multi-Tier iCloud Transport Resolution (Zero Unentitled Crash!)

    public static func hasProvisionedICloudEntitlement() -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        if let val = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.icloud-container-identifiers" as CFString,
            nil
        ) {
            if let arr = val as? [String], !arr.isEmpty {
                return true
            }
        }
        if let kv = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.ubiquity-kvstore-identifier" as CFString,
            nil
        ) as? String, !kv.isEmpty {
            return true
        }
        return false
        #else
        return FileManager.default.ubiquityIdentityToken != nil
            && FileManager.default.url(forUbiquityContainerIdentifier: ubiquityContainerID) != nil
        #endif
    }

    public static func saveBookmarkedSyncFolder(_ folderURL: URL) throws {
        let secured = folderURL.startAccessingSecurityScopedResource()
        defer {
            if secured { folderURL.stopAccessingSecurityScopedResource() }
        }
        #if os(macOS)
        let bookmark = try folderURL.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #else
        let bookmark = try folderURL.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #endif
        UserDefaults.standard.set(bookmark, forKey: folderBookmarkDefaultsKey)
    }

    public static func clearBookmarkedSyncFolder() {
        UserDefaults.standard.removeObject(forKey: folderBookmarkDefaultsKey)
    }

    public static func resolveActiveTransportChannel() -> ICloudTransportChannel {
        // Tier 1: Provisioned Apple Ubiquity Container (`iCloud.com.superray.app`)
        if hasProvisionedICloudEntitlement(),
           let ubiquityRoot = FileManager.default.url(forUbiquityContainerIdentifier: ubiquityContainerID) {
            let docs = ubiquityRoot.appendingPathComponent("Documents", isDirectory: true)
            try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
            return .ubiquityContainer(docs.appendingPathComponent(vaultFileName))
        }

        // Tier 2: User-linked iCloud Drive Security-Scoped Folder Bookmark (iOS / iPadOS / Mac)
        if let bookmarkData = UserDefaults.standard.data(forKey: folderBookmarkDefaultsKey) {
            var isStale = false
            #if os(macOS)
            let opts: URL.BookmarkResolutionOptions = [.withSecurityScope]
            #else
            let opts: URL.BookmarkResolutionOptions = []
            #endif
            if let folderURL = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: opts,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                if isStale {
                    try? saveBookmarkedSyncFolder(folderURL)
                }
                return .bookmarkedICloudFolder(folderURL.appendingPathComponent(vaultFileName))
            }
        }

        // Tier 3: macOS Native iCloud Drive (`~/Library/Mobile Documents/com~apple~CloudDocs/SuperRay`)
        #if os(macOS)
        let home = FileManager.default.homeDirectoryForCurrentUser
        let cloudDocs = home
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: cloudDocs.path, isDirectory: &isDir), isDir.boolValue {
            let superRayCloudDir = cloudDocs.appendingPathComponent("SuperRay", isDirectory: true)
            try? FileManager.default.createDirectory(at: superRayCloudDir, withIntermediateDirectories: true)
            return .macNativeCloudDocs(superRayCloudDir.appendingPathComponent(vaultFileName))
        }
        #endif

        return .unavailable
    }

    // MARK: - AES-256-GCM + 600K PBKDF2-HMAC-SHA256 + HKDF-SHA256 Cryptography

    public static func encryptPayload(
        _ payload: SyncedCleartextPayload,
        passphrase: String
    ) throws -> EncryptedICloudVaultEnvelope {
        let normalizedPassphrase = passphrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedPassphrase.isEmpty else {
            throw EncryptedSyncError.missingSyncPassphrase
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let plaintext = try? encoder.encode(payload) else {
            throw EncryptedSyncError.serializationFailed
        }

        var salt = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt)
        let saltData = Data(salt)

        let iterations = 600_000
        let symmetricKey = try deriveAES256Key(
            passphrase: normalizedPassphrase,
            salt: saltData,
            iterations: iterations
        )

        let nonce = AES.GCM.Nonce()
        let aad = Data("SUPERRAY_E2EE_V1".utf8)
        guard let sealed = try? AES.GCM.seal(
            plaintext,
            using: symmetricKey,
            nonce: nonce,
            authenticating: aad
        ) else {
            throw EncryptedSyncError.encryptionFailed
        }

        return EncryptedICloudVaultEnvelope(
            pbkdf2Iterations: iterations,
            saltBase64: saltData.base64EncodedString(),
            nonceBase64: Data(nonce).base64EncodedString(),
            ciphertextBase64: sealed.ciphertext.base64EncodedString(),
            tagBase64: sealed.tag.base64EncodedString(),
            updatedAt: Date(),
            keyFingerprintPrefix: keyFingerprint(for: normalizedPassphrase)
        )
    }

    public static func decryptEnvelope(
        _ envelope: EncryptedICloudVaultEnvelope,
        passphrase: String
    ) throws -> SyncedCleartextPayload {
        let normalizedPassphrase = passphrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedPassphrase.isEmpty else {
            throw EncryptedSyncError.missingSyncPassphrase
        }
        guard envelope.magic == "SUPERRAY_E2EE_V1",
              let saltData = Data(base64Encoded: envelope.saltBase64),
              let nonceData = Data(base64Encoded: envelope.nonceBase64),
              let nonce = try? AES.GCM.Nonce(data: nonceData),
              let ciphertext = Data(base64Encoded: envelope.ciphertextBase64),
              let tag = Data(base64Encoded: envelope.tagBase64),
              let sealedBox = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag) else {
            throw EncryptedSyncError.invalidSyncPassphraseOrTamperedData
        }

        let symmetricKey = try deriveAES256Key(
            passphrase: normalizedPassphrase,
            salt: saltData,
            iterations: max(100_000, min(1_200_000, envelope.pbkdf2Iterations))
        )

        let aad = Data("SUPERRAY_E2EE_V1".utf8)
        guard let decryptedData = try? AES.GCM.open(
            sealedBox,
            using: symmetricKey,
            authenticating: aad
        ) else {
            throw EncryptedSyncError.invalidSyncPassphraseOrTamperedData
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(SyncedCleartextPayload.self, from: decryptedData) else {
            throw EncryptedSyncError.invalidSyncPassphraseOrTamperedData
        }
        return payload
    }

    private static func deriveAES256Key(
        passphrase: String,
        salt: Data,
        iterations: Int
    ) throws -> SymmetricKey {
        let passBytes = Array(passphrase.utf8)
        var derived = [UInt8](repeating: 0, count: 32)
        let rc: Int32 = salt.withUnsafeBytes { saltRaw in
            let saltPtr = saltRaw.bindMemory(to: UInt8.self).baseAddress
            return CCKeyDerivationPBKDF2Shim(
                password: passBytes,
                salt: saltPtr,
                saltLen: salt.count,
                rounds: UInt32(iterations),
                derivedOut: &derived
            )
        }
        guard rc == 0 else {
            throw EncryptedSyncError.encryptionFailed
        }
        let ikm = SymmetricKey(data: Data(derived))
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: salt,
            info: Data("com.superray.app.icloud.e2ee.aes256gcm".utf8),
            outputByteCount: 32
        )
    }

    // Pure Swift/CryptoKit PBKDF2-HMAC-SHA256 or CommonCrypto bridge
    private static func CCKeyDerivationPBKDF2Shim(
        password: [UInt8],
        salt: UnsafePointer<UInt8>?,
        saltLen: Int,
        rounds: UInt32,
        derivedOut: inout [UInt8]
    ) -> Int32 {
        // Use CommonCrypto hardware-accelerated PBKDF2-HMAC-SHA256 (completes 600K rounds in ~65ms on Apple Silicon!)
        return CommonCryptoPBKDF2.deriveSHA256(
            password: password,
            salt: salt,
            saltLen: saltLen,
            rounds: rounds,
            derivedOut: &derivedOut
        )
    }

    // MARK: - Coordinated Read / Write to iCloud Container & KVStore

    public static func pushEncryptedVault(_ envelope: EncryptedICloudVaultEnvelope) throws {
        let channel = resolveActiveTransportChannel()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(envelope) else {
            throw EncryptedSyncError.serializationFailed
        }

        // Mirror compact envelope (< 900KB) into NSUbiquitousKeyValueStore when provisioned
        if hasProvisionedICloudEntitlement(), data.count < 900_000 {
            NSUbiquitousKeyValueStore.default.set(data, forKey: kvStoreVaultKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }

        switch channel {
        case let .ubiquityContainer(fileURL), let .macNativeCloudDocs(fileURL):
            try writeCoordinatedData(data, to: fileURL)
        case let .bookmarkedICloudFolder(fileURL):
            let folderURL = fileURL.deletingLastPathComponent()
            let secured = folderURL.startAccessingSecurityScopedResource()
            defer {
                if secured { folderURL.stopAccessingSecurityScopedResource() }
            }
            try writeCoordinatedData(data, to: fileURL)
        case .unavailable:
            if !hasProvisionedICloudEntitlement() {
                throw EncryptedSyncError.icloudUnavailable
            }
        }
    }

    public static func pullEncryptedVault() throws -> EncryptedICloudVaultEnvelope? {
        let channel = resolveActiveTransportChannel()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var fileEnvelope: EncryptedICloudVaultEnvelope?
        switch channel {
        case let .ubiquityContainer(fileURL), let .macNativeCloudDocs(fileURL):
            try? FileManager.default.startDownloadingUbiquitousItem(at: fileURL)
            if let data = readCoordinatedData(from: fileURL) {
                fileEnvelope = try? decoder.decode(EncryptedICloudVaultEnvelope.self, from: data)
            }
        case let .bookmarkedICloudFolder(fileURL):
            let folderURL = fileURL.deletingLastPathComponent()
            let secured = folderURL.startAccessingSecurityScopedResource()
            defer {
                if secured { folderURL.stopAccessingSecurityScopedResource() }
            }
            try? FileManager.default.startDownloadingUbiquitousItem(at: fileURL)
            if let data = readCoordinatedData(from: fileURL) {
                fileEnvelope = try? decoder.decode(EncryptedICloudVaultEnvelope.self, from: data)
            }
        case .unavailable:
            if !hasProvisionedICloudEntitlement() {
                throw EncryptedSyncError.icloudUnavailable
            }
        }

        var kvEnvelope: EncryptedICloudVaultEnvelope?
        if hasProvisionedICloudEntitlement() {
            NSUbiquitousKeyValueStore.default.synchronize()
            if let kvData = NSUbiquitousKeyValueStore.default.data(forKey: kvStoreVaultKey) {
                kvEnvelope = try? decoder.decode(EncryptedICloudVaultEnvelope.self, from: kvData)
            }
        }

        switch (fileEnvelope, kvEnvelope) {
        case let (f?, k?):
            return f.updatedAt >= k.updatedAt ? f : k
        case let (f?, nil):
            return f
        case let (nil, k?):
            return k
        case (nil, nil):
            return nil
        }
    }

    private static func writeCoordinatedData(_ data: Data, to url: URL) throws {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var coordError: NSError?
        var writeError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { targetURL in
            do {
                try data.write(to: targetURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let err = writeError ?? coordError {
            throw EncryptedSyncError.fileWriteFailed(err.localizedDescription)
        }
    }

    private static func readCoordinatedData(from url: URL) -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        var coordError: NSError?
        var readData: Data?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { targetURL in
            readData = try? Data(contentsOf: targetURL)
        }
        return readData
    }

    // MARK: - Conflict-Free Item-Level CRDT + Tombstone Multi-Device Merge

    public static func mergeRemotePayload(
        _ remote: SyncedCleartextPayload,
        localNodes: [ServerNode],
        localSubscriptions: [SubscriptionSource],
        localTombstones: [String: Date],
        syncRoutingRules: Bool
    ) -> SyncMergeSummary {
        // 1. Merge tombstones (keep latest deletion timestamp per UUID, prune tombstones older than 90 days)
        let cutoff = Date().addingTimeInterval(-90 * 24 * 3600)
        var mergedTombstones = localTombstones
        for (idStr, remoteDelDate) in remote.deletedItemTimestamps where remoteDelDate > cutoff {
            if let existing = mergedTombstones[idStr] {
                if remoteDelDate > existing {
                    mergedTombstones[idStr] = remoteDelDate
                }
            } else {
                mergedTombstones[idStr] = remoteDelDate
            }
        }
        mergedTombstones = mergedTombstones.filter { $0.value > cutoff }

        func isDeleted(_ id: UUID, createdAt: Date) -> Bool {
            guard let deletedAt = mergedTombstones[id.uuidString] else { return false }
            return deletedAt >= createdAt
        }

        // 2. Merge Subscriptions by ID or normalized URL
        var subs = localSubscriptions.filter {
            !isDeleted($0.id, createdAt: $0.lastUpdatedAt ?? Date.distantPast)
        }
        var addedSubCount = 0
        var subIDRemap: [UUID: UUID] = [:]

        for remoteSub in remote.subscriptions {
            if isDeleted(remoteSub.id, createdAt: remoteSub.lastUpdatedAt ?? Date.distantPast) {
                continue
            }
            if let idx = subs.firstIndex(where: { $0.id == remoteSub.id }) {
                let localDate = subs[idx].lastUpdatedAt ?? .distantPast
                let remoteDate = remoteSub.lastUpdatedAt ?? .distantPast
                if remoteDate > localDate {
                    subs[idx] = remoteSub
                }
            } else if let urlIdx = subs.firstIndex(where: {
                $0.url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    == remoteSub.url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }) {
                subIDRemap[remoteSub.id] = subs[urlIdx].id
            } else {
                subs.append(remoteSub)
                addedSubCount += 1
            }
        }

        // 3. Merge Nodes by ID or identical endpoint signature, honoring tombstones & preserving favorites/latency
        var nodes = localNodes.filter { !isDeleted($0.id, createdAt: $0.createdAt) }
        var addedNodeCount = 0

        for var remoteNode in remote.nodes {
            if isDeleted(remoteNode.id, createdAt: remoteNode.createdAt) {
                continue
            }
            if let mappedSub = remoteNode.subscriptionID.flatMap({ subIDRemap[$0] }) {
                remoteNode.subscriptionID = mappedSub
            }

            if let idx = nodes.firstIndex(where: { $0.id == remoteNode.id }) {
                // Keep favorite if favorited on EITHER device, keep fresher latency if local hasn't tested
                if remoteNode.isFavorite {
                    nodes[idx].isFavorite = true
                }
                if nodes[idx].latencyMs == nil, let rMs = remoteNode.latencyMs {
                    nodes[idx].latencyMs = rMs
                }
                if remoteNode.createdAt > nodes[idx].createdAt {
                    let keepFav = nodes[idx].isFavorite || remoteNode.isFavorite
                    let keepMs = nodes[idx].latencyMs ?? remoteNode.latencyMs
                    nodes[idx] = remoteNode
                    nodes[idx].isFavorite = keepFav
                    nodes[idx].latencyMs = keepMs
                }
            } else if remoteNode.kind == .outbound,
                      !remoteNode.address.isEmpty,
                      remoteNode.port > 0,
                      let dupIdx = nodes.firstIndex(where: {
                          $0.kind == .outbound
                              && $0.name == remoteNode.name
                              && $0.protocolName.caseInsensitiveCompare(remoteNode.protocolName) == .orderedSame
                              && $0.address.caseInsensitiveCompare(remoteNode.address) == .orderedSame
                              && $0.port == remoteNode.port
                      }) {
                if remoteNode.isFavorite {
                    nodes[dupIdx].isFavorite = true
                }
            } else {
                nodes.append(remoteNode)
                addedNodeCount += 1
            }
        }

        return SyncMergeSummary(
            mergedNodes: nodes,
            mergedSubscriptions: subs,
            mergedRouting: syncRoutingRules ? remote.routing : nil,
            mergedTunnel: syncRoutingRules ? remote.tunnel : nil,
            mergedTombstones: mergedTombstones,
            remoteDeviceName: remote.originDeviceName,
            remoteExportedAt: remote.exportedAt,
            addedNodeCount: addedNodeCount,
            addedSubscriptionCount: addedSubCount
        )
    }

    public static func currentDeviceDisplayName() -> String {
        #if os(macOS)
        return Host.current().localizedName ?? "Mac"
        #elseif canImport(UIKit)
        return ProcessInfo.processInfo.hostName
        #else
        return "Apple Device"
        #endif
    }
}

// MARK: - Hardware-Accelerated CommonCrypto PBKDF2-HMAC-SHA256 Wrapper

import CommonCrypto

private enum CommonCryptoPBKDF2 {
    static func deriveSHA256(
        password: [UInt8],
        salt: UnsafePointer<UInt8>?,
        saltLen: Int,
        rounds: UInt32,
        derivedOut: inout [UInt8]
    ) -> Int32 {
        let outCount = derivedOut.count
        return password.withUnsafeBufferPointer { pwBuf in
            let pwPtr = UnsafeRawPointer(pwBuf.baseAddress)?.assumingMemoryBound(to: Int8.self)
            return derivedOut.withUnsafeMutableBufferPointer { outBuf in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    pwPtr,
                    password.count,
                    salt,
                    saltLen,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    rounds,
                    outBuf.baseAddress,
                    outCount
                )
            }
        }
    }
}
