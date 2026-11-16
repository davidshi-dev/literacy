import Foundation
import LiteracyKit
import Observation

/// The chosen learning and native languages, and the loaded learning language.
/// Screens read names from here so nothing in the app says "Chinese" or "English" directly.
@MainActor @Observable
final class LanguageSettings {
    private let store = LanguageSettingsStore(defaults: AppGroup.defaults)
    private(set) var pair: LanguagePair
    private(set) var language: any LearningLanguage
    /// The native language was unsupported and reset to English; shown once in Languages.
    var fellBack: Bool {
        didSet { store.fellBack = fellBack }
    }

    init() throws {
        store.adopt(from: .standard)
        pair = store.pair
        // Neither the app nor the share extension carries a dictionary: both open the keyboard extension's copy,
        // which sits in the app's PlugIns folder (the extension's own bundle is one of its entries).
        let inExtension = Bundle.main.bundleURL.pathExtension == "appex"
        let plugIns = inExtension ? Bundle.main.bundleURL.deletingLastPathComponent() : Bundle.main.builtInPlugInsURL
        guard let dictionary = DictionaryFile.url(inPlugIns: plugIns) else {
            throw CocoaError(.fileNoSuchFile)
        }
        language = try LearningLanguages.load(store.pair.learning, dictionary: dictionary,
                                          sentences: DictionaryFile.sentencesURL(inPlugIns: plugIns))
        fellBack = store.fellBack
    }

    var native: Locale.Language { pair.native }
    var learningName: String { language.displayName }
    var nativeName: String { LanguageNames.english(pair.native) }
    var nativeShortName: String { LanguageNames.englishShort(pair.native) }
    /// Identifiers only, e.g. "zh-Hans>en" — for telemetry (007-telemetry-logging), never shown to the owner.
    var pairID: String { pair.telemetryID }
    /// "Chinese (Simplified) → French": the translation direction, for language downloads.
    var pairName: String { "\(learningName) → \(nativeName)" }
    /// "French → Chinese (Simplified)": from the owner's language to the one being learned.
    var listName: String { "\(nativeName) → \(learningName)" }

    /// Shown under definitions when they aren't in the owner's language (the bundled dictionary is English only).
    var definitionsNote: String? {
        guard language.definitionLanguage.languageCode != pair.native.languageCode else { return nil }
        return "Definitions in \(LanguageNames.englishShort(language.definitionLanguage))"
    }

    /// Runs after the pair is saved, whoever changed it (the widgets plan words per pair, 017-daily-word).
    var onPairSaved: () -> Void = {}

    /// Runs after the owner picked a language; not for the automatic fallback.
    var onPairChosen: () -> Void = {}

    func setNative(_ native: Locale.Language) {
        save(native)
        onPairChosen()
    }

    private func save(_ native: Locale.Language) {
        pair.native = native
        store.pair = pair
        onPairSaved()
    }

    /// Resets to English if translation no longer supports the chosen language (005-language-selection research R8).
    /// Nothing to do when already on the fallback: telling the owner "set back to English" would
    /// be false (the simulator reports every pair unsupported).
    func resetNativeIfUnsupported(catalog: some TranslationCatalog) async {
        guard pair.native != LanguagePair.initial.native,
              await catalog.availability(from: language.locale, to: pair.native) == .unsupported else { return }
        save(LanguagePair.initial.native)
        fellBack = true
    }
}
