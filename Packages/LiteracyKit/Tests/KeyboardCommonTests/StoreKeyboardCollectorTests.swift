import Foundation
import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

/// The store-backed collector the extension uses.
@MainActor
struct StoreKeyboardCollectorTests {
    @Test func collectsIntoTheListAndReportsFamiliarity() async throws {
        let store = try VocabularyStore.inMemory()
        let collector = StoreKeyboardCollector(store: store, language: SimplifiedChinese(dictionary: EmptyDictionary()), native: "en")
        let occasion = NewOccasion(text: "天气", translation: "weather", cropJPEG: nil, origin: .keyboard,
                                   words: [WordToken(text: "天气", readings: [Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])])])
        #expect(try await collector.collect(occasion) == CollectionSummary(wordTexts: ["天气"], newTexts: ["天气"]))
        try store.setFamiliarity(.confident, for: try #require(try store.entry(for: "天气")))
        #expect(collector.familiarities(for: ["天气", "别的"]) == ["天气": .confident])
    }
}
