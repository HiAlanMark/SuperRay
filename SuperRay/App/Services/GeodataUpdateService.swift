import CryptoKit
import Foundation

public enum GeodataUpstreamSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case projectXOfficial
    case customURL

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = GeodataUpstreamSource(rawValue: raw) ?? .projectXOfficial
    }

    public var title: String {
        switch self {
        case .projectXOfficial:
            return tr("Project X / V2Fly 官方标准库")
        case .customURL:
            return tr("自定义直链地址")
        }
    }

    public var subtitle: String {
        switch self {
        case .projectXOfficial:
            return tr("V2Fly / XTLS 官方上游原始 geoip.dat 与 geosite.dat")
        case .customURL:
            return tr("使用您指定的 HTTPS 地址下载并校验数据库文件")
        }
    }

    public var defaultGeoIPURL: String {
        switch self {
        case .projectXOfficial:
            return "https://github.com/v2fly/geoip/releases/latest/download/geoip.dat"
        case .customURL:
            return ""
        }
    }

    public var defaultGeoSiteURL: String {
        switch self {
        case .projectXOfficial:
            return "https://github.com/v2fly/domain-list-community/releases/latest/download/dlc.dat"
        case .customURL:
            return ""
        }
    }
}

public struct InstalledGeodataRecord: Codable, Equatable, Sendable {
    public var sourceRawValue: String
    public var updatedAt: Date
    public var geoipSizeBytes: Int64
    public var geositeSizeBytes: Int64
    public var geoipCategories: Int
    public var geositeCategories: Int
}

public enum GeodataUpdateError: LocalizedError {
    case invalidURL
    case downloadFailed(String)
    case checksumMismatch(String)
    case invalidDatabaseFormat(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return tr("请输入合法的 HTTPS 数据库下载地址。")
        case let .downloadFailed(name):
            return trFormat("下载 %@ 失败，请检查网络连接。", name)
        case let .checksumMismatch(name):
            return trFormat("%@ SHA-256 校验未通过，已中止替换。", name)
        case let .invalidDatabaseFormat(name):
            return trFormat("%@ 文件格式校验未通过，已保留原数据库。", name)
        }
    }
}

public enum GeodataUpdateService {
    private static var manifestURL: URL {
        SuperRayConstants.geodataDirectoryURL().appendingPathComponent("geodata-manifest.json")
    }

