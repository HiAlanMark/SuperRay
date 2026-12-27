import Foundation
import Network

public struct DetectedPublicIPInfo: Codable, Equatable, Sendable {
    public let ip: String
    public let countryCode: String
    public let city: String?
    public let isp: String?
    public let isDirectNetworkSample: Bool
    public let detectedAt: Date

    public var localizedCountryName: String {
        GeoIPRegionCatalog.displayName(for: countryCode)
    }
}

/// Queries multiple independent, keyless HTTPS GeoIP endpoints concurrently and computes
/// majority-vote country consensus for maximum accuracy across global networks.
public enum PublicIPDetectorService {
    private struct Sample: Sendable {
        let provider: String
        let ip: String
        let countryCode: String
        let city: String?
        let isp: String?
    }

    private static func makeDirectSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.2
        config.timeoutIntervalForResource = 5.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        // Bypass local HTTP/SOCKS system proxy dictionaries when probing direct network location
        config.connectionProxyDictionary = [:]
        return URLSession(configuration: config)
    }

    private static func makeProxyTunnelSession(localHttpProxyPort: Int?) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5.0
        config.timeoutIntervalForResource = 6.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        if let port = localHttpProxyPort,
           let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)),
           port > 0 {
            let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: nwPort)
            config.proxyConfigurations = [ProxyConfiguration(httpCONNECTProxy: endpoint)]
        }
        return URLSession(configuration: config)
    }

    /// Probes the active proxy/VPN exit IP & country through the running Xray tunnel.
    public static func detectProxyExitRegion(localHttpProxyPort: Int?) async -> DetectedPublicIPInfo? {
        let session = makeProxyTunnelSession(localHttpProxyPort: localHttpProxyPort)
        defer { session.finishTasksAndInvalidate() }
        return await runConsensusProbe(session: session, isDirectSample: false)
    }

    public static func detectCurrentRegion(isVPNActive: Bool) async -> DetectedPublicIPInfo? {
        let session = makeDirectSession()
        defer { session.finishTasksAndInvalidate() }
        return await runConsensusProbe(session: session, isDirectSample: !isVPNActive)
    }

    private static func runConsensusProbe(
        session: URLSession,
        isDirectSample: Bool
    ) async -> DetectedPublicIPInfo? {
        return await withTaskGroup(of: Sample?.self, returning: DetectedPublicIPInfo?.self) { group in
            group.addTask { await probeIPSB(session: session) }
            group.addTask { await probeIPWhois(session: session) }
            group.addTask { await probeIPInfo(session: session) }
            group.addTask { await probeGeoJS(session: session) }
            group.addTask { await probeCountryIs(session: session) }
            group.addTask { await probeCloudflareTrace(session: session) }

            var samples: [Sample] = []
            var voteCounts: [String: Int] = [:]
            var completedCount = 0

            for await maybeSample in group {
                completedCount += 1
                if let sample = maybeSample {
                    samples.append(sample)
                    let nextVotes = (voteCounts[sample.countryCode] ?? 0) + 1
                    voteCounts[sample.countryCode] = nextVotes

                    // Early consensus exit once 3 independent providers agree on the country
                    if nextVotes >= 3 {
                        group.cancelAll()
                        return buildFinalInfo(winningCode: sample.countryCode, samples: samples, isDirectSample: isDirectSample)
                    }
                    // Or 2 agreeing votes once at least 4 providers have completed/timed out
                    if nextVotes >= 2 && completedCount >= 4 {
                        group.cancelAll()
                        return buildFinalInfo(winningCode: sample.countryCode, samples: samples, isDirectSample: isDirectSample)
                    }
                }
            }

            guard let bestCode = voteCounts.max(by: { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return false
            })?.key else {
                return nil
            }

            return buildFinalInfo(winningCode: bestCode, samples: samples, isDirectSample: isDirectSample)
        }
    }

    private static func buildFinalInfo(
        winningCode: String,
        samples: [Sample],
        isDirectSample: Bool
    ) -> DetectedPublicIPInfo? {
        let matching = samples.filter { $0.countryCode == winningCode }
        guard let primary = matching.first(where: { ($0.city?.isEmpty == false) || ($0.isp?.isEmpty == false) })
                ?? matching.first else {
            return nil
        }

        let bestCity = matching.compactMap(\.city).first { !$0.isEmpty }
        let bestISP = matching.compactMap(\.isp).first { !$0.isEmpty }

        return DetectedPublicIPInfo(
            ip: primary.ip,
            countryCode: winningCode,
            city: bestCity,
            isp: bestISP,
            isDirectNetworkSample: isDirectSample,
            detectedAt: Date()
        )
    }

    // MARK: - Individual Provider Probes

    private static func probeIPSB(session: URLSession) async -> Sample? {
        guard let dict = await fetchJSON(url: "https://api.ip.sb/geoip", session: session),
              let ip = cleanString(dict["ip"]),
              let code = validRegionCode(dict["country_code"]) else {
            return nil
        }
        return Sample(
            provider: "ip.sb",
            ip: ip,
            countryCode: code,
            city: cleanString(dict["city"]),
            isp: cleanString(dict["isp"]) ?? cleanString(dict["organization"])
        )
    }

    private static func probeIPWhois(session: URLSession) async -> Sample? {
        guard let dict = await fetchJSON(
            url: "https://ipwho.is/?fields=success,ip,country_code,city,connection",
            session: session
        ) else {
            return nil
        }
        if let ok = dict["success"] as? Bool, !ok { return nil }
        guard let ip = cleanString(dict["ip"]),
              let code = validRegionCode(dict["country_code"]) else {
            return nil
        }
        let conn = dict["connection"] as? [String: Any]
        return Sample(
            provider: "ipwho.is",
            ip: ip,
            countryCode: code,
            city: cleanString(dict["city"]),
            isp: cleanString(conn?["isp"]) ?? cleanString(conn?["org"])
        )
    }

    private static func probeIPInfo(session: URLSession) async -> Sample? {
        guard let dict = await fetchJSON(url: "https://ipinfo.io/json", session: session),
              let ip = cleanString(dict["ip"]),
              let code = validRegionCode(dict["country"]) else {
            return nil
        }
        var org = cleanString(dict["org"])
        if let rawOrg = org, rawOrg.hasPrefix("AS"),
           let spaceIdx = rawOrg.firstIndex(of: " ") {
            org = String(rawOrg[rawOrg.index(after: spaceIdx)...]).trimmingCharacters(in: .whitespaces)
        }
        return Sample(
            provider: "ipinfo.io",
            ip: ip,
            countryCode: code,
            city: cleanString(dict["city"]),
            isp: org
        )
    }

    private static func probeGeoJS(session: URLSession) async -> Sample? {
        guard let dict = await fetchJSON(url: "https://get.geojs.io/v1/ip/geo.json", session: session),
              let ip = cleanString(dict["ip"]),
              let code = validRegionCode(dict["country_code"]) else {
            return nil
        }
        return Sample(
            provider: "geojs.io",
            ip: ip,
            countryCode: code,
            city: cleanString(dict["city"]),
            isp: cleanString(dict["organization_name"])
        )
    }

    private static func probeCountryIs(session: URLSession) async -> Sample? {
        guard let dict = await fetchJSON(url: "https://api.country.is/", session: session),
              let ip = cleanString(dict["ip"]),
              let code = validRegionCode(dict["country"]) else {
            return nil
        }
        return Sample(
            provider: "country.is",
            ip: ip,
            countryCode: code,
            city: nil,
            isp: nil
        )
    }

    private static func probeCloudflareTrace(session: URLSession) async -> Sample? {
        guard let url = URL(string: "https://www.cloudflare.com/cdn-cgi/trace") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("SuperRay/1.0", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await session.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let text = String(data: data, encoding: .utf8) else {
                return nil
            }
            var kv: [String: String] = [:]
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: "=", maxSplits: 1)
                if parts.count == 2 {
                    kv[String(parts[0])] = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            guard let ip = cleanString(kv["ip"]),
                  let code = validRegionCode(kv["loc"]) else {
                return nil
            }
            return Sample(provider: "cloudflare", ip: ip, countryCode: code, city: nil, isp: nil)
        } catch {
            return nil
        }
    }

    // MARK: - Helpers

    private static func fetchJSON(url rawURL: String, session: URLSession) async -> [String: Any]? {
        guard let url = URL(string: rawURL) else { return nil }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("SuperRay/1.0", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            return json
        } catch {
            return nil
        }
    }

    private static func cleanString(_ value: Any?) -> String? {
        guard let str = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !str.isEmpty else {
            return nil
        }
        return str
    }

    private static func validRegionCode(_ value: Any?) -> String? {
        guard let code = cleanString(value)?.uppercased(),
              code.count == 2,
              GeoIPRegionCatalog.item(for: code) != nil else {
            return nil
        }
        return code
    }
}
