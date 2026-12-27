import Foundation

public enum ThirdPartyRoutingImportError: LocalizedError, Sendable {
    case emptyInput
    case invalidURL(String)
    case downloadFailed(String)
    case unrecognizedFormat
    case noValidRulesFound

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return tr("请输入有效的分流链接、规则源地址或规则文本")
        case .invalidURL(let raw):
            return trFormat("分流链接地址格式无效：%@", raw)
        case .downloadFailed(let detail):
            return trFormat("无法下载远程分流规则：%@", detail)
        case .unrecognizedFormat:
            return tr("未识别该分流规则格式，请确认是否为 Xray、Clash、通用 .list 或 JSON 规则集")
        case .noValidRulesFound:
            return tr("未在内容中解析到有效的域名、IP 网段或端口分流规则")
        }
    }
}

public struct CuratedRoutingRulePreset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let urlString: String
    public let defaultAction: RouteAction
    public let actionPolicy: ExternalRuleActionPolicy

    public static var presets: [CuratedRoutingRulePreset] {
        [
            CuratedRoutingRulePreset(
                id: "community-proxy",
                title: tr("海外常用站点代理集 (Clash)"),
                subtitle: "ACL4SSR · ProxyLite.list",
                urlString: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/ProxyLite.list",
                defaultAction: .proxy,
                actionPolicy: .forceProxy
            ),
            CuratedRoutingRulePreset(
                id: "community-direct",
                title: tr("常见直连域名集 (Clash)"),
                subtitle: "ACL4SSR · ChinaDomain.list",
                urlString: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/ChinaDomain.list",
                defaultAction: .direct,
                actionPolicy: .forceDirect
            ),
            CuratedRoutingRulePreset(
                id: "community-reject",
                title: tr("广告与隐私追踪拦截集 (Clash)"),
                subtitle: "ACL4SSR · BanAD.list",
                urlString: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/BanAD.list",
                defaultAction: .block,
                actionPolicy: .forceBlock
            ),
            CuratedRoutingRulePreset(
                id: "telegram-official-cidr",
                title: tr("Telegram 官方 IP 网段集 (Clash)"),
                subtitle: "Telegram Official · cidr.txt",
                urlString: "https://core.telegram.org/resources/cidr.txt",
                defaultAction: .proxy,
                actionPolicy: .forceProxy
            ),
            CuratedRoutingRulePreset(
                id: "v2fly-openai",
                title: tr("AI 与大模型服务分流集 (.list)"),
                subtitle: "v2fly (MIT) · data/openai",
                urlString: "https://raw.githubusercontent.com/v2fly/domain-list-community/master/data/openai",
                defaultAction: .proxy,
                actionPolicy: .forceProxy
            ),
            CuratedRoutingRulePreset(
                id: "community-apple",
                title: tr("Apple 官方服务分流集 (.list)"),
                subtitle: "ACL4SSR · Apple.list",
                urlString: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/Ruleset/Apple.list",
                defaultAction: .direct,
                actionPolicy: .forceDirect
            ),
        ]
    }
}

public enum ThirdPartyRoutingImportService {
    private struct RuleAccumulator {
        var proxyDomains: [String] = []
        var directDomains: [String] = []
        var blockDomains: [String] = []
        var proxyIPs: [String] = []
        var directIPs: [String] = []
        var blockIPs: [String] = []
        var portRules: [ExternalPortRouteRule] = []
        var seenProxyDomains = Set<String>()
        var seenDirectDomains = Set<String>()
        var seenBlockDomains = Set<String>()
        var seenProxyIPs = Set<String>()
        var seenDirectIPs = Set<String>()
        var seenBlockIPs = Set<String>()
        var suggestedDomainStrategy: String?

        mutating func addDomain(_ rawToken: String, action: RouteAction) {
            guard let clean = ThirdPartyRoutingImportService.sanitizeXrayDomainToken(rawToken) else { return }
            switch action {
            case .proxy:
                if seenProxyDomains.insert(clean).inserted { proxyDomains.append(clean) }
            case .direct:
                if seenDirectDomains.insert(clean).inserted { directDomains.append(clean) }
            case .block:
                if seenBlockDomains.insert(clean).inserted { blockDomains.append(clean) }
            }
        }

        mutating func addIP(_ rawToken: String, action: RouteAction) {
            guard let clean = ThirdPartyRoutingImportService.sanitizeXrayIPToken(rawToken) else { return }
            switch action {
            case .proxy:
                if seenProxyIPs.insert(clean).inserted { proxyIPs.append(clean) }
            case .direct:
                if seenDirectIPs.insert(clean).inserted { directIPs.append(clean) }
            case .block:
                if seenBlockIPs.insert(clean).inserted { blockIPs.append(clean) }
            }
        }

        mutating func addPortRule(ports: String, domains: [String] = [], ips: [String] = [], action: RouteAction) {
            guard let cleanPort = ThirdPartyRoutingImportService.sanitizePortSpec(ports) else { return }
            let cleanDomains = domains.compactMap(ThirdPartyRoutingImportService.sanitizeXrayDomainToken)
            let cleanIPs = ips.compactMap(ThirdPartyRoutingImportService.sanitizeXrayIPToken)
            portRules.append(
                ExternalPortRouteRule(
                    ports: cleanPort,
                    domains: cleanDomains,
                    ips: cleanIPs,
                    action: action
                )
            )
        }

