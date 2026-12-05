import Foundation
import ToolboxCore

@MainActor enum L10n {
    static var defaults = UserDefaults.standard
    static var resourceDirectory = Bundle.main.resourceURL ?? Bundle.main.bundleURL
    static var selection: AppLanguage {
        get { AppLanguage(rawValue: defaults.string(forKey: "app.language") ?? "system") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: "app.language") }
    }
    static var language: AppLanguage { selection.resolved(preferredLanguages: Locale.preferredLanguages) }

    static func text(_ key: String) -> String {
        ToolLocalization.text(key, language: language, resourceDirectory: resourceDirectory)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: Locale(identifier: language.rawValue), arguments: arguments)
    }

    static func deviceName(_ device: ADBDevice) -> String {
        device.model == nil ? text("Android phone") : device.name
    }
}
