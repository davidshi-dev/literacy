import Foundation
import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

/// An empty dictionary: the collector needs a language, not its words.
private struct NoDictionary: DictionaryLookup {
    func readings(for simplified: String) -> [Reading] { [] }
    func contains(_ simplified: String) -> Bool { false }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
}

/// The store-backed collector the extension uses (004-keyboard-translate-and-capture FR-015, FR-017).
@MainActor
struct StoreKeyboardCollectorTests {
    @Test func collectsIntoTheListAndReportsFamiliarity() async throws {
        let store = try VocabularyStore.inMemory()
        let collector = StoreKeyboardCollector(store: store, language: SimplifiedChinese(dictionary: NoDictionary()), native: "en")
        let occasion = NewOccasion(text: "天气", translation: "weather", cropJPEG: nil, origin: .keyboard,
                                   words: [WordToken(text: "天气", readings: [Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])])])
        #expect(try await collector.collect(occasion) == CollectionSummary(wordTexts: ["天气"], newTexts: ["天气"]))
        try store.setFamiliarity(.confident, for: try #require(try store.entry(for: "天气")))
        #expect(collector.familiarities(for: ["天气", "别的"]) == ["天气": .confident])
    }
}
