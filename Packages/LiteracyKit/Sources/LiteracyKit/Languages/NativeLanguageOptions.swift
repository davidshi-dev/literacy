import Foundation
import Translation

/// What on-device translation can do; abstracted so the options filter is testable.
public protocol TranslationCatalog: Sendable {
    func supportedLanguages() async -> [Locale.Language]
    func availability(from source: Locale.Language, to target: Locale.Language) async -> TranslationAvailability
}

public struct SystemTranslationCatalog: TranslationCatalog {
    public init() {}

    public func supportedLanguages() async -> [Locale.Language] {
        await LanguageAvailability().supportedLanguages
    }

    public func availability(from source: Locale.Language, to target: Locale.Language) async -> TranslationAvailability {
        AppleTranslator.availability(from: await LanguageAvailability().status(from: source, to: target))
    }
}

/// The native languages the owner can choose for a learning language.
public enum NativeLanguageOptions {
    /// Languages translatable from `learning`, without `learning` itself (same language and
    /// script, so `zh` is dropped for Simplified Chinese but `zh-Hant` stays), by English name.
    public static func load(learning: Locale.Language, catalog: some TranslationCatalog) async -> [Locale.Language] {
        var options: [Locale.Language] = []
        for language in await catalog.supportedLanguages() where !sameLanguage(language, learning) {
            if await catalog.availability(from: learning, to: language) != .unsupported {
                options.append(language)
            }
        }
        return options.sorted { LanguageNames.english($0) < LanguageNames.english($1) }
    }

    static func sameLanguage(_ a: Locale.Language, _ b: Locale.Language) -> Bool {
        let a = Locale.Language(identifier: a.maximalIdentifier), b = Locale.Language(identifier: b.maximalIdentifier)
        return a.languageCode == b.languageCode && a.script == b.script
    }
}

public enum LanguageNames {
    private static let english = Locale(identifier: "en")

    /// The language's name in English, not the phone's language (005-language-selection FR-010).
    public static func english(_ language: Locale.Language) -> String {
        english.localizedString(forIdentifier: language.minimalIdentifier) ?? language.minimalIdentifier
    }

    /// Without region or script ("English", not "English (United Kingdom)"), for short labels.
    public static func englishShort(_ language: Locale.Language) -> String {
        language.languageCode.flatMap { english.localizedString(forLanguageCode: $0.identifier) } ?? self.english(language)
    }
}
