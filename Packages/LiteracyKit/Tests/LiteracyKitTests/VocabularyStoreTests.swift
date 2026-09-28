import Foundation
import Testing
@testable import LiteracyKit

/// Shared test words and occasions.
enum Words {
    static let weather = token("天气", "tiān qì", "tianqi", ["weather"])
    static let today = token("今天", "jīn tiān", "jintian", ["today", "at the present"])
    static let coffee = token("咖啡", "kā fēi", "kafei", ["coffee (loanword)"])

    static func token(_ text: String, _ pinyin: String = "x", _ plain: String = "x", _ defs: [String] = ["def"]) -> WordToken {
        WordToken(text: text, readings: [Reading(pinyin: pinyin, pinyinPlain: plain, definitions: defs)])
    }

    static func occasion(_ words: [WordToken], text: String = "今天天气很好", id: UUID = UUID(),
                         at t: TimeInterval = 1_000, pinyin: String? = nil) -> NewOccasion {
        NewOccasion(id: id, text: text, pinyin: pinyin, cropJPEG: Data([0xFF, 0xD8]), origin: .screenshot,
                    capturedAt: Date(timeIntervalSince1970: t), words: words)
    }
}

@MainActor
struct CollectTests {
    let store: VocabularyStore

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    @Test func createsEntriesWithDefaultsAndOneSighting() throws {
        let occasion = Words.occasion([Words.weather, Words.today])
        let summary = try store.collect([occasion])
        #expect(summary == CollectionSummary(words: 2, new: 2))
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.language == "zh-Hans")
        #expect(entry.readings == Words.weather.readings)
        #expect(entry.familiarity == .unfamiliar)
        #expect(entry.learningStatus == .new)
        #expect(entry.createdAt == Date(timeIntervalSince1970: 1_000))
        #expect(entry.sightingCount == 1)
        let seen = try #require(entry.occasions.first)
        #expect(seen.id == occasion.id)
        #expect(seen.text == "今天天气很好")
        #expect(seen.cropJPEG == Data([0xFF, 0xD8]))
        #expect(seen.origin == .screenshot)
        #expect(seen.entries.count == 2)
    }

    @Test func storesPinyinAndRecordsTranslationsLater() throws {
        let occasion = Words.occasion([Words.weather], pinyin: "jīntiān tiānqì hěn hǎo")
        try store.collect([occasion])
        let seen = try #require(try store.entry(for: "天气")?.occasions.first)
        #expect(seen.pinyin == "jīntiān tiānqì hěn hǎo")
        #expect(seen.translation == nil)
        try store.setTranslations([occasion.id: "The weather is nice today", UUID(): "ignored"])
        #expect(seen.translation == "The weather is nice today")
    }

    @Test func existingWordGainsSightingAndKeepsFamiliarity() throws {
        try store.collect([Words.occasion([Words.weather])])
        let entry = try #require(try store.entry(for: "天气"))
        try store.setFamiliarity(.fullyFamiliar, for: entry)
        let summary = try store.collect([Words.occasion([Words.weather, Words.today], at: 2_000)])
        #expect(summary == CollectionSummary(words: 2, new: 1))
        #expect(entry.sightingCount == 2)
        #expect(entry.occasions.count == 2)
        #expect(entry.familiarity == .fullyFamiliar)
        #expect(entry.createdAt == Date(timeIntervalSince1970: 1_000))
    }

    @Test func wordRepeatedInOnePassageIsOneSighting() throws {
        try store.collect([Words.occasion([Words.weather, Words.weather])])
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func wordInTwoPassagesIsTwoSightings() throws {
        let summary = try store.collect([Words.occasion([Words.weather]), Words.occasion([Words.weather, Words.today])])
        #expect(summary == CollectionSummary(words: 2, new: 2))
        #expect(try store.entry(for: "天气")?.sightingCount == 2)
    }

    @Test func skipsWordsWithoutReadingsOrNotChinese() throws {
        let noEntry = WordToken(text: "嗯嗯", readings: [])
        let latin = Words.token("iPhone")
        let summary = try store.collect([Words.occasion([noEntry, latin])])
        #expect(summary == CollectionSummary(words: 0, new: 0))
        #expect(try store.count() == 0)
        #expect(try store.occasionCount() == 0)
    }

    @Test func alreadyStoredOccasionIsSkipped() throws {
        let occasion = Words.occasion([Words.weather])
        try store.collect([occasion])
        let summary = try store.collect([occasion])
        #expect(summary == CollectionSummary(words: 0, new: 0))
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func languagesAreSeparate() throws {
        try store.collect([Words.occasion([Words.weather])], language: "zh-Hans")
        try store.collect([Words.occasion([Words.weather])], language: "ja")
        #expect(try store.count() == 2)
        #expect(try store.entry(for: "天气", language: "ja")?.sightingCount == 1)
    }

    @Test func reportsSightingCountsForKnownWords() throws {
        try store.collect([Words.occasion([Words.weather]), Words.occasion([Words.weather, Words.today])])
        #expect(try store.sightingCounts(for: ["天气", "今天", "很"]) == ["天气": 2, "今天": 1])
    }
}

@MainActor
struct VocabularyStoreDiskTests {
    @Test func localStorePersistsAcrossInstances() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "literacy-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        try VocabularyStore.local(at: url).collect([Words.occasion([Words.weather])])
        #expect(try VocabularyStore.local(at: url).count() == 1)
    }
}
