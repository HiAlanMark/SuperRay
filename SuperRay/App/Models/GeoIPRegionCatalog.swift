import Foundation

public enum GeoIPContinentGroup: String, CaseIterable, Identifiable, Sendable {
    case all
    case selected
    case asiaPacific
    case europe
    case americas
    case middleEastAfrica

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: return tr("全部")
        case .selected: return tr("已选")
        case .asiaPacific: return tr("亚太")
        case .europe: return tr("欧洲")
        case .americas: return tr("美洲")
        case .middleEastAfrica: return tr("中东与非洲")
        }
    }
}

public struct GeoIPRegionItem: Identifiable, Equatable, Hashable, Sendable {
    public let code: String
    public let zhHansName: String
    public let englishName: String
    public let continent: GeoIPContinentGroup
    fileprivate let searchIndex: String

    public var id: String { code }

    /// Dynamically localized country/region name matching the active app language.
    public var localizedName: String {
        GeoIPRegionCatalog.displayName(for: code)
    }

    public var secondaryDisplayLabel: String {
        let lang = AppLanguageCenter.shared.activeLanguageCode
        if lang == "en" {
            return geoipToken
        }
        return englishName
    }

    public var geoipToken: String {
        "geoip:\(code.lowercased())"
    }

    public func matches(_ rawQuery: String) -> Bool {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return true }
        if searchIndex.contains(query) {
            return true
        }
        return localizedName.lowercased().contains(query)
    }
}

/// Complete verified GeoIP country & region catalog backed by bundled `geoip.dat` (250 regions).
public enum GeoIPRegionCatalog {
    /// Optional quick-pick suggestions shown when selecting regions (never pre-selected).
    public static let suggestedCodes: [String] = [
        "US", "JP", "SG", "HK", "TW", "KR", "GB", "DE", "CN", "CA", "AU", "NL",
    ]

    public static let allRegions: [GeoIPRegionItem] = {
        let zhLocale = Locale(identifier: "zh_Hans")
        let enLocale = Locale(identifier: "en_US")

        return verifiedGeoIPCodes.map { code in
            let zhName = customZhHansAliases[code]?.display
                ?? zhLocale.localizedString(forRegionCode: code)
                ?? code
            let enName = enLocale.localizedString(forRegionCode: code) ?? code
            let extraKeywords = customZhHansAliases[code]?.keywords ?? ""
            let continent = continentForCode(code)
            let searchIndex = "\(code) geoip:\(code) \(zhName) \(enName) \(extraKeywords)".lowercased()

            return GeoIPRegionItem(
                code: code,
                zhHansName: zhName,
                englishName: enName,
                continent: continent,
                searchIndex: searchIndex
            )
        }
    }()

    public static func sortedRegionsForActiveLanguage() -> [GeoIPRegionItem] {
        let locale = AppLanguageCenter.shared.activeLocale
        return allRegions.sorted { lhs, rhs in
            lhs.localizedName.compare(
                rhs.localizedName,
                options: [.caseInsensitive, .diacriticInsensitive],
                range: nil,
                locale: locale
            ) == .orderedAscending
        }
    }

    private static let regionByCode: [String: GeoIPRegionItem] = {
        Dictionary(uniqueKeysWithValues: allRegions.map { ($0.code, $0) })
    }()

    private static let isoAliasMap: [String: String] = [
        "UK": "GB",
        "EL": "GR",
        "FX": "FR",
        "TP": "TL",
        "SU": "RU",
    ]

    /// Normalizes raw GeoIP / ISO country tokens (e.g. `"geoip:jp"`, `" uk "`, `"US\n"`) to canonical uppercase ISO 3166-1 alpha-2 codes.
    public static func canonicalCode(_ raw: String) -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "GEOIP:", with: "", options: [.caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        return isoAliasMap[cleaned] ?? cleaned
    }

    /// Parses comma/semicolon/whitespace-separated GeoIP expressions into deduplicated valid region codes.
    public static func extractCodes(from rawExpression: String) -> [String] {
        let parts = rawExpression
            .components(separatedBy: CharacterSet(charactersIn: ",，;；\n\t "))
            .filter { !$0.isEmpty }
        return normalizeCodes(parts)
    }

