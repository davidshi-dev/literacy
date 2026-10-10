import Foundation
import Testing
@testable import LiteracyKit

/// Shared test words and occasions.
enum Words {
    /// Chinese learnability and search; readings come from the tokens, so no dictionary needed.
    static let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: []))

    static let weather = token("天气", "tiān qì", "tianqi", ["weather"])
    static let today = token("今天", "jīn tiān", "jintian", ["today", "at the present"])
    static let coffee = token("咖啡", "kā fēi", "kafei", ["coffee (loanword)"])

    static func token(_ text: String, _ pinyin: String = "x", _ plain: String = "x", _ defs: [String] = ["def"]) -> WordToken {
        WordToken(text: text, readings: [Reading(pinyin: pinyin, pinyinPlain: plain, definitions: defs)])
    }

    /// Without `text` each call is a different passage; pass the same `text` for a repeat capture (FR-040).
    static func occasion(_ words: [WordToken], text: String? = nil, id: UUID = UUID(),
                         at t: TimeInterval = 1_000, reading: String? = nil) -> NewOccasion {
        NewOccasion(id: id, text: text ?? "passage \(id)", reading: reading, cropJPEG: Data([0xFF, 0xD8]), origin: .screenshot,
                    capturedAt: Date(timeIntervalSince1970: t), words: words)
    }
}

