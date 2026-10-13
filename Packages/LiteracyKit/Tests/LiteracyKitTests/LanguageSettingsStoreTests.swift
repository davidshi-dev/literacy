import Foundation
import Testing
@testable import LiteracyKit

struct LanguageSettingsStoreTests {
    /// A fresh, empty defaults domain per test.
    func makeStore() -> LanguageSettingsStore {
        let suite = "LanguageSettingsStoreTests.\(UUID().uuidString)"
        return LanguageSettingsStore(defaults: UserDefaults(suiteName: suite)!)
    }

    @Test func defaultsToChineseAndEnglishWhateverThePhoneLanguage() {
        let pair = makeStore().pair
        #expect(pair.learning == "zh-Hans")
        #expect(pair.native == Locale.Language(identifier: "en"))
    }

    @Test func persistsChanges() {
        let suite = "LanguageSettingsStoreTests.\(UUID().uuidString)"
        LanguageSettingsStore(defaults: UserDefaults(suiteName: suite)!).pair.native = Locale.Language(identifier: "fr")
        #expect(LanguageSettingsStore(defaults: UserDefaults(suiteName: suite)!).pair.native == Locale.Language(identifier: "fr"))
    }

    @Test func unsupportedLearningLanguageFallsBackToDefault() {
        let suite = "LanguageSettingsStoreTests.\(UUID().uuidString)"
        UserDefaults(suiteName: suite)!.set("tlh", forKey: "language.learning")
        #expect(LanguageSettingsStore(defaults: UserDefaults(suiteName: suite)!).pair.learning == "zh-Hans")
    }

    @Test func adoptsTheOldSettingsOnceWhenNoneAreSet() {
        let old = UserDefaults(suiteName: "old.\(UUID().uuidString)")!
        LanguageSettingsStore(defaults: old).pair.native = Locale.Language(identifier: "fr")
        LanguageSettingsStore(defaults: old).fellBack = true
        let store = makeStore()
        store.adopt(from: old)
        #expect(store.pair.native == Locale.Language(identifier: "fr"))
        #expect(store.fellBack)

        LanguageSettingsStore(defaults: old).pair.native = Locale.Language(identifier: "de")
        store.adopt(from: old)
        #expect(store.pair.native == Locale.Language(identifier: "fr"), "settings already present are kept")
    }

    @Test func fellBackFlagRoundTrips() {
        let store = makeStore()
        #expect(!store.fellBack)
        store.fellBack = true
        #expect(store.fellBack)
    }
}
