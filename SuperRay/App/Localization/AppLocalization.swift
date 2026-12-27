import Foundation
import SwiftUI

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case english = "en"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"
    case russian = "ru"
    case spanish = "es"
    case french = "fr"

    public var id: String { rawValue }

    /// Native autonym so the user can always recognize their own language regardless of current UI language.
    public var nativeDisplayName: String {
        switch self {
        case .system: return tr("跟随系统")
        case .english: return "English"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .russian: return "Русский"
        case .spanish: return "Español"
        case .french: return "Français"
        }
    }

    public var flagCode: String? {
        switch self {
        case .system: return nil
        case .english: return "US"
        case .zhHans: return "CN"
        case .zhHant: return "HK"
        case .japanese: return "JP"
        case .korean: return "KR"
        case .russian: return "RU"
        case .spanish: return "ES"
        case .french: return "FR"
        }
    }

    /// Matches the user's configured OS / Per-App language (`AppleLanguages` / `Locale.preferredLanguages`).
    /// Any unsupported local language strictly defaults to English (`"en"`).
    public static func resolveSystemLanguageCode(
        from preferredLanguages: [String]? = nil
    ) -> String {
        let candidates = preferredLanguages
            ?? UserDefaults.standard.stringArray(forKey: "AppleLanguages")
            ?? Locale.preferredLanguages
        guard let firstRaw = candidates.first?.trimmingCharacters(in: .whitespacesAndNewlines),
              !firstRaw.isEmpty else {
            return "en"
        }

        let normalized = firstRaw.lowercased().replacingOccurrences(of: "_", with: "-")
        let subtags = normalized.split(separator: "-").map(String.init)
        guard let primaryLang = subtags.first else {
            return "en"
        }

        switch primaryLang {
        case "en":
            return "en"
        case "zh", "yue":
            if subtags.contains("hans") {
                return "zh-Hans"
            }
            if subtags.contains("hant") || subtags.contains("tw") || subtags.contains("hk") || subtags.contains("mo") {
                return "zh-Hant"
            }
            return "zh-Hans"
        case "ja":
            return "ja"
        case "ko":
            return "ko"
        case "ru":
            return "ru"
        case "es":
            return "es"
        case "fr":
            return "fr"
        default:
            return "en"
        }
    }

    public var resolvedLanguageCode: String {
        if self != .system {
            return rawValue
        }
        return Self.resolveSystemLanguageCode()
    }

    public var resolvedLocale: Locale {
        Locale(identifier: resolvedLanguageCode)
    }

    /// Name of this language option rendered in the currently active UI language.
    public var localizedSubtitleInActiveLanguage: String? {
        guard self != .system else { return nil }
        let activeLoc = AppLanguageCenter.shared.activeLocale
        if let desc = activeLoc.localizedString(forIdentifier: rawValue),
           desc.lowercased() != nativeDisplayName.lowercased() {
            return desc
        }
        return nil
    }
}

public final class AppLanguageCenter: @unchecked Sendable {
    public static let shared = AppLanguageCenter()

    private let lock = NSLock()
    private var currentLanguage: AppLanguage = .system
    /// Exact key-value tables loaded directly from `<lang>.lproj/Localizable.strings`
    /// so `NSBundle` never falls back to a previously visited language (e.g. ja -> en).
    private var stringTableCache: [String: [String: String]] = [:]

    private init() {}

    public static let sharedResolvedLanguageDefaultsKey = "superray.resolvedLanguageCode"

    public func setLanguage(_ language: AppLanguage) {
        lock.lock()
        currentLanguage = language
        let resolved = language.resolvedLanguageCode
        lock.unlock()
        UserDefaults(suiteName: SuperRayConstants.appGroupID)?.set(resolved, forKey: Self.sharedResolvedLanguageDefaultsKey)
    }

    public var activeLanguage: AppLanguage {
        lock.lock()
        defer { lock.unlock() }
        return currentLanguage
    }

    public var activeLanguageCode: String {
        activeLanguage.resolvedLanguageCode
    }

    public var activeLocale: Locale {
        Locale(identifier: activeLanguageCode)
    }

    private func loadStringTableLocked(for code: String) -> [String: String] {
        if let cached = stringTableCache[code] {
            return cached
        }
        let candidates = [code, code.lowercased(), code.replacingOccurrences(of: "-", with: "_")]
        for candidate in candidates {
            if let lprojPath = Bundle.main.path(forResource: candidate, ofType: "lproj") {
                let stringsFile = (lprojPath as NSString).appendingPathComponent("Localizable.strings")
                if let dict = NSDictionary(contentsOfFile: stringsFile) as? [String: String] {
                    stringTableCache[code] = dict
                    return dict
                }
            }
        }
        stringTableCache[code] = [:]
        return [:]
    }

    public func translate(_ key: String) -> String {
        guard !key.isEmpty else { return key }
        let code = activeLanguageCode
        if code == "zh-Hans" {
            return key
        }

        lock.lock()
        let table = loadStringTableLocked(for: code)
        let enFallback = code == "en" ? nil : loadStringTableLocked(for: "en")
        lock.unlock()

        if let exact = table[key], !exact.isEmpty {
            return exact
        }
        if let enExact = enFallback?[key], !enExact.isEmpty {
            return enExact
        }
        return key
    }
}

/// Instant deterministic multi-language lookup backed by compiled `Localizable.strings` dictionaries.
@inline(__always)
public func tr(_ key: String) -> String {
    AppLanguageCenter.shared.translate(key)
}

public func trFormat(_ formatKey: String, _ args: CVarArg...) -> String {
    let format = AppLanguageCenter.shared.translate(formatKey)
    return String(format: format, locale: AppLanguageCenter.shared.activeLocale, arguments: args)
}

// MARK: - App-Layer Localized Extensions for Shared & Core Runtime Enums

extension SuperRayConnectionStatus {
    public var localizedTitle: String {
        tr(title)
    }
}

extension TunnelWorkMode {
    public var localizedTitle: String {
        tr(title)
    }

    public var localizedSubtitle: String {
        tr(subtitle)
    }
}

extension OnDemandRuleAction {
    public var localizedTitle: String {
        tr(title)
    }
}

extension NetworkAutomationExecutionStrategy {
    public var localizedTitle: String {
        tr(title)
    }

    public var localizedShortTitle: String {
        tr(shortTitle)
    }

    public var localizedSubtitle: String {
        tr(subtitle)
    }
}

extension NetworkSceneActionKind {
    public var localizedTitle: String {
        tr(title)
    }

    public var localizedShortBadgeTitle: String {
        tr(shortBadgeTitle)
    }
}

extension DetectedPhysicalInterfaceKind {
    public var localizedTitle: String {
        tr(title)
    }
}
