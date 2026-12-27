import Compression
import CryptoKit
import Foundation

public struct XrayOfficialReleaseInfo: Sendable, Equatable {
    public let tagName: String
    public let cleanVersion: String
    public let publishedAt: String
    public let releaseNotes: String
    public let zipDownloadURL: URL
    public let digestDownloadURL: URL?
}

public struct InstalledDynamicCoreRecord: Codable, Equatable, Sendable {
    public var tagName: String
    public var cleanVersion: String
    public var sha256Hex: String
    public var installedAt: Date
    public var extractedFiles: [String]
}

public enum XrayCoreUpdateError: LocalizedError {
    case invalidReleasePayload
    case missingReleaseAsset
    case downloadFailed(String)
    case checksumMismatch
    case invalidZipArchive
    case extractionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidReleasePayload:
            return tr("无法解析官方 XTLS/Xray-core 版本信息。")
        case .missingReleaseAsset:
            return tr("官方发行版中未找到兼容的 Apple arm64 核心包。")
        case let .downloadFailed(reason):
            return "\(tr("下载官方核心包失败"))：\(reason)"
        case .checksumMismatch:
            return tr("核心压缩包 SHA-256 校验未通过，已中止安装以保障安全。")
        case .invalidZipArchive:
            return tr("核心压缩包格式无效或已损坏。")
        case .extractionFailed:
            return tr("解压核心组件失败。")
        }
    }
}

