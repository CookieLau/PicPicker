import Foundation
import Observation

/// Manages bilingual localization (English and Simplified Chinese) for PicPicker.
///
/// Looks up strings from `Bundle.module` (`en.lproj` / `zh-Hans.lproj`) based on the
/// selected `AppLanguage`, falling back to English and finally to the key itself.
@Observable
@MainActor
public final class LocalizationManager {
    public static let shared = LocalizationManager()

    /// URL of the bundled macOS `.icns` app icon inside `PicPickerCore`'s resource bundle.
    public nonisolated static var appIconURL: URL? {
        Bundle.module.url(forResource: "AppIcon", withExtension: "icns")
    }

    /// Sentinel value used to detect missing keys in `.strings` tables.
    private nonisolated static let missingSentinel = "\u{0000}__PICPICKER_MISSING_KEY__"

    /// User-selected application language preference.
    public var language: AppLanguage

    public init(language: AppLanguage = .system) {
        self.language = language
    }

    /// The resolved language bundle code (`"en"` or `"zh-Hans"`).
    public var effectiveLanguageCode: String {
        Self.effectiveLanguageCode(for: language)
    }

    /// Resolves a localized string for the current `language`.
    public func t(_ key: String) -> String {
        Self.string(key, language: language)
    }

    /// Resolves a localized format string for the current `language` and formats it with `args`.
    public func t(_ key: String, _ args: CVarArg...) -> String {
        let format = t(key)
        guard !args.isEmpty else { return format }
        let locale = Locale(identifier: effectiveLanguageCode)
        return String(format: format, locale: locale, arguments: args)
    }

    /// Resolves the effective language code (`"en"` or `"zh-Hans"`) for a given `AppLanguage`.
    public nonisolated static func effectiveLanguageCode(for language: AppLanguage) -> String {
        switch language {
        case .english:
            return "en"
        case .simplifiedChinese:
            return "zh-Hans"
        case .system:
            if Locale.preferredLanguages.first?.hasPrefix("zh") == true {
                return "zh-Hans"
            }
            return "en"
        }
    }

    /// Non-MainActor helper to look up a localized string for any `AppLanguage`.
    public nonisolated static func string(_ key: String, language: AppLanguage) -> String {
        let code = effectiveLanguageCode(for: language)

        if let primaryBundle = lprojBundle(forCode: code) {
            let localized = primaryBundle.localizedString(
                forKey: key,
                value: missingSentinel,
                table: "Localizable"
            )
            if localized != missingSentinel {
                return localized
            }
        }

        if code != "en", let fallbackBundle = lprojBundle(forCode: "en") {
            let fallback = fallbackBundle.localizedString(
                forKey: key,
                value: missingSentinel,
                table: "Localizable"
            )
            if fallback != missingSentinel {
                return fallback
            }
        }

        let moduleFallback = Bundle.module.localizedString(
            forKey: key,
            value: missingSentinel,
            table: "Localizable"
        )
        if moduleFallback != missingSentinel {
            return moduleFallback
        }

        return key
    }

    private nonisolated static func lprojBundle(forCode code: String) -> Bundle? {
        if let path = Bundle.module.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        let lowercased = code.lowercased()
        if lowercased != code,
           let path = Bundle.module.path(forResource: lowercased, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return nil
    }
}