    public static func item(for code: String) -> GeoIPRegionItem? {
        regionByCode[canonicalCode(code)]
    }

    public static func displayName(for code: String) -> String {
        let upper = canonicalCode(code)
        let activeLang = AppLanguageCenter.shared.activeLanguageCode
        switch activeLang {
        case "zh-Hans":
            return regionByCode[upper]?.zhHansName ?? upper
        case "zh-Hant":
            if let hantAlias = customZhHantAliases[upper] {
                return hantAlias
            }
            return AppLanguageCenter.shared.activeLocale.localizedString(forRegionCode: upper)
                ?? regionByCode[upper]?.zhHansName
                ?? upper
        case "en":
            if upper == "CN" { return "Mainland China" }
            return regionByCode[upper]?.englishName ?? upper
        default:
            return AppLanguageCenter.shared.activeLocale.localizedString(forRegionCode: upper)
                ?? regionByCode[upper]?.englishName
                ?? upper
        }
    }

    public static func normalizeCodes(_ codes: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in codes {
            let upper = canonicalCode(raw)
            guard !upper.isEmpty, regionByCode[upper] != nil, !seen.contains(upper) else { continue }
            seen.insert(upper)
            result.append(upper)
        }
        return result
    }

    public static func formatSummary(for codes: [String], maxNames: Int = 3) -> String {
        let clean = normalizeCodes(codes)
        guard !clean.isEmpty else { return tr("未选择地区") }
        let names = clean.prefix(maxNames).map { displayName(for: $0) }
        let lang = AppLanguageCenter.shared.activeLanguageCode
        let separator = (lang.hasPrefix("zh") || lang == "ja") ? "、" : ", "
        let joined = names.joined(separator: separator)
        if clean.count > maxNames {
            return trFormat("%@ 等 %d 个地区", joined, clean.count)
        }
        return joined
    }

    private static let customZhHansAliases: [String: (display: String, keywords: String)] = [
        "CN": ("中国大陆", "中国 大陆 mainland china zhongguo"),
        "HK": ("中国香港", "香港 hong kong hk xianggang"),
        "MO": ("中国澳门", "澳门 macao macau aomen"),
        "TW": ("中国台湾", "台湾 taiwan tw taipei"),
        "US": ("美国", "美国 usa america united states meiguo"),
        "JP": ("日本", "日本 japan tokyo osaka riben"),
        "SG": ("新加坡", "新加坡 singapore xinjiapo"),
        "KR": ("韩国", "韩国 korea seoul hanguo"),
        "GB": ("英国", "英国 uk britain england london yingguo"),
        "DE": ("德国", "德国 germany frankfurt deguo"),
        "AE": ("阿联酋", "阿拉伯联合酋长国 uae dubai alianqiu"),
        "RU": ("俄罗斯", "俄罗斯 russia moscow eluosi"),
    ]

    private static let customZhHantAliases: [String: String] = [
        "CN": "中國大陸",
        "HK": "中國香港",
        "MO": "中國澳門",
        "TW": "中國台灣",
        "US": "美國",
        "AE": "阿聯酋",
    ]

    // MARK: - Verified 250 ISO 3166-1 alpha-2 codes present in bundled geoip.dat

