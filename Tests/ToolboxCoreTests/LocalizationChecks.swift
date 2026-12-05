import Foundation
import ToolboxCore

@MainActor enum LocalizationChecks {
    static let resources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources")

    static let cases: [(String, () throws -> Void)] = [
        ("testSystemLanguageUsesFirstSupportedPreferenceAndEnglishFallback", {
            expectEqual(AppLanguage.system.resolved(preferredLanguages: ["fr-FR", "en-GB", "zh-Hans"]), .english)
            expectEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-CN", "en-US"]), .simplifiedChinese)
            expectEqual(AppLanguage.system.resolved(preferredLanguages: ["de-DE"]), .english)
            expectEqual(AppLanguage.system.resolved(preferredLanguages: []), .english)
        }),
        ("testExplicitLanguageOverridesSystemPreferences", {
            expectEqual(AppLanguage.english.resolved(preferredLanguages: ["zh-Hans"]), .english)
            expectEqual(AppLanguage.simplifiedChinese.resolved(preferredLanguages: ["en-US"]), .simplifiedChinese)
        }),
        ("testBothCatalogsContainSameKeysAndFormatArguments", {
            @MainActor func catalog(_ language: String) throws -> [String: String] {
                let data = try Data(contentsOf: resources.appendingPathComponent(language + ".lproj/Localizable.strings"))
                return try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
            }
            let english = try catalog("en"), chinese = try catalog("zh-Hans")
            expect(english.count > 40)
            expectEqual(Set(english.keys), Set(chinese.keys))
            for key in english.keys {
                expectEqual(english[key], key)
                expect(chinese[key]?.isEmpty == false)
                expectEqual(key.components(separatedBy: "%@").count, chinese[key]!.components(separatedBy: "%@").count)
            }
        }),
        ("testLanguageChangeReturnsTranslatedMenuAndRecordingState", {
            expectEqual(ToolLocalization.text("USB auto mirroring", language: .english, resourceDirectory: resources), "USB auto mirroring")
            expectEqual(ToolLocalization.text("USB auto mirroring", language: .simplifiedChinese, resourceDirectory: resources), "USB 自动投屏")
            expectEqual(ToolLocalization.text("Saving recording…", language: .simplifiedChinese, resourceDirectory: resources), "正在保存录像…")
            expectEqual(ToolLocalization.text("Saving recording…", language: .english, resourceDirectory: resources), "Saving recording…")
            expectEqual(ToolLocalization.text("Future module title", language: .simplifiedChinese, resourceDirectory: resources), "Future module title")
        }),
        ("testLocalizedWindowTitlePreservesLiteralArguments", {
            let phone = ADBDevice(serial: "PHONE; literal", state: .device, usbPath: "1-1", model: nil)
            expectEqual(phone.name, "Android phone")
            for title in ["Android Mirror · Demo phone", "Android 投屏 · 演示手机"] {
                let args = ScrcpyCommand.arguments(for: phone, windowTitle: title)
                expectEqual(Array(args.prefix(4)), ["--serial", phone.serial, "--window-title", title])
            }
        })
    ]
}