    public static func loadInstalledRecord() -> InstalledGeodataRecord? {
        guard let data = try? Data(contentsOf: manifestURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(InstalledGeodataRecord.self, from: data)
    }

    public static func currentFileSizes() -> (geoipBytes: Int64, geositeBytes: Int64) {
        let dir = SuperRayConstants.geodataDirectoryURL()
        let fm = FileManager.default
        let ipSize = (try? fm.attributesOfItem(atPath: dir.appendingPathComponent("geoip.dat").path)[.size] as? NSNumber)?.int64Value ?? 0
        let siteSize = (try? fm.attributesOfItem(atPath: dir.appendingPathComponent("geosite.dat").path)[.size] as? NSNumber)?.int64Value ?? 0
        return (ipSize, siteSize)
    }

    public static func updateDatabases(
        source: GeodataUpstreamSource,
        customGeoIPURL: String = "",
        customGeoSiteURL: String = "",
        onStageChange: @escaping @MainActor (String) -> Void
    ) async throws -> InstalledGeodataRecord {
        let ipURLString = (source == .customURL ? customGeoIPURL : source.defaultGeoIPURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let siteURLString = (source == .customURL ? customGeoSiteURL : source.defaultGeoSiteURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let ipURL = URL(string: ipURLString), !ipURLString.isEmpty else {
            throw GeodataUpdateError.invalidURL
        }
        let siteURL: URL? = siteURLString.isEmpty ? nil : URL(string: siteURLString)
        if !siteURLString.isEmpty && siteURL == nil {
            throw GeodataUpdateError.invalidURL
        }

        let fm = FileManager.default
        let stageDir = SuperRayConstants.sharedContainerURL()
            .appendingPathComponent("dat-staging-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stageDir) }

        await onStageChange(tr("正在下载最新 GeoIP 国家/地区地址库…"))
        let ipData = try await downloadVerifiedAsset(url: ipURL, label: "geoip.dat")
        let stagedIP = stageDir.appendingPathComponent("geoip.dat")
        try ipData.write(to: stagedIP, options: .atomic)

        var siteData: Data?
        if let siteURL {
            await onStageChange(tr("正在下载最新 GeoSite 路由分类库…"))
            let downloaded = try await downloadVerifiedAsset(url: siteURL, label: "geosite.dat")
            let stagedSite = stageDir.appendingPathComponent("geosite.dat")
            try downloaded.write(to: stagedSite, options: .atomic)
            siteData = downloaded
        }

        await onStageChange(tr("正在通过 Xray 内核校验数据库完整性…"))
        let stagePath = stageDir.path(percentEncoded: false)
        guard let ipCount = await LibXrayBridge.countGeoData(name: "geoip", geoType: "ip", datDir: stagePath),
              ipCount >= 10 else {
            throw GeodataUpdateError.invalidDatabaseFormat("geoip.dat")
        }

        var verifiedSiteCount = 0
        if siteData != nil {
            guard let sCount = await LibXrayBridge.countGeoData(name: "geosite", geoType: "domain", datDir: stagePath),
                  sCount >= 10 else {
                throw GeodataUpdateError.invalidDatabaseFormat("geosite.dat")
            }
            verifiedSiteCount = sCount
        }

        let liveDir = SuperRayConstants.geodataDirectoryURL()
        try ipData.write(to: liveDir.appendingPathComponent("geoip.dat"), options: .atomic)
        if let siteData {
            try siteData.write(to: liveDir.appendingPathComponent("geosite.dat"), options: .atomic)
        } else {
            let livePath = liveDir.path(percentEncoded: false)
            verifiedSiteCount = await LibXrayBridge.countGeoData(name: "geosite", geoType: "domain", datDir: livePath) ?? 0
        }

        let sizes = currentFileSizes()
        let record = InstalledGeodataRecord(
            sourceRawValue: source.rawValue,
            updatedAt: Date(),
            geoipSizeBytes: sizes.geoipBytes,
            geositeSizeBytes: sizes.geositeBytes,
            geoipCategories: ipCount,
            geositeCategories: verifiedSiteCount
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let encoded = try? encoder.encode(record) {
            try? encoded.write(to: manifestURL, options: .atomic)
        }

        return record
    }

    public static func restoreBundledDatabases() {
        let fm = FileManager.default
        let liveDir = SuperRayConstants.geodataDirectoryURL()
        try? fm.removeItem(at: manifestURL)
        for name in ["geoip", "geosite"] {
            let target = liveDir.appendingPathComponent("\(name).dat")
            try? fm.removeItem(at: target)
            if let bundled = Bundle.main.url(forResource: name, withExtension: "dat") {
                try? fm.copyItem(at: bundled, to: target)
            }
        }
    }

    private static func downloadVerifiedAsset(url: URL, label: String) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 90
        req.setValue("SuperRay/1.0", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count > 16_384 else {
            throw GeodataUpdateError.downloadFailed(label)
        }

        // Verify optional `.sha256sum` companion file when published by GitHub Release
        if let sumURL = URL(string: url.absoluteString + ".sha256sum") {
            var sumReq = URLRequest(url: sumURL)
            sumReq.timeoutInterval = 12
            sumReq.setValue("SuperRay/1.0", forHTTPHeaderField: "User-Agent")
            if let (sumData, sumResp) = try? await URLSession.shared.data(for: sumReq),
               (sumResp as? HTTPURLResponse)?.statusCode == 200,
               let sumText = String(data: sumData, encoding: .utf8) {
                let firstToken = sumText
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .split(whereSeparator: { $0.isWhitespace })
                    .first
                    .map(String.init) ?? ""
                if firstToken.count == 64 {
                    let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    if actual.lowercased() != firstToken.lowercased() {
                        throw GeodataUpdateError.checksumMismatch(label)
                    }
                }
            }
        }

        return data
    }
}