        var totalCount: Int {
            proxyDomains.count + directDomains.count + blockDomains.count
                + proxyIPs.count + directIPs.count + blockIPs.count
                + portRules.count
        }
    }

    // MARK: - Quick Link Recognition & Encoding

    /// Checks whether a URL is a dedicated routing quick-import link (`superray://routing`, `xray://routing`, `clash://install-config`, etc.).
    public static func isRoutingQuickLink(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.hasPrefix("superray://routing")
            || trimmed.hasPrefix("superray://import-routing")
            || trimmed.hasPrefix("xray://routing")
            || trimmed.hasPrefix("v2rayn://routing")
            || trimmed.hasPrefix("v2rayng://install-routing") {
            return true
        }
        return false
    }

    /// Checks whether a raw text file / clipboard snippet is strictly a third-party routing config (without proxy server outbounds)
    /// so global file drag-and-drop can auto-import it into Routing instead of failing as a node import.
    public static func looksLikeStandaloneRoutingDocument(_ text: String, fileExtension: String? = nil) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        if isRoutingQuickLink(trimmed) {
            return true
        }

        let ext = (fileExtension ?? "").lowercased()
        if ext == "list" {
            return true
        }

        // JSON checks: Xray routing object, V2RayN rule array, or structured JSON rule-set
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            if let data = trimmed.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) {
                if let dict = obj as? [String: Any] {
                    // If it has "outbounds" or "protocol", it's a node or full config, NOT standalone routing
                    if dict["outbounds"] != nil || dict["protocol"] != nil || dict["superray_engine"] != nil {
                        return false
                    }
                    if dict["routing"] is [String: Any] {
                        return true
                    }
                    if dict["rules"] is [[String: Any]] {
                        return true
                    }
                } else if let arr = obj as? [[String: Any]], let first = arr.first {
                    if first["outboundTag"] != nil || first["domain"] != nil || first["ip"] != nil || first["domain_suffix"] != nil {
                        return true
                    }
                }
            }
        }

        // Clash rule-provider payload (`payload:`) without `proxies:`
        let lower = trimmed.lowercased()
        if (lower.hasPrefix("payload:") || lower.contains("\npayload:")) && !lower.contains("\nproxies:") && !lower.hasPrefix("proxies:") {
            return true
        }

        // Surge / Shadowrocket / Clash `.list` lines
        let sampleLines = trimmed
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("//") && !$0.hasPrefix(";") }
            .prefix(20)
        guard !sampleLines.isEmpty else { return false }
        let rulePrefixes = [
            "DOMAIN,", "DOMAIN-SUFFIX,", "DOMAIN-KEYWORD,", "DOMAIN-REGEX,",
            "HOST,", "HOST-SUFFIX,", "HOST-KEYWORD,", "HOST-WILDCARD,",
            "IP-CIDR,", "IP-CIDR6,", "IP6-CIDR,", "GEOIP,", "GEOSITE,", "DST-PORT,",
        ]
        var matchedRuleLines = 0
        for line in sampleLines {
            let up = line.uppercased()
            if rulePrefixes.contains(where: { up.hasPrefix($0) }) {
                matchedRuleLines += 1
            }
        }
        return matchedRuleLines >= max(1, sampleLines.count / 2)
    }

    /// Exports an `ExternalRoutingRuleSet` into a shareable `superray://routing?...` quick link (if remote-backed or compact)
    /// and standard Xray-compatible `routing` JSON text.
    public static func makeQuickShareLink(for ruleSet: ExternalRoutingRuleSet) -> String? {
        var comps = URLComponents()
        comps.scheme = SuperRayConstants.urlScheme
        comps.host = "routing"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "name", value: ruleSet.name),
            URLQueryItem(name: "action", value: ruleSet.defaultAction.rawValue),
            URLQueryItem(name: "policy", value: ruleSet.actionPolicy.rawValue),
        ]
        if let src = ruleSet.sourceURL, !src.isEmpty {
            items.append(URLQueryItem(name: "url", value: src))
            comps.queryItems = items
            return comps.url?.absoluteString
        }
        // For local-only compact rule sets (<= 250 rules), encode as base64url JSON
        guard ruleSet.totalRuleCount <= 250,
              let jsonText = try? exportAsXrayRoutingJSON(ruleSet),
              let rawData = jsonText.data(using: .utf8) else {
            return nil
        }
        let b64 = rawData.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        items.append(URLQueryItem(name: "data", value: b64))
        comps.queryItems = items
        return comps.url?.absoluteString
    }

    public static func exportAsXrayRoutingJSON(_ ruleSet: ExternalRoutingRuleSet) throws -> String {
        var rules: [[String: Any]] = []
        let effective = resolveEffectiveBuckets(for: ruleSet)

        func appendBatch(domains: [String], ips: [String], tag: String) {
            if !domains.isEmpty {
                rules.append([
                    "type": "field",
                    "domain": domains,
                    "outboundTag": tag,
                ])
            }
            if !ips.isEmpty {
                rules.append([
                    "type": "field",
                    "ip": ips,
                    "outboundTag": tag,
                ])
            }
        }

        appendBatch(domains: effective.blockDomains, ips: effective.blockIPs, tag: "block")
        appendBatch(domains: effective.directDomains, ips: effective.directIPs, tag: "direct")
        appendBatch(domains: effective.proxyDomains, ips: effective.proxyIPs, tag: "proxy")

        for pr in effective.portRules {
            var item: [String: Any] = [
                "type": "field",
                "port": pr.ports,
                "outboundTag": pr.action.rawValue,
            ]
            if !pr.domains.isEmpty { item["domain"] = pr.domains }
            if !pr.ips.isEmpty { item["ip"] = pr.ips }
            rules.append(item)
        }

        let root: [String: Any] = [
            "routing": [
                "domainStrategy": ruleSet.suggestedDomainStrategy ?? "IPOnDemand",
                "rules": rules,
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes])
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    // MARK: - Unified Entry Point (Quick Link / Remote URL / Raw Text)

    public static func importFromInput(
        _ rawInput: String,
        preferredName: String = "",
        defaultAction: RouteAction = .proxy,
        actionPolicy: ExternalRuleActionPolicy = .followRuleOrDefault,
        existingID: UUID? = nil
    ) async throws -> ExternalRoutingRuleSet {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ThirdPartyRoutingImportError.emptyInput
        }

        // 1. Check quick-link protocols (`superray://routing?...`, `xray://routing?...`, `clash://install-config?url=...`, `v2rayng://...`)
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           ["superray", "xray", "v2rayn", "v2rayng", "clash", "mihomo"].contains(scheme) {
            return try await importFromQuickSchemeURL(
                url,
                preferredName: preferredName,
                fallbackAction: defaultAction,
                fallbackPolicy: actionPolicy,
                existingID: existingID
            )
        }

        // 2. Check HTTP / HTTPS remote rule-set subscription URL
        if !trimmed.contains("\n"),
           (trimmed.lowercased().hasPrefix("https://") || trimmed.lowercased().hasPrefix("http://")) {
            guard let remoteURL = URL(string: trimmed) else {
                throw ThirdPartyRoutingImportError.invalidURL(trimmed)
            }
            let downloadedText = try await downloadRemoteRuleText(from: remoteURL)
            let inferredName = preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? inferRuleSetName(from: remoteURL)
                : preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
            return try await parseRuleContent(
                downloadedText,
                name: inferredName,
                sourceURL: trimmed,
                defaultAction: defaultAction,
                actionPolicy: actionPolicy,
                existingID: existingID
            )
        }

        // 3. Direct raw text (Xray JSON / Clash YAML / Surge .list / Base64 encoded rules)
        let cleanName = preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? tr("导入的分流规则集")
            : preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await parseRuleContent(
            trimmed,
            name: cleanName,
            sourceURL: nil,
            defaultAction: defaultAction,
            actionPolicy: actionPolicy,
            existingID: existingID
        )
    }

    public static func refreshRemoteRuleSet(_ existing: ExternalRoutingRuleSet) async throws -> ExternalRoutingRuleSet {
        guard let src = existing.sourceURL, let url = URL(string: src) else {
            throw ThirdPartyRoutingImportError.invalidURL(existing.sourceURL ?? "")
        }
        let downloaded = try await downloadRemoteRuleText(from: url)
        var refreshed = try await parseRuleContent(
            downloaded,
            name: existing.name,
            sourceURL: src,
            defaultAction: existing.defaultAction,
            actionPolicy: existing.actionPolicy,
            existingID: existing.id
        )
        refreshed.isEnabled = existing.isEnabled
        return refreshed
    }

    // MARK: - Quick Scheme URL Handler

    private static func importFromQuickSchemeURL(
        _ url: URL,
        preferredName: String,
        fallbackAction: RouteAction,
        fallbackPolicy: ExternalRuleActionPolicy,
        existingID: UUID?
    ) async throws -> ExternalRoutingRuleSet {
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = comps?.queryItems ?? []

        let queryName = items.first(where: { ["name", "remarks", "title"].contains($0.name.lowercased()) })?.value ?? ""
        let resolvedName = !preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
            : (!queryName.isEmpty ? queryName : (url.fragment?.removingPercentEncoding ?? ""))

        let resolvedAction: RouteAction = {
            if let rawAct = items.first(where: { ["action", "target", "outbound"].contains($0.name.lowercased()) })?.value?.lowercased() {
                if let exact = RouteAction(rawValue: rawAct) { return exact }
                return classifyTargetGroup(rawAct, fallback: fallbackAction)
            }
            return fallbackAction
        }()

        let resolvedPolicy: ExternalRuleActionPolicy = {
            if let rawPol = items.first(where: { $0.name.lowercased() == "policy" })?.value,
               let exact = ExternalRuleActionPolicy(rawValue: rawPol) {
                return exact
            }
            return fallbackPolicy
        }()

        if let remoteURLStr = items.first(where: { ["url", "src", "config"].contains($0.name.lowercased()) })?.value,
           let remoteURL = URL(string: remoteURLStr) {
            let text = try await downloadRemoteRuleText(from: remoteURL)
            let finalName = resolvedName.isEmpty ? inferRuleSetName(from: remoteURL) : resolvedName
            return try await parseRuleContent(
                text,
                name: finalName,
                sourceURL: remoteURLStr,
                defaultAction: resolvedAction,
                actionPolicy: resolvedPolicy,
                existingID: existingID
            )
        }

        if let b64Payload = items.first(where: { ["data", "content", "rules", "base64"].contains($0.name.lowercased()) })?.value,
           let decoded = decodeBase64Flexible(b64Payload) {
            let finalName = resolvedName.isEmpty ? tr("快捷链接分流规则") : resolvedName
            return try await parseRuleContent(
                decoded,
                name: finalName,
                sourceURL: nil,
                defaultAction: resolvedAction,
                actionPolicy: resolvedPolicy,
                existingID: existingID
            )
        }

        // Also support `xray://routing/<base64>`
        let pathToken = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !pathToken.isEmpty, let decoded = decodeBase64Flexible(pathToken) {
            let finalName = resolvedName.isEmpty ? tr("快捷链接分流规则") : resolvedName
            return try await parseRuleContent(
                decoded,
                name: finalName,
                sourceURL: nil,
                defaultAction: resolvedAction,
                actionPolicy: resolvedPolicy,
                existingID: existingID
            )
        }

        throw ThirdPartyRoutingImportError.invalidURL(url.absoluteString)
    }

    // MARK: - Multi-Format Rule Parser (Xray JSON / Sing-box JSON / Clash YAML / Surge .list)

    public static func parseRuleContent(
        _ rawText: String,
        name: String,
        sourceURL: String?,
        defaultAction: RouteAction,
        actionPolicy: ExternalRuleActionPolicy,
        existingID: UUID? = nil
    ) async throws -> ExternalRoutingRuleSet {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }

        // Unwrap single-blob Base64 if the remote endpoint or clipboard Base64-encoded the rule list
        if !text.contains("\n") && !text.hasPrefix("{") && !text.hasPrefix("["),
           let decoded = decodeBase64Flexible(text),
           (decoded.contains("\n") || decoded.hasPrefix("{") || decoded.hasPrefix("[")) {
            text = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var acc = RuleAccumulator()
        var detectedFormat: ExternalRoutingFormat?

        // 1. Try JSON formats (Xray routing / full Xray JSON / V2RayN rule array / Sing-box Rule-Set JSON)
        if (text.hasPrefix("{") || text.hasPrefix("[")),
           let data = text.data(using: .utf8),
           let jsonObj = try? JSONSerialization.jsonObject(with: data) {
            detectedFormat = parseJSONRules(jsonObj, defaultAction: defaultAction, into: &acc)
        }

        // 2. Otherwise try Clash YAML (`rules:` + `rule-providers:` or `payload:`) and Surge / Shadowrocket `.list` / `.conf`
        if detectedFormat == nil {
            detectedFormat = await parseYAMLOrListRules(text, defaultAction: defaultAction, into: &acc)
        }

        guard let format = detectedFormat else {
            throw ThirdPartyRoutingImportError.unrecognizedFormat
        }
        guard acc.totalCount > 0 else {
            throw ThirdPartyRoutingImportError.noValidRulesFound
        }

        return ExternalRoutingRuleSet(
            id: existingID ?? UUID(),
            name: name,
            format: format,
            sourceURL: sourceURL,
            defaultAction: defaultAction,
            actionPolicy: actionPolicy,
            isEnabled: true,
            updatedAt: Date(),
            proxyDomains: acc.proxyDomains,
            directDomains: acc.directDomains,
            blockDomains: acc.blockDomains,
            proxyIPs: acc.proxyIPs,
            directIPs: acc.directIPs,
            blockIPs: acc.blockIPs,
            portRules: acc.portRules,
            suggestedDomainStrategy: acc.suggestedDomainStrategy
        )
    }

    // MARK: - JSON Parser (Xray / V2RayN / Sing-box Rule-Set)

    private static func parseJSONRules(
        _ jsonObj: Any,
        defaultAction: RouteAction,
        into acc: inout RuleAccumulator
    ) -> ExternalRoutingFormat? {
        if let dict = jsonObj as? [String: Any] {
            // Case A: Full Xray config `{ "routing": { "domainStrategy": "...", "rules": [...] } }`
            if let routingDict = dict["routing"] as? [String: Any],
               let rulesArr = routingDict["rules"] as? [[String: Any]] {
                if let ds = routingDict["domainStrategy"] as? String, ["AsIs", "IPIfNonMatch", "IPOnDemand"].contains(ds) {
                    acc.suggestedDomainStrategy = ds
                }
                parseXrayRulesArray(rulesArr, defaultAction: defaultAction, into: &acc)
                return .xrayRouting
            }

            // Case B: Sing-box source rule-set `{ "version": 1|2|3, "rules": [ { "domain_suffix": [...] } ] }`
            if dict["version"] != nil, let rulesArr = dict["rules"] as? [[String: Any]] {
                parseSingboxRuleSetArray(rulesArr, defaultAction: defaultAction, into: &acc)
                if acc.totalCount > 0 {
                    return .jsonRuleSet
                }
            }

            // Case C: Standalone Xray `routing` dict `{ "domainStrategy": "...", "rules": [...] }`
            if let rulesArr = dict["rules"] as? [[String: Any]] {
                if let ds = dict["domainStrategy"] as? String, ["AsIs", "IPIfNonMatch", "IPOnDemand"].contains(ds) {
                    acc.suggestedDomainStrategy = ds
                }
                // Detect whether entries use structured rule-set keys (`domain_suffix`, `ip_cidr`) or Xray keys (`domain`, `ip`, `outboundTag`)
                let looksLikeSingbox = rulesArr.contains {
                    $0["domain_suffix"] != nil || $0["domain_keyword"] != nil || $0["ip_cidr"] != nil
                }
                if looksLikeSingbox {
                    parseSingboxRuleSetArray(rulesArr, defaultAction: defaultAction, into: &acc)
                    return .jsonRuleSet
                } else {
                    parseXrayRulesArray(rulesArr, defaultAction: defaultAction, into: &acc)
                    return .xrayRouting
                }
            }
        } else if let rulesArr = jsonObj as? [[String: Any]] {
            parseXrayRulesArray(rulesArr, defaultAction: defaultAction, into: &acc)
            return .xrayRouting
        }
        return nil
    }

    private static func parseXrayRulesArray(
        _ rulesArr: [[String: Any]],
        defaultAction: RouteAction,
        into acc: inout RuleAccumulator
    ) {
        for rule in rulesArr {
            if let enabled = rule["enabled"] as? Bool, !enabled {
                continue
            }
            // Skip internal DNS-hijack / API / loopback inbound-only rules when importing a full Xray config
            if let outTag = (rule["outboundTag"] as? String)?.lowercased(),
               ["dnsout", "dns-out", "api"].contains(outTag) {
                continue
            }

            let rawTag = (rule["outboundTag"] as? String) ?? (rule["balancerTag"] as? String) ?? ""
            let action = rawTag.isEmpty ? defaultAction : classifyTargetGroup(rawTag, fallback: defaultAction)

            let domains = (rule["domain"] as? [String]) ?? []
            let ips = (rule["ip"] as? [String]) ?? []

            let rawPort: String? = {
                if let pStr = rule["port"] as? String, !pStr.trimmingCharacters(in: .whitespaces).isEmpty {
                    return pStr
                }
                if let pInt = rule["port"] as? Int, pInt > 0 {
                    return String(pInt)
                }
                return nil
            }()

            if let rawPort {
                acc.addPortRule(ports: rawPort, domains: domains, ips: ips, action: action)
            } else {
                for d in domains { acc.addDomain(d, action: action) }
                for ip in ips { acc.addIP(ip, action: action) }
            }
        }
    }

    private static func parseSingboxRuleSetArray(
        _ rulesArr: [[String: Any]],
        defaultAction: RouteAction,
        into acc: inout RuleAccumulator
    ) {
        func extractStrings(_ val: Any?) -> [String] {
            if let arr = val as? [String] { return arr }
            if let single = val as? String { return [single] }
            return []
        }

        for item in rulesArr {
            let act: RouteAction = {
                if let out = item["outbound"] as? String, !out.isEmpty {
                    return classifyTargetGroup(out, fallback: defaultAction)
                }
                return defaultAction
            }()

            for d in extractStrings(item["domain"]) {
                acc.addDomain("full:\(d)", action: act)
            }
            for s in extractStrings(item["domain_suffix"]) {
                let trimmed = s.hasPrefix(".") ? String(s.dropFirst()) : s
                acc.addDomain("domain:\(trimmed)", action: act)
            }
            for k in extractStrings(item["domain_keyword"]) {
                acc.addDomain("keyword:\(k)", action: act)
            }
            for r in extractStrings(item["domain_regex"]) {
                acc.addDomain("regexp:\(r)", action: act)
            }
            for gs in extractStrings(item["geosite"]) {
                acc.addDomain("geosite:\(gs)", action: act)
            }
            for cidr in extractStrings(item["ip_cidr"]) {
                acc.addIP(cidr, action: act)
            }
            for gi in extractStrings(item["geoip"]) {
                acc.addIP("geoip:\(gi)", action: act)
            }
        }
    }

    // MARK: - Clash YAML & Surge / Shadowrocket / Quantumult X `.list` / `.conf` Parser

    private static func parseYAMLOrListRules(
        _ text: String,
        defaultAction: RouteAction,
        into acc: inout RuleAccumulator
    ) async -> ExternalRoutingFormat? {
        let lines = text.components(separatedBy: .newlines)

        // Pre-scan Clash `rule-providers:` section if present in a full Clash YAML config
        let providerURLs = extractClashRuleProviderURLs(from: lines)

        var sawClashHeader = false
        var insideClashSection = false
        var insideConfRuleSection = false
        let hasConfSections = lines.contains {
            let t = $0.trimmingCharacters(in: .whitespaces)
            return t.caseInsensitiveCompare("[Rule]") == .orderedSame
        }

        var pendingProviderFetches: [(url: String, action: RouteAction)] = []

        for rawLine in lines {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("//") || line.hasPrefix(";") {
                continue
            }

            if hasConfSections {
                if line.hasPrefix("[") && line.hasSuffix("]") {
                    insideConfRuleSection = (line.caseInsensitiveCompare("[Rule]") == .orderedSame)
                    continue
                }
                if !insideConfRuleSection {
                    continue
                }
            }

            let lower = line.lowercased()
            if lower == "payload:" || lower == "rules:" {
                sawClashHeader = true
                insideClashSection = true
                continue
            }

            // If we were inside `rules:` or `payload:` in a multi-section Clash YAML and hit another top-level YAML key, exit section
            if sawClashHeader && insideClashSection && !rawLine.hasPrefix(" ") && !rawLine.hasPrefix("\t") && !line.hasPrefix("-") {
                if line.contains(":") && !line.contains(",") {
                    insideClashSection = false
                    continue
                }
            }

            if sawClashHeader && !insideClashSection {
                continue
            }

            // Strip YAML list bullet `- ` and surrounding single/double quotes
            if line.hasPrefix("-") {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            // Strip trailing inline comments ` # ...`
            if let commentRange = line.range(of: " #") {
                line = String(line[..<commentRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            line = stripSurroundingQuotes(line)
            guard !line.isEmpty else { continue }

            // Parse comma-separated rule (`TYPE,VALUE[,TARGET][,OPTIONS]`)
            if line.contains(",") {
                let parts = line.split(separator: ",", omittingEmptySubsequences: false).map {
                    stripSurroundingQuotes($0.trimmingCharacters(in: .whitespaces))
                }
                guard parts.count >= 2 else { continue }
                let kind = parts[0].uppercased()
                let value = parts[1]
                let action = resolveRuleTargetFromParts(parts, startIndex: 2, fallback: defaultAction)

                switch kind {
                case "DOMAIN", "HOST":
                    acc.addDomain("full:\(value)", action: action)
                case "DOMAIN-SUFFIX", "HOST-SUFFIX":
                    acc.addDomain("domain:\(value)", action: action)
                case "DOMAIN-KEYWORD", "HOST-KEYWORD":
                    acc.addDomain("keyword:\(value)", action: action)
                case "DOMAIN-REGEX":
                    acc.addDomain("regexp:\(value)", action: action)
                case "HOST-WILDCARD":
                    let cleaned = value.replacingOccurrences(of: "*.", with: "")
                    acc.addDomain("domain:\(cleaned)", action: action)
                case "GEOSITE":
                    acc.addDomain("geosite:\(value.lowercased())", action: action)
                case "GEOIP":
                    acc.addIP("geoip:\(value.lowercased())", action: action)
                case "IP-CIDR", "IP-CIDR6", "IP6-CIDR":
                    acc.addIP(value, action: action)
                case "DST-PORT":
                    acc.addPortRule(ports: value, action: action)
                case "RULE-SET":
                    if let pURL = providerURLs[value], pendingProviderFetches.count < 12 {
                        pendingProviderFetches.append((url: pURL, action: action))
                    }
                default:
                    break
                }
                continue
            }

            // Plain single-token payload item (`+.google.com`, `.google.com`, `||ads.example.com^`, `1.1.1.0/24`, `domain:x`, `example.com`)
            if line.hasPrefix("||") {
                let adDomain = line
                    .dropFirst(2)
                    .split(separator: "^")
                    .first
                    .map(String.init) ?? ""
                if !adDomain.isEmpty && !adDomain.contains("/") && !adDomain.contains("*") {
                    acc.addDomain("domain:\(adDomain)", action: defaultAction)
                }
                continue
            }

            // Strip trailing domain-list-community attribute tags (` @cn`, ` @ads`)
            if let attrRange = line.range(of: " @") {
                line = String(line[..<attrRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            if line.lowercased().hasPrefix("include:") {
                let inc = String(line.dropFirst("include:".count)).trimmingCharacters(in: .whitespaces)
                if !inc.isEmpty {
                    acc.addDomain("geosite:\(inc)", action: defaultAction)
                }
                continue
            }

            if line.hasPrefix("+.") {
                acc.addDomain("domain:\(line.dropFirst(2))", action: defaultAction)
            } else if line.hasPrefix(".") {
                acc.addDomain("domain:\(line.dropFirst())", action: defaultAction)
            } else if line.lowercased().hasPrefix("domain:")
                || line.lowercased().hasPrefix("full:")
                || line.lowercased().hasPrefix("keyword:")
                || line.lowercased().hasPrefix("regexp:")
                || line.lowercased().hasPrefix("geosite:") {
                acc.addDomain(line, action: defaultAction)
            } else if line.lowercased().hasPrefix("geoip:") || looksLikeIPOrCIDR(line) {
                acc.addIP(line, action: defaultAction)
            } else if looksLikeDomainName(line) {
                acc.addDomain("domain:\(line)", action: defaultAction)
            }
        }

        // Fetch any referenced Clash `rule-providers` in parallel (bounded to 12 providers, 8s timeout each)
        if !pendingProviderFetches.isEmpty {
            let fetchedPayloads = await withTaskGroup(of: (String, RouteAction)?.self) { group in
                for item in pendingProviderFetches {
                    group.addTask {
                        guard let u = URL(string: item.url),
                              let text = try? await downloadRemoteRuleText(from: u, timeoutSeconds: 8) else {
                            return nil
                        }
                        return (text, item.action)
                    }
                }
                var results: [(String, RouteAction)] = []
                for await res in group {
                    if let res { results.append(res) }
                }
                return results
            }
            for (subText, subAct) in fetchedPayloads {
                _ = await parseYAMLOrListRules(subText, defaultAction: subAct, into: &acc)
            }
        }

        guard acc.totalCount > 0 else { return nil }
        return sawClashHeader ? .clashRules : .surgeRuleList
    }

    private static func extractClashRuleProviderURLs(from lines: [String]) -> [String: String] {
        var result: [String: String] = [:]
        var inProviders = false
        var currentProviderName: String?

        for raw in lines {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            if !raw.hasPrefix(" ") && !raw.hasPrefix("\t") {
                inProviders = (trimmed.lowercased() == "rule-providers:")
                currentProviderName = nil
                continue
            }
            guard inProviders else { continue }

            let indentCount = raw.prefix(while: { $0 == " " || $0 == "\t" }).count
            if indentCount <= 3 && trimmed.hasSuffix(":") && !trimmed.lowercased().hasPrefix("url:") {
                currentProviderName = stripSurroundingQuotes(String(trimmed.dropLast()))
            } else if let currentProviderName, trimmed.lowercased().hasPrefix("url:") {
                var urlVal = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                if let commentRange = urlVal.range(of: " #") {
                    urlVal = String(urlVal[..<commentRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
                urlVal = stripSurroundingQuotes(urlVal)
                if urlVal.lowercased().hasPrefix("http://") || urlVal.lowercased().hasPrefix("https://") {
                    result[currentProviderName] = urlVal
                }
            }
        }
        return result
    }

    // MARK: - Effective Action Bucket Resolution (for Compiler & Route Sandbox)

    public static func resolveEffectiveBuckets(for ruleSet: ExternalRoutingRuleSet) -> (
        proxyDomains: [String],
        directDomains: [String],
        blockDomains: [String],
        proxyIPs: [String],
        directIPs: [String],
        blockIPs: [String],
        portRules: [ExternalPortRouteRule]
    ) {
        switch ruleSet.actionPolicy {
        case .followRuleOrDefault:
            return (
                ruleSet.proxyDomains,
                ruleSet.directDomains,
                ruleSet.blockDomains,
                ruleSet.proxyIPs,
                ruleSet.directIPs,
                ruleSet.blockIPs,
                ruleSet.portRules
            )
        case .forceProxy:
            let allD = ruleSet.proxyDomains + ruleSet.directDomains + ruleSet.blockDomains
            let allI = ruleSet.proxyIPs + ruleSet.directIPs + ruleSet.blockIPs
            let allP = ruleSet.portRules.map { ExternalPortRouteRule(ports: $0.ports, domains: $0.domains, ips: $0.ips, action: .proxy) }
            return (allD, [], [], allI, [], [], allP)
        case .forceDirect:
            let allD = ruleSet.proxyDomains + ruleSet.directDomains + ruleSet.blockDomains
            let allI = ruleSet.proxyIPs + ruleSet.directIPs + ruleSet.blockIPs
            let allP = ruleSet.portRules.map { ExternalPortRouteRule(ports: $0.ports, domains: $0.domains, ips: $0.ips, action: .direct) }
            return ([], allD, [], [], allI, [], allP)
        case .forceBlock:
            let allD = ruleSet.proxyDomains + ruleSet.directDomains + ruleSet.blockDomains
            let allI = ruleSet.proxyIPs + ruleSet.directIPs + ruleSet.blockIPs
            let allP = ruleSet.portRules.map { ExternalPortRouteRule(ports: $0.ports, domains: $0.domains, ips: $0.ips, action: .block) }
            return ([], [], allD, [], [], allI, allP)
        }
    }

    // MARK: - Token Sanitization & Target Classification

    private static func resolveRuleTargetFromParts(
        _ parts: [String],
        startIndex: Int,
        fallback: RouteAction
    ) -> RouteAction {
        guard parts.count > startIndex else { return fallback }
        let optionTokens: Set<String> = ["no-resolve", "force-remote-dns", "pre-matching", "extended-matching"]
        for idx in startIndex..<parts.count {
            let candidate = parts[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            if candidate.isEmpty || optionTokens.contains(candidate.lowercased()) {
                continue
            }
            return classifyTargetGroup(candidate, fallback: fallback)
        }
        return fallback
    }

    public static func classifyTargetGroup(_ rawTarget: String, fallback: RouteAction) -> RouteAction {
        let lower = rawTarget.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.isEmpty { return fallback }

        if lower == "direct"
            || lower == "freedom"
            || lower.contains("direct")
            || lower.contains("直连")
            || lower.contains("本地")
            || lower == "cn"
            || lower.contains("domestic") {
            return .direct
        }

        if lower == "block"
            || lower == "blackhole"
            || lower == "reject"
            || lower == "reject-drop"
            || lower == "drop"
            || lower.contains("reject")
            || lower.contains("block")
            || lower.contains("adblock")
            || lower.contains("hijack")
            || lower.contains("拦截")
            || lower.contains("阻断")
            || lower.contains("广告")
            || lower.contains("屏蔽") {
            return .block
        }

        return .proxy
    }

    fileprivate static func sanitizeXrayDomainToken(_ raw: String) -> String? {
        var token = stripSurroundingQuotes(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !token.isEmpty else { return nil }

        let lower = token.lowercased()
        if lower.hasPrefix("geosite:") {
            let cat = String(token.dropFirst(8)).trimmingCharacters(in: .whitespaces)
            guard !cat.isEmpty, !cat.contains(" ") else { return nil }
            return "geosite:\(cat.lowercased())"
        }
        if lower.hasPrefix("regexp:") {
            let expr = String(token.dropFirst(7))
            guard !expr.isEmpty, (try? NSRegularExpression(pattern: expr)) != nil else { return nil }
            return "regexp:\(expr)"
        }
        if lower.hasPrefix("keyword:") {
            let kw = String(token.dropFirst(8)).trimmingCharacters(in: .whitespaces)
            guard !kw.isEmpty, !kw.contains(" ") else { return nil }
            return "keyword:\(kw.lowercased())"
        }
        if lower.hasPrefix("full:") {
            var host = String(token.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if host.hasPrefix(".") { host.removeFirst() }
            guard looksLikeDomainName(host) else { return nil }
            return "full:\(host.lowercased())"
        }
        if lower.hasPrefix("domain:") {
            var host = String(token.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            if host.hasPrefix("+.") { host.removeFirst(2) }
            else if host.hasPrefix(".") { host.removeFirst() }
            guard looksLikeDomainName(host) else { return nil }
            return "domain:\(host.lowercased())"
        }

        if token.hasPrefix("+.") { token.removeFirst(2) }
        else if token.hasPrefix(".") { token.removeFirst() }
        guard looksLikeDomainName(token) else { return nil }
        return "domain:\(token.lowercased())"
    }

    fileprivate static func sanitizeXrayIPToken(_ raw: String) -> String? {
        let token = stripSurroundingQuotes(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !token.isEmpty else { return nil }

        if token.lowercased().hasPrefix("geoip:") {
            let code = String(token.dropFirst(6)).trimmingCharacters(in: .whitespaces).lowercased()
            guard !code.isEmpty, code.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
                return nil
            }
            return "geoip:\(code)"
        }

        guard looksLikeIPOrCIDR(token) else { return nil }
        return token
    }

    fileprivate static func sanitizePortSpec(_ raw: String) -> String? {
        let cleaned = raw.replacingOccurrences(of: " ", with: "")
        guard !cleaned.isEmpty else { return nil }
        let parts = cleaned.split(separator: ",")
        for part in parts {
            let rangeBounds = part.split(separator: "-")
            if rangeBounds.count == 1 {
                guard let p = Int(rangeBounds[0]), (1...65535).contains(p) else { return nil }
            } else if rangeBounds.count == 2 {
                guard let lo = Int(rangeBounds[0]), let hi = Int(rangeBounds[1]),
                      (1...65535).contains(lo), (1...65535).contains(hi), lo <= hi else {
                    return nil
                }
            } else {
                return nil
            }
        }
        return cleaned
    }

    private static func looksLikeDomainName(_ candidate: String) -> Bool {
        guard !candidate.isEmpty,
              candidate.count <= 253,
              candidate.contains("."),
              !looksLikeIPOrCIDR(candidate) else {
            return false
        }
        return candidate.allSatisfy { ch in
            ch.isLetter || ch.isNumber || ch == "." || ch == "-" || ch == "_"
        }
    }

    private static func looksLikeIPOrCIDR(_ candidate: String) -> Bool {
        let parts = candidate.split(separator: "/", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count) else { return false }
        let ipPart = String(parts[0])
        var v4 = in_addr()
        var v6 = in6_addr()
        let isV4 = inet_pton(AF_INET, ipPart, &v4) == 1
        let isV6 = !isV4 && inet_pton(AF_INET6, ipPart, &v6) == 1
        guard isV4 || isV6 else { return false }
        if parts.count == 2 {
            guard let prefix = Int(parts[1]) else { return false }
            if isV4 && !(0...32).contains(prefix) { return false }
            if isV6 && !(0...128).contains(prefix) { return false }
        }
        return true
    }

    private static func stripSurroundingQuotes(_ s: String) -> String {
        var out = s
        if (out.hasPrefix("\"") && out.hasSuffix("\"")) || (out.hasPrefix("'") && out.hasSuffix("'")) {
            if out.count >= 2 {
                out.removeFirst()
                out.removeLast()
            }
        }
        return out
    }

    private static func decodeBase64Flexible(_ raw: String) -> String? {
        var normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = normalized.count % 4
        if rem > 0 {
            normalized.append(String(repeating: "=", count: 4 - rem))
        }
        guard let data = Data(base64Encoded: normalized, options: [.ignoreUnknownCharacters]),
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    private static func inferRuleSetName(from url: URL) -> String {
        let last = url.deletingPathExtension().lastPathComponent
        if !last.isEmpty && last.lowercased() != "index" && last.lowercased() != "rules" {
            return last
        }
        return url.host ?? tr("远程分流规则集")
    }

    private static func downloadRemoteRuleText(from url: URL, timeoutSeconds: TimeInterval = 18) async throws -> String {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeoutSeconds)
        request.setValue("SuperRay/\(SuperRayConstants.appVersion)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ThirdPartyRoutingImportError.downloadFailed(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ThirdPartyRoutingImportError.downloadFailed("HTTP \(http.statusCode)")
        }
        guard !data.isEmpty, let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            throw ThirdPartyRoutingImportError.downloadFailed(tr("返回内容为空或编码不受支持"))
        }
        return text
    }
}
