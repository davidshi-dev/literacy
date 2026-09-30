import Foundation
import LiteracyDictionary
import LiteracyKit

/// Builds the `KeyboardSession` each time the keyboard appears, so a changed language pair or a
/// changed Full Access setting applies the next time (004-keyboard-translate-and-capture FR-005).
@MainActor
enum KeyboardServices {
    private static var languages: [String: any LearningLanguage] = [:]
    private static var store: VocabularyStore?

    static func makeSession(hasFullAccess: Bool) -> KeyboardSession {
        // Without Full Access the shared settings may be unreachable; the default pair is used then.
        let pair = LanguageSettingsStore(defaults: hasFullAccess ? AppGroup.defaults : .standard).pair
        let language = self.language(pair.learning)
        let translator = AppleTranslator(source: pair.native, target: language.locale, sampleText: "hello")
        return KeyboardSession(language: language, native: pair.native, translator: translator,
                               collector: collector(hasFullAccess: hasFullAccess, language: language, native: pair.native))
    }

    private static func language(_ id: String) -> any LearningLanguage {
        if let loaded = languages[id] { return loaded }
        do {
            let loaded = try LearningLanguages.load(id, dictionary: BundledDictionary.url!)
            languages[id] = loaded
            return loaded
        } catch {
            fatalError("Bundled dictionary missing: \(error)")
        }
    }

    /// Only with Full Access, and only once the app has moved the list into the group: opening the
    /// shared store first would create an empty one there and the old list would never move in.
    private static func collector(hasFullAccess: Bool, language: any LearningLanguage,
                                  native: Locale.Language) -> (any KeyboardCollecting)? {
        guard hasFullAccess,
              FileManager.default.fileExists(atPath: VocabularyStore.groupStoreURL(appGroupID: AppGroup.id).path)
        else { return nil }
        if store == nil { store = try? VocabularyStore.shared(appGroupID: AppGroup.id) }
        return store.map { StoreKeyboardCollector(store: $0, language: language, native: native.minimalIdentifier) }
    }
}
