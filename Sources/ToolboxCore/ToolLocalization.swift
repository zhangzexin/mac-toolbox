import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    public func resolved(preferredLanguages: [String]) -> AppLanguage {
        guard self == .system else { return self }
        for preferred in preferredLanguages {
            let language = preferred.lowercased().replacingOccurrences(of: "_", with: "-")
            if language == "zh" || language.hasPrefix("zh-") { return .simplifiedChinese }
            if language == "en" || language.hasPrefix("en-") { return .english }
        }
        return .english
    }
}

public enum ToolLocalization {
    /// English development keys remain readable when a future module has not
    /// supplied a translation, or localized resources are unavailable.
    public static func text(_ key: String, language: AppLanguage, resourceDirectory: URL) -> String {
        let directory = resourceDirectory.appendingPathComponent(language.rawValue + ".lproj")
        return Bundle(url: directory)?.localizedString(forKey: key, value: key, table: "Localizable") ?? key
    }
}
