import Foundation

public struct AppVersionReleaseInfo: Identifiable, Equatable, Sendable {
    public var id: String { version }
    public let version: String
    public let releaseDateText: String?
    public let localizedNotes: [String: String]
    public let fallbackNotes: String
    public let downloadURL: URL

    public init(
        version: String,
        releaseDateText: String? = nil,
        localizedNotes: [String: String] = [:],
        fallbackNotes: String = "",
        downloadURL: URL
    ) {
        self.version = version
        self.releaseDateText = releaseDateText
        self.localizedNotes = localizedNotes
        self.fallbackNotes = fallbackNotes
        self.downloadURL = downloadURL
    }

    public func releaseNotes(for languageCode: String) -> String {
        if let exact = localizedNotes[languageCode], !exact.isEmpty {
            return exact
        }
        let prefix = String(languageCode.prefix(2)).lowercased()
        if let matched = localizedNotes.first(where: { $0.key.lowercased().hasPrefix(prefix) })?.value,
           !matched.isEmpty {
            return matched
        }
        if let en = localizedNotes["en"], !en.isEmpty {
            return en
        }
        if !fallbackNotes.isEmpty {
            return fallbackNotes
        }
        return tr("优化连接稳定性、多平台界面细节与分流体验。")
    }
}

public enum AppVersionCheckOutcome: Equatable, Sendable {
    case updateAvailable(AppVersionReleaseInfo)
    case upToDate(currentVersion: String)
    case unreachable
}

public enum AppVersionUpdateService {
    /// Background automatic check interval (every 12 hours).
    public static let autoCheckIntervalSeconds: TimeInterval = 12 * 3600

    private static let officialVersionEndpoints: [String] = [
        "https://superray.net/api/v1/version.json",
        "https://superray.net/version.json",
    ]

    public static func checkLatestVersion() async -> AppVersionCheckOutcome {
        let current = SuperRayConstants.appVersion
        var reachedAnyEndpoint = false

        // 1. Check official SuperRay release manifest endpoint first
        for endpoint in officialVersionEndpoints {
            guard let url = URL(string: endpoint) else { continue }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6.5)
            req.setValue("SuperRay/\(current)", forHTTPHeaderField: "User-Agent")

            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let remoteVer = (json["version"] as? String ?? json["latestVersion"] as? String)?
                   .trimmingCharacters(in: .whitespacesAndNewlines),
               !remoteVer.isEmpty {
                reachedAnyEndpoint = true
                let cleanVer = normalizeVersionString(remoteVer)
                if isVersion(cleanVer, newerThan: current) {
                    let releaseInfo = buildReleaseInfoFromManifest(json, cleanVersion: cleanVer)
                    return .updateAvailable(releaseInfo)
                } else {
                    return .upToDate(currentVersion: current)
                }
            }
        }

        // 2. Check Apple App Store Lookup API (`itunes.apple.com/lookup?bundleId=com.superray.app`)
        if let lookupURL = URL(string: "https://itunes.apple.com/lookup?bundleId=\(SuperRayConstants.appBundleID)") {
            var req = URLRequest(url: lookupURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6.5)
            req.setValue("SuperRay/\(current)", forHTTPHeaderField: "User-Agent")

            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]] {
                reachedAnyEndpoint = true
                if let first = results.first,
                   let storeVerRaw = (first["version"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !storeVerRaw.isEmpty {
                    let cleanVer = normalizeVersionString(storeVerRaw)
                    if isVersion(cleanVer, newerThan: current) {
                        let notes = (first["releaseNotes"] as? String) ?? ""
                        let dateRaw = (first["currentVersionReleaseDate"] as? String).map { String($0.prefix(10)) }
                        let storeURL = (first["trackViewUrl"] as? String).flatMap(URL.init(string:))
                            ?? SuperRayConstants.appStorePurchaseURL
                        return .updateAvailable(
                            AppVersionReleaseInfo(
                                version: cleanVer,
                                releaseDateText: dateRaw,
                                fallbackNotes: notes,
                                downloadURL: storeURL
                            )
                        )
                    }
                }
                return .upToDate(currentVersion: current)
            }
        }

        return reachedAnyEndpoint ? .upToDate(currentVersion: current) : .unreachable
    }

    public static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = parseNumericSegments(candidate)
        let rhs = parseNumericSegments(current)
        let maxLen = max(lhs.count, rhs.count)
        for idx in 0..<maxLen {
            let a = idx < lhs.count ? lhs[idx] : 0
            let b = idx < rhs.count ? rhs[idx] : 0
            if a != b {
                return a > b
            }
        }
        return false
    }

    private static func normalizeVersionString(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("v") {
            s.removeFirst()
        }
        return s
    }

    private static func parseNumericSegments(_ version: String) -> [Int] {
        let core = normalizeVersionString(version).split(separator: "-").first.map(String.init) ?? version
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }

    private static func buildReleaseInfoFromManifest(
        _ json: [String: Any],
        cleanVersion: String
    ) -> AppVersionReleaseInfo {
        let dateText = (json["releaseDate"] as? String) ?? (json["date"] as? String)
        var localized: [String: String] = [:]
        var fallback = ""

        if let notesDict = json["notes"] as? [String: String] {
            localized = notesDict
        } else if let notesStr = json["notes"] as? String {
            fallback = notesStr
        } else if let releaseNotes = json["releaseNotes"] as? String {
            fallback = releaseNotes
        }

        let targetURL: URL = {
            #if os(macOS)
            if let macStr = (json["macDownloadURL"] as? String) ?? (json["appStoreURL"] as? String) ?? (json["downloadURL"] as? String),
               let u = URL(string: macStr) {
                return u
            }
            #else
            if let iosStr = (json["iosDownloadURL"] as? String) ?? (json["appStoreURL"] as? String) ?? (json["downloadURL"] as? String),
               let u = URL(string: iosStr) {
                return u
            }
            #endif
            return URL(string: SuperRayConstants.officialWebsiteURLString)!
        }()

        return AppVersionReleaseInfo(
            version: cleanVersion,
            releaseDateText: dateText,
            localizedNotes: localized,
            fallbackNotes: fallback,
            downloadURL: targetURL
        )
    }
}