    public static let verifiedGeoIPCodes: [String] = [
        "AD", "AE", "AF", "AG", "AI", "AL", "AM", "AO", "AQ", "AR",
        "AS", "AT", "AU", "AW", "AX", "AZ", "BA", "BB", "BD", "BE",
        "BF", "BG", "BH", "BI", "BJ", "BL", "BM", "BN", "BO", "BQ",
        "BR", "BS", "BT", "BV", "BW", "BY", "BZ", "CA", "CC", "CD",
        "CF", "CG", "CH", "CI", "CK", "CL", "CM", "CN", "CO", "CR",
        "CU", "CV", "CW", "CX", "CY", "CZ", "DE", "DJ", "DK", "DM",
        "DO", "DZ", "EC", "EE", "EG", "EH", "ER", "ES", "ET", "FI",
        "FJ", "FK", "FM", "FO", "FR", "GA", "GB", "GD", "GE", "GF",
        "GG", "GH", "GI", "GL", "GM", "GN", "GP", "GQ", "GR", "GS",
        "GT", "GU", "GW", "GY", "HK", "HM", "HN", "HR", "HT", "HU",
        "ID", "IE", "IL", "IM", "IN", "IO", "IQ", "IR", "IS", "IT",
        "JE", "JM", "JO", "JP", "KE", "KG", "KH", "KI", "KM", "KN",
        "KP", "KR", "KW", "KY", "KZ", "LA", "LB", "LC", "LI", "LK",
        "LR", "LS", "LT", "LU", "LV", "LY", "MA", "MC", "MD", "ME",
        "MF", "MG", "MH", "MK", "ML", "MM", "MN", "MO", "MP", "MQ",
        "MR", "MS", "MT", "MU", "MV", "MW", "MX", "MY", "MZ", "NA",
        "NC", "NE", "NF", "NG", "NI", "NL", "NO", "NP", "NR", "NU",
        "NZ", "OM", "PA", "PE", "PF", "PG", "PH", "PK", "PL", "PM",
        "PN", "PR", "PS", "PT", "PW", "PY", "QA", "RE", "RO", "RS",
        "RU", "RW", "SA", "SB", "SC", "SD", "SE", "SG", "SH", "SI",
        "SJ", "SK", "SL", "SM", "SN", "SO", "SR", "SS", "ST", "SV",
        "SX", "SY", "SZ", "TC", "TD", "TF", "TG", "TH", "TJ", "TK",
        "TL", "TM", "TN", "TO", "TR", "TT", "TV", "TW", "TZ", "UA",
        "UG", "UM", "US", "UY", "UZ", "VA", "VC", "VE", "VG", "VI",
        "VN", "VU", "WF", "WS", "XK", "YE", "YT", "ZA", "ZM", "ZW",
    ]

    private static let asiaPacificSet: Set<String> = [
        "AF", "AM", "AS", "AU", "AZ", "BD", "BN", "BT", "CC", "CK",
        "CN", "CX", "FJ", "FM", "GE", "GU", "HK", "HM", "ID", "IN",
        "IO", "JP", "KG", "KH", "KI", "KP", "KR", "KZ", "LA", "LK",
        "MH", "MM", "MN", "MO", "MP", "MV", "MY", "NC", "NF", "NP",
        "NR", "NU", "NZ", "PF", "PG", "PH", "PK", "PN", "PW", "SB",
        "SG", "TH", "TJ", "TK", "TL", "TM", "TO", "TV", "TW", "UM",
        "UZ", "VN", "VU", "WF", "WS",
    ]

    private static let europeSet: Set<String> = [
        "AD", "AL", "AT", "AX", "BA", "BE", "BG", "BY", "CH", "CY",
        "CZ", "DE", "DK", "EE", "ES", "FI", "FO", "FR", "GB", "GG",
        "GI", "GR", "HR", "HU", "IE", "IM", "IS", "IT", "JE", "LI",
        "LT", "LU", "LV", "MC", "MD", "ME", "MK", "MT", "NL", "NO",
        "PL", "PT", "RO", "RS", "RU", "SE", "SI", "SJ", "SK", "SM",
        "TR", "UA", "VA", "XK",
    ]

    private static let americasSet: Set<String> = [
        "AG", "AI", "AR", "AW", "BB", "BL", "BM", "BO", "BQ", "BR",
        "BS", "BV", "BZ", "CA", "CL", "CO", "CR", "CU", "CW", "DM",
        "DO", "EC", "FK", "GD", "GF", "GL", "GP", "GS", "GT", "GY",
        "HN", "HT", "JM", "KN", "KY", "LC", "MF", "MQ", "MS", "MX",
        "NI", "PA", "PE", "PM", "PR", "PY", "SR", "SV", "SX", "TC",
        "TT", "US", "UY", "VC", "VE", "VG", "VI",
    ]

    private static func continentForCode(_ code: String) -> GeoIPContinentGroup {
        if asiaPacificSet.contains(code) { return .asiaPacific }
        if europeSet.contains(code) { return .europe }
        if americasSet.contains(code) { return .americas }
        return .middleEastAfrica
    }
}