@MainActor
struct CollectTests {
    let store: VocabularyStore

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    @Test func createsEntriesWithDefaultsAndOneSighting() async throws {
        let occasion = Words.occasion([Words.weather, Words.today], text: "今天天气很好")
        let summary = try await store.collect([occasion])
        #expect(summary == CollectionSummary(wordTexts: ["天气", "今天"], newTexts: ["天气", "今天"]))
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

    @Test func storesReadingAndRecordsTranslationsLater() async throws {
        let occasion = Words.occasion([Words.weather], reading: "jīntiān tiānqì hěn hǎo")
        try await store.collect([occasion])
        let seen = try #require(try store.entry(for: "天气")?.occasions.first)
        #expect(seen.reading == "jīntiān tiānqì hěn hǎo")
        #expect(seen.translation == nil)
        try store.setTranslations([occasion.id: "The weather is nice today", UUID(): "ignored"])
        #expect(seen.translation == "The weather is nice today")
    }

    @Test func existingWordGainsSightingAndKeepsFamiliarity() async throws {
        try await store.collect([Words.occasion([Words.weather])])
        try store.setFamiliarity(.fullyFamiliar, for: try #require(try store.entry(for: "天气")))
        let summary = try await store.collect([Words.occasion([Words.weather, Words.today], at: 2_000)])
        #expect(summary == CollectionSummary(wordTexts: ["天气", "今天"], newTexts: ["今天"]))
        let entry = try #require(try store.entry(for: "天气"))   // collection saved from the worker's context
        #expect(entry.sightingCount == 2)
        #expect(entry.occasions.count == 2)
        #expect(entry.familiarity == .fullyFamiliar)
        #expect(entry.createdAt == Date(timeIntervalSince1970: 1_000))
    }

    @Test func wordRepeatedInOnePassageIsOneSighting() async throws {
        try await store.collect([Words.occasion([Words.weather, Words.weather])])
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func wordInTwoPassagesIsTwoSightings() async throws {
        let summary = try await store.collect([Words.occasion([Words.weather]), Words.occasion([Words.weather, Words.today])])
        #expect(summary == CollectionSummary(wordTexts: ["天气", "今天"], newTexts: ["天气", "今天"]))
        #expect(try store.entry(for: "天气")?.sightingCount == 2)
    }

    @Test func mergedSummariesCountAWordOnce() {
        let first = CollectionSummary(wordTexts: ["天气", "今天"], newTexts: ["天气"])
        let second = CollectionSummary(wordTexts: ["今天", "咖啡"], newTexts: ["咖啡"])
        let merged = first.merged(with: second)
        #expect(merged.wordTexts == ["天气", "今天", "咖啡"] && merged.newTexts == ["天气", "咖啡"])
        #expect(merged.words == 3 && merged.new == 2)
    }

    @Test func skipsWordsWithoutReadingsOrNotChinese() async throws {
        let noEntry = WordToken(text: "嗯嗯", readings: [])
        let latin = Words.token("iPhone")
        let summary = try await store.collect([Words.occasion([noEntry, latin])])
        #expect(summary == CollectionSummary(wordTexts: [], newTexts: []))
        #expect(try store.count() == 0)
        #expect(try store.occasionCount() == 0)
    }

    @Test func alreadyStoredOccasionIsSkipped() async throws {
        let occasion = Words.occasion([Words.weather])
        try await store.collect([occasion])
        let summary = try await store.collect([occasion])
        #expect(summary == CollectionSummary(wordTexts: [], newTexts: []))
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func passageWithStoredTextIsNotCollectedAgain() async throws {
        let same = "今天天气很好"
        try await store.collect([Words.occasion([Words.weather], text: same)])
        let summary = try await store.collect([Words.occasion([Words.weather], text: same, at: 2_000)])   // new capture, same text
        #expect(summary == CollectionSummary(wordTexts: [], newTexts: []))
        #expect(try store.occasionCount() == 1)
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func sameTextTwiceInOneCaptureIsCollectedOnce() async throws {
        let same = "今天天气很好"
        try await store.collect([Words.occasion([Words.weather], text: same), Words.occasion([Words.weather], text: same)])
        #expect(try store.occasionCount() == 1)
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func sameTextIsCollectedAgainInAnotherNativeList() async throws {
        let same = "今天天气很好"
        try await store.collect([Words.occasion([Words.weather], text: same)])
        try await store.collect([Words.occasion([Words.weather], text: same, at: 2_000)], language: Words.chinese, native: "fr")
        #expect(try store.occasionCount() == 2)
    }

    @Test func eachNativeLanguageHasItsOwnList() async throws {
        try await store.collect([Words.occasion([Words.weather])])
        try await store.collect([Words.occasion([Words.weather], at: 2_000)], language: Words.chinese, native: "fr")
        #expect(try store.count() == 2)
        let english = try #require(try store.entry(for: "天气"))
        let french = try #require(try store.entry(for: "天气", native: "fr"))
        #expect(english.native == "en" && french.native == "fr")
        #expect(english.sightingCount == 1 && french.sightingCount == 1)
        #expect(try store.sightingCounts(for: ["天气"], native: "fr") == ["天气": 1])
    }

    @Test func languagesAreSeparateAndDecideLearnability() async throws {
        try await store.collect([Words.occasion([Words.weather])])
        let noReadings = WordToken(text: "HELLO", readings: [])
        try await store.collect([Words.occasion([Words.weather, noReadings])], language: StandInLanguage())
        #expect(try store.count() == 3)
        #expect(try store.entry(for: "天气", language: "en-x-test")?.sightingCount == 1)
        #expect(try store.entry(for: "HELLO", language: "en-x-test") != nil)   // stand-in accepts all
    }

    @Test func reportsSightingCountsForKnownWords() async throws {
        try await store.collect([Words.occasion([Words.weather]), Words.occasion([Words.weather, Words.today])])
        #expect(try store.sightingCounts(for: ["天气", "今天", "很"]) == ["天气": 2, "今天": 1])
    }
}

@MainActor
struct StoredTranslationTests {
    let store: VocabularyStore
    init() throws { store = try VocabularyStore.inMemory() }

    @Test func returnsTheStoredTranslationByPassageTextForThisListOnly() async throws {
        let english = Words.occasion([Words.weather], text: "今天天气很好")
        let french = Words.occasion([Words.weather], text: "明天", id: UUID())
        let bare = Words.occasion([Words.today], text: "没有翻译")
        try await store.collect([english, bare])
        try await store.collect([french], language: Words.chinese, native: "fr")
        try store.setTranslations([english.id: "nice weather", french.id: "beau"])
        let found = try await store.translations(forPassages: ["今天天气很好", "明天", "没有翻译", "未知"],
                                           language: "zh-Hans", native: "en")
        #expect(found == ["今天天气很好": "nice weather"])
        #expect(try await store.translations(forPassages: ["明天"], language: "zh-Hans", native: "fr") == ["明天": "beau"])
    }
}

extension VocabularyStore {
    /// Collects as Simplified Chinese.
    @discardableResult
    func collect(_ occasions: [NewOccasion]) async throws -> CollectionSummary {
        try await collect(occasions, language: Words.chinese, native: "en")
    }

    @discardableResult
    func collect(_ occasions: [NewOccasion], language: any LearningLanguage) async throws -> CollectionSummary {
        try await collect(occasions, language: language, native: "en")
    }
}

@MainActor
struct VocabularyStoreDiskTests {
    @Test func localStorePersistsAcrossInstances() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "literacy-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        try await VocabularyStore.local(at: url).collect([Words.occasion([Words.weather])])
        #expect(try VocabularyStore.local(at: url).count() == 1)
    }
}

/// 008-recognition-quality US3: word reports fix To Learn (FR-014, FR-015).
@MainActor
struct ReportFixTests {
    let store: VocabularyStore

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    @Test func removingAnOccasionDropsItsSightingsAndEmptiedWords() async throws {
        let logo = Words.occasion([Words.coffee, Words.weather], text: "咖啡天气")
        try await store.collect([logo, Words.occasion([Words.weather, Words.today])])

        try store.removeOccasion(logo.id)

        #expect(try store.entry(for: "咖啡") == nil)
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
        #expect(try store.entry(for: "今天")?.sightingCount == 1)
        #expect(try store.occasionCount() == 1)
    }

    @Test func replacingTextMovesSightingsToTheCorrectedWords() async throws {
        let misread = Words.occasion([Words.coffee, Words.today], text: "今天咖啡")
        try await store.collect([misread, Words.occasion([Words.today], text: "今天")])

        try store.replaceText(occasion: misread.id, with: "今天天气", words: [Words.today, Words.weather],
                              reading: "jīntiān tiānqì", language: Words.chinese.id, native: "en")

        #expect(try store.entry(for: "咖啡") == nil)
        let weather = try #require(try store.entry(for: "天气"))
        #expect(weather.occasions.map(\.text) == ["今天天气"])
        #expect(weather.occasions.first?.reading == "jīntiān tiānqì")
        #expect(try store.entry(for: "今天")?.sightingCount == 2)
    }

    @Test func replacingTextDropsTheOldTranslation() async throws {
        let misread = Words.occasion([Words.coffee], text: "今天咖啡")
        try await store.collect([misread])
        try store.setTranslations([misread.id: "today coffee"])

        try store.replaceText(occasion: misread.id, with: "今天天气", words: [Words.weather], reading: nil,
                              language: Words.chinese.id, native: "en")

        #expect(try #require(try store.entry(for: "天气")?.occasions.first).translation == nil)
    }

    @Test func unknownOccasionIsANoOp() async throws {
        try await store.collect([Words.occasion([Words.weather])])
        try store.removeOccasion(UUID())
        try store.replaceText(occasion: UUID(), with: "今天", words: [Words.today], reading: nil,
                              language: Words.chinese.id, native: "en")
        #expect(try store.count() == 1)
    }

    @Test func correctingTextToAStoredPassageDropsTheSighting() async throws {
        let stored = Words.occasion([Words.weather], text: "今天天气")
        let misread = Words.occasion([Words.coffee], text: "今天咖啡")
        try await store.collect([stored, misread])

        try store.replaceText(occasion: misread.id, with: "今天天气", words: [Words.weather], reading: nil,
                              language: Words.chinese.id, native: "en")

        #expect(try store.occasionCount() == 1)
        #expect(try store.entry(for: "咖啡") == nil)
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }
}

/// 004-keyboard-translate-and-capture US2: keyboard sightings (FR-015, FR-016, FR-017).
@MainActor
struct KeyboardSightingTests {
    let store: VocabularyStore

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    func inserted(_ text: String, typed: String, words: [WordToken], at t: TimeInterval = 1_000) -> NewOccasion {
        NewOccasion(text: text, reading: "r", translation: typed, cropJPEG: nil, origin: .keyboard,
                    capturedAt: Date(timeIntervalSince1970: t), words: words)
    }

    @Test func storesInsertedTextTypedTextAndNoImage() async throws {
        try await store.collect([inserted("天气", typed: "weather", words: [Words.weather])])
        let seen = try #require(try store.entry(for: "天气")?.occasions.first)
        #expect(seen.origin == .keyboard)
        #expect(seen.text == "天气")
        #expect(seen.translation == "weather")
        #expect(seen.cropJPEG == nil)
    }

    @Test func insertingTheSameTextAgainAddsASighting() async throws {
        try await store.collect([inserted("天气", typed: "weather", words: [Words.weather])])
        try await store.collect([inserted("天气", typed: "the weather", words: [Words.weather], at: 2_000)])
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.sightingCount == 2)
        #expect(entry.familiarity == .unfamiliar)
    }

    @Test func screenshotPassagesStillSkipTextAlreadyInTheList() async throws {
        try await store.collect([inserted("今天天气", typed: "x", words: [Words.today])])
        let summary = try await store.collect([Words.occasion([Words.today], text: "今天天气")])
        #expect(summary == CollectionSummary(wordTexts: [], newTexts: []))
    }

    @Test func familiaritiesForWordsInTheList() async throws {
        try await store.collect([Words.occasion([Words.weather, Words.today])])
        try store.setFamiliarity(.know, for: try #require(try store.entry(for: "天气")))
        #expect(try store.familiarities(for: ["天气", "今天", "不在"], language: "zh-Hans", native: "en")
            == ["天气": .know, "今天": .unfamiliar])
    }
}