public enum XrayCoreUpdateService {
    public static var coreDirectoryURL: URL {
        let url = SuperRayConstants.sharedContainerURL().appendingPathComponent("core-updates", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static var manifestURL: URL {
        coreDirectoryURL.appendingPathComponent("installed-core.json")
    }

    public static var installedMacExecutableURL: URL? {
        #if os(macOS)
        let candidate = coreDirectoryURL.appendingPathComponent("xray")
        if FileManager.default.isExecutableFile(atPath: candidate.path) {
            return candidate
        }
        #endif
        return nil
    }

    public static func loadInstalledRecord() -> InstalledDynamicCoreRecord? {
        guard let data = try? Data(contentsOf: manifestURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(InstalledDynamicCoreRecord.self, from: data)
    }

    public static func fetchLatestOfficialRelease() async throws -> XrayOfficialReleaseInfo {
        guard let apiURL = URL(string: "https://api.github.com/repos/XTLS/Xray-core/releases/latest") else {
            throw XrayCoreUpdateError.invalidReleasePayload
        }
        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SuperRay/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tagName = json["tag_name"] as? String else {
            throw XrayCoreUpdateError.invalidReleasePayload
        }

        let assets = (json["assets"] as? [[String: Any]]) ?? []
        #if arch(x86_64)
        let targetName = "Xray-macos-64.zip"
        #else
        let targetName = "Xray-macos-arm64-v8a.zip"
        #endif
        guard let zipAsset = assets.first(where: { ($0["name"] as? String) == targetName }),
              let zipURLStr = zipAsset["browser_download_url"] as? String,
              let zipURL = URL(string: zipURLStr) else {
            throw XrayCoreUpdateError.missingReleaseAsset
        }

        let dgstURL: URL?
        if let dgstAsset = assets.first(where: { ($0["name"] as? String) == "\(targetName).dgst" }),
           let dgstStr = dgstAsset["browser_download_url"] as? String {
            dgstURL = URL(string: dgstStr)
        } else {
            dgstURL = nil
        }

        let clean = tagName.hasPrefix("v") || tagName.hasPrefix("V")
            ? String(tagName.dropFirst())
            : tagName
        let publishedRaw = (json["published_at"] as? String) ?? ""
        let publishedShort = String(publishedRaw.prefix(10))
        let notes = (json["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        return XrayOfficialReleaseInfo(
            tagName: tagName,
            cleanVersion: clean,
            publishedAt: publishedShort,
            releaseNotes: notes,
            zipDownloadURL: zipURL,
            digestDownloadURL: dgstURL
        )
    }

    public static func downloadAndInstallRelease(
        _ release: XrayOfficialReleaseInfo,
        onStageChange: @escaping @MainActor (String) -> Void
    ) async throws -> InstalledDynamicCoreRecord {
        await onStageChange(tr("正在从 XTLS/Xray-core 下载核心包…"))

        var zipReq = URLRequest(url: release.zipDownloadURL)
        zipReq.timeoutInterval = 90
        zipReq.setValue("SuperRay/1.0", forHTTPHeaderField: "User-Agent")

        let (zipData, zipResp) = try await URLSession.shared.data(for: zipReq)
        guard let http = zipResp as? HTTPURLResponse, (200..<300).contains(http.statusCode), !zipData.isEmpty else {
            throw XrayCoreUpdateError.downloadFailed("HTTP 状态异常")
        }

        let actualSHA256 = SHA256.hash(data: zipData).map { String(format: "%02x", $0) }.joined()

        if let dgstURL = release.digestDownloadURL {
            await onStageChange(tr("正在校验官方 SHA2-256 数字摘要…"))
            var dgstReq = URLRequest(url: dgstURL)
            dgstReq.timeoutInterval = 15
            if let (dgstData, dgstResp) = try? await URLSession.shared.data(for: dgstReq),
               (dgstResp as? HTTPURLResponse)?.statusCode == 200,
               let dgstText = String(data: dgstData, encoding: .utf8) {
                if let expected = parseSHA256FromDigestFile(dgstText),
                   expected.lowercased() != actualSHA256.lowercased() {
                    throw XrayCoreUpdateError.checksumMismatch
                }
            }
        }

        await onStageChange(tr("正在解压并热替换 Xray 核心与路由库…"))

        let extractedEntries = try await Task.detached(priority: .userInitiated) {
            try extractWantedEntriesFromZip(zipData, wantedNames: ["xray", "geoip.dat", "geosite.dat"])
        }.value

        guard !extractedEntries.isEmpty else {
            throw XrayCoreUpdateError.extractionFailed
        }

        let fm = FileManager.default
        let coreDestDir = coreDirectoryURL
        let geoDestDir = SuperRayConstants.geodataDirectoryURL()
        var savedNames: [String] = []

        for (name, fileData) in extractedEntries {
            if name == "geoip.dat" || name == "geosite.dat" {
                let target = geoDestDir.appendingPathComponent(name)
                try fileData.write(to: target, options: .atomic)
                savedNames.append(name)
            } else if name == "xray" {
                let target = coreDestDir.appendingPathComponent("xray")
                try fileData.write(to: target, options: .atomic)
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
                savedNames.append(name)
            }
        }

        let record = InstalledDynamicCoreRecord(
            tagName: release.tagName,
            cleanVersion: release.cleanVersion,
            sha256Hex: actualSHA256,
            installedAt: Date(),
            extractedFiles: savedNames.sorted()
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        let recordData = try encoder.encode(record)
        try recordData.write(to: manifestURL, options: .atomic)

        return record
    }

    public static func rollbackToBundledCore() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: coreDirectoryURL.path) {
            try? fm.removeItem(at: coreDirectoryURL)
        }
        let geoDir = SuperRayConstants.geodataDirectoryURL()
        for name in ["geoip", "geosite"] {
            let dest = geoDir.appendingPathComponent("\(name).dat")
            try? fm.removeItem(at: dest)
            if let bundled = Bundle.main.url(forResource: name, withExtension: "dat") {
                try? fm.copyItem(at: bundled, to: dest)
            }
        }
    }

    private static func parseSHA256FromDigestFile(_ text: String) -> String? {
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.uppercased().hasPrefix("SHA2-256=") || trimmed.uppercased().hasPrefix("SHA256=") {
                if let eq = trimmed.firstIndex(of: "=") {
                    let hash = trimmed[trimmed.index(after: eq)...].trimmingCharacters(in: .whitespacesAndNewlines)
                    if hash.count == 64 {
                        return hash
                    }
                }
            }
        }
        return nil
    }

    // MARK: - Minimal Pure-Swift ZIP Central Directory Extractor (Apple Compression ZLIB)

    private static func extractWantedEntriesFromZip(
        _ archive: Data,
        wantedNames: Set<String>
    ) throws -> [String: Data] {
        let bytes = [UInt8](archive)
        let total = bytes.count
        guard total >= 22 else { throw XrayCoreUpdateError.invalidZipArchive }

        // Locate End of Central Directory (0x06054b50) scanning backwards from end
        var eocdOffset: Int?
        let minOffset = max(0, total - 65_557)
        for idx in stride(from: total - 22, through: minOffset, by: -1) {
            if bytes[idx] == 0x50, bytes[idx + 1] == 0x4b, bytes[idx + 2] == 0x05, bytes[idx + 3] == 0x06 {
                eocdOffset = idx
                break
            }
        }
        guard let eocd = eocdOffset else {
            throw XrayCoreUpdateError.invalidZipArchive
        }

        let entryCount = Int(readU16(bytes, eocd + 10))
        var cdPos = Int(readU32(bytes, eocd + 16))
        var results: [String: Data] = [:]

        for _ in 0..<entryCount {
            guard cdPos + 46 <= total,
                  bytes[cdPos] == 0x50, bytes[cdPos + 1] == 0x4b,
                  bytes[cdPos + 2] == 0x01, bytes[cdPos + 3] == 0x02 else {
                break
            }

            let method = readU16(bytes, cdPos + 10)
            let compSize = Int(readU32(bytes, cdPos + 20))
            let uncompSize = Int(readU32(bytes, cdPos + 24))
            let nameLen = Int(readU16(bytes, cdPos + 28))
            let extraLen = Int(readU16(bytes, cdPos + 30))
            let commentLen = Int(readU16(bytes, cdPos + 32))
            let localHeaderOffset = Int(readU32(bytes, cdPos + 42))

            guard cdPos + 46 + nameLen <= total else { break }
            let rawNameData = Data(bytes[(cdPos + 46)..<(cdPos + 46 + nameLen)])
            let fullName = String(data: rawNameData, encoding: .utf8) ?? ""
            let baseName = (fullName as NSString).lastPathComponent

            cdPos += 46 + nameLen + extraLen + commentLen

            guard wantedNames.contains(baseName), uncompSize > 0 else { continue }
            guard localHeaderOffset + 30 <= total,
                  bytes[localHeaderOffset] == 0x50, bytes[localHeaderOffset + 1] == 0x4b,
                  bytes[localHeaderOffset + 2] == 0x03, bytes[localHeaderOffset + 3] == 0x04 else {
                continue
            }

            let localNameLen = Int(readU16(bytes, localHeaderOffset + 26))
            let localExtraLen = Int(readU16(bytes, localHeaderOffset + 28))
            let dataStart = localHeaderOffset + 30 + localNameLen + localExtraLen
            let dataEnd = dataStart + compSize
            guard dataStart >= 0, dataEnd <= total else { continue }

            let compressedSlice = Data(bytes[dataStart..<dataEnd])
            if method == 0 {
                results[baseName] = compressedSlice
            } else if method == 8 {
                if let inflated = inflateRawDeflate(compressedSlice, expectedSize: uncompSize) {
                    results[baseName] = inflated
                }
            }
        }

        return results
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int) -> Data? {
        guard expectedSize > 0 else { return Data() }
        var dst = Data(count: expectedSize + 64)
        let decodedCount = dst.withUnsafeMutableBytes { dstPtr -> Int in
            compressed.withUnsafeBytes { srcPtr -> Int in
                guard let dstBase = dstPtr.bindMemory(to: UInt8.self).baseAddress,
                      let srcBase = srcPtr.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    dstBase,
                    expectedSize + 64,
                    srcBase,
                    compressed.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard decodedCount == expectedSize else { return nil }
        dst.count = decodedCount
        return dst
    }

    private static func readU16(_ b: [UInt8], _ o: Int) -> UInt16 {
        UInt16(b[o]) | (UInt16(b[o + 1]) << 8)
    }

    private static func readU32(_ b: [UInt8], _ o: Int) -> UInt32 {
        UInt32(b[o]) | (UInt32(b[o + 1]) << 8) | (UInt32(b[o + 2]) << 16) | (UInt32(b[o + 3]) << 24)
    }
}
