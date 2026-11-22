import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct VocabularyQueryTests {
    let store: VocabularyStore

    /// 天气 first seen at 1 and seen 3×, 今天 at 2 (1×), 咖啡 at 3 (2×).
    init() async throws {
        store = try VocabularyStore.inMemory()
        try await store.collect([
            Words.occasion([Words.weather], at: 1),
            Words.occasion([Words.today], at: 2),
            Words.occasion([Words.coffee], at: 3),
            Words.occasion([Words.weather, Words.coffee], at: 4),
            Words.occasion([Words.weather], at: 5),
        ])
    }

    func words(_ query: String? = nil, familiarity: Familiarity? = nil, sort: EntrySort = .newest) async throws -> [String] {
        try await store.entries(in: Words.chinese, native: "en", familiarity: familiarity, matching: query, sort: sort).map(\.text)
    }

    @Test func listsNewestFirstByFirstSighting() async throws {
        #expect(try await words() == ["咖啡", "今天", "天气"])
    }

    @Test func sortsByMostSeenThenNewest() async throws {
        try await store.collect([Words.occasion([Words.today], at: 6)])   // 今天 now 2×, like 咖啡
        #expect(try await words(sort: .mostSeen) == ["天气", "咖啡", "今天"])
    }

    @Test func matchesCharacters() async throws {
        #expect(try await words("天") == ["今天", "天气"])
    }

    @Test func matchesPinyinWithOrWithoutTonesAndSpaces() async throws {
        #expect(try await words("tianqi") == ["天气"])
        #expect(try await words("tiān qì") == ["天气"])
        #expect(try await words("Tian Qi") == ["天气"])
    }

    @Test func matchesEnglishCaseInsensitively() async throws {
        #expect(try await words("COFFEE") == ["咖啡"])
        #expect(try await words("present") == ["今天"])
    }

    @Test func blankQueryMatchesAll() async throws {
        #expect(try await words("  ").count == 3)
    }

    @Test func setsAndFiltersByFamiliarity() async throws {
        try store.setFamiliarity(.know, for: try #require(try store.entry(for: "今天")))
        #expect(try store.entry(for: "今天")?.familiarity == .know)
        #expect(try await words(familiarity: .know) == ["今天"])
        #expect(try await words(familiarity: .unfamiliar) == ["咖啡", "天气"])
        #expect(try await words("coffee", familiarity: .know) == [])
    }

    @Test func onlyListsTheGivenLanguage() async throws {
        try await store.collect([Words.occasion([Words.weather])], language: StandInLanguage())
        #expect(try await store.entries(in: StandInLanguage(), native: "en").map(\.text) == ["天气"])
        #expect(try await store.entries(in: Words.chinese, native: "fr").isEmpty)
        #expect(try await words().count == 3)
    }
}

@MainActor
struct CorrectTests {
    let store: VocabularyStore
    let one = Words.token("一")
    let piece = Words.token("个")
    let oneOf = Words.token("一个")
    let id = UUID()

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    @Test func mergeMovesThisPassagesSightingToTheMergedWord() async throws {
        try await store.collect([Words.occasion([one, piece], id: id), Words.occasion([one], at: 2)])
        try store.correct(occasion: id, removing: ["一", "个"], adding: [oneOf])
        #expect(try store.entry(for: "一个")?.sightingCount == 1)
        #expect(try store.entry(for: "一个")?.occasions.first?.id == id)
        #expect(try store.entry(for: "一")?.sightingCount == 1)          // still seen elsewhere
        #expect(try store.entry(for: "个") == nil)                       // only sighting was here
    }

    @Test func splitMovesSightingToEachCharacter() async throws {
        try await store.collect([Words.occasion([oneOf], id: id)])
        try store.correct(occasion: id, removing: ["一个"], adding: [one, piece])
        #expect(try store.entry(for: "一个") == nil)
        #expect(try store.entry(for: "一")?.sightingCount == 1)
        #expect(try store.entry(for: "个")?.sightingCount == 1)
    }

    @Test func userCreatedWordWithoutReadingsIsKept() async throws {
        try await store.collect([Words.occasion([one, piece], id: id)])
        try store.correct(occasion: id, removing: ["一", "个"], adding: [WordToken(text: "小明", readings: [])])
        #expect(try store.entry(for: "小明")?.readings == [])
        #expect(try store.entry(for: "小明")?.sightingCount == 1)
    }

    @Test func addingAWordAlreadyLinkedDoesNotDoubleCount() async throws {
        try await store.collect([Words.occasion([one, piece], id: id)])
        try store.correct(occasion: id, removing: [], adding: [one])
        #expect(try store.entry(for: "一")?.sightingCount == 1)
    }

    @Test func correctionRewritesReadingWhenGiven() async throws {
        try await store.collect([Words.occasion([one, piece], id: id, reading: "yī gè")])
        try store.correct(occasion: id, removing: ["一", "个"], adding: [oneOf], reading: "yīgè")
        #expect(try store.entry(for: "一个")?.occasions.first?.reading == "yīgè")
    }

    @Test func unknownOccasionIsANoOp() async throws {
        try await store.collect([Words.occasion([one])])
        try store.correct(occasion: UUID(), removing: ["一"], adding: [piece])
        #expect(try store.entry(for: "一")?.sightingCount == 1)
        #expect(try store.entry(for: "个") == nil)
    }
}

@MainActor
struct DeleteTests {
    let store: VocabularyStore

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    @Test func deletesEntryAndOccasionsOnlyItUsed() async throws {
        try await store.collect([Words.occasion([Words.weather], text: "A"), Words.occasion([Words.weather, Words.today], text: "B")])
        try store.delete(try #require(try store.entry(for: "天气")))
        #expect(try store.entry(for: "天气") == nil)
        #expect(try store.occasionCount() == 1)                        // "B" still has 今天
        #expect(try store.entry(for: "今天")?.occasions.map(\.text) == ["B"])
        #expect(try store.entry(for: "今天")?.sightingCount == 1)
    }
}

@MainActor
struct ToLearnListStoreTests {
    let store: VocabularyStore

    init() async throws {
        store = try VocabularyStore.inMemory()
        try await store.collect([
            Words.occasion([Words.weather, Words.today], at: 1),
            Words.occasion([Words.coffee], at: 2),
        ])
    }

    func entries(words: [String]? = nil, familiarity: Familiarity? = nil) async throws -> [VocabEntry] {
        try await store.entries(in: Words.chinese, native: "en", familiarity: familiarity, words: words)
    }

    @Test func limitsTheListToGivenWords() async throws {
        #expect(try await entries(words: ["咖啡", "天气"]).map(\.text) == ["咖啡", "天气"])
        #expect(try await entries(words: []).isEmpty)
        #expect(try await entries(words: ["咖啡"], familiarity: .know).isEmpty)
    }

    @Test func countsTheWholeList() async throws {
        #expect(try store.count(language: Words.chinese.id, native: "en") == 3)
        #expect(try store.count(language: Words.chinese.id, native: "fr") == 0)
    }

    @Test func fullyFamiliarWordsAreInLearnedNotToLearn() async throws {
        let coffee = try #require(try store.entry(for: "咖啡"))
        try store.setFamiliarity(.fullyFamiliar, for: coffee)
        #expect(try await entries().map(\.text).contains("咖啡") == false)
        #expect(try store.count(language: Words.chinese.id, native: "en") == 2)
        let learned = try await store.listItems(in: Words.chinese, native: "en", list: .learned)
        #expect(learned.map(\.text) == ["咖啡"])
        #expect(try store.count(language: Words.chinese.id, native: "en", list: .learned) == 1)
        #expect(try await store.listItems(in: Words.chinese, native: "en", list: .learned, matching: "tian").isEmpty)
        #expect(try await store.listItems(in: Words.chinese, native: "en", list: .learned, matching: "kafei").map(\.text) == ["咖啡"])
        try store.setFamiliarity(.confident, for: coffee)
        #expect(try await entries().count == 3)
        #expect(try store.count(language: Words.chinese.id, native: "en", list: .learned) == 0)
    }

    @Test func aCaptureSeeingAFullyFamiliarWordKeepsItLearned() async throws {
        let coffee = try #require(try store.entry(for: "咖啡"))
        try store.setFamiliarity(.fullyFamiliar, for: coffee)
        try await store.collect([Words.occasion([Words.coffee], at: 5)])
        let learned = try await store.listItems(in: Words.chinese, native: "en", list: .learned)
        #expect(learned.map(\.text) == ["咖啡"])
        #expect(learned.first?.sightingCount == 2 && learned.first?.familiarity == .fullyFamiliar)
    }

    @Test func marksManyKnownAndUndoes() async throws {
        let all = try await entries()
        try store.setFamiliarity(.recognize, for: all[0])
        let before = all.map(\.memory)
        let previous = try await store.setFamiliarity(.know, forIDs: all.map(\.persistentModelID))
        #expect(try await entries(familiarity: .know).count == 3)
        #expect(all.allSatisfy { $0.memory.dueAt != nil && $0.memory.stability == 14 && $0.run == 3 })
        try await store.restore(previous)
        #expect(all.map(\.memory) == before)
        #expect(try await entries(familiarity: .know).isEmpty)
        #expect(try await entries(familiarity: .recognize).map(\.text) == [all[0].text])
        #expect(await store.worker.mainThreadRuns == 0, "marking all Know ran store work on the main thread")
    }

    @Test func rowsBuiltOffTheMainActorMatchTheMainActorList() async throws {
        let rows = try await store.listItems(in: Words.chinese, native: "en", matching: "tian", sort: .mostSeen)
        let onMain = try await store.entries(in: Words.chinese, native: "en", matching: "tian", sort: .mostSeen).map(\.text)
        #expect(rows.map(\.text) == onMain)
        let ids = try store.entries(withIDs: rows.map(\.id)).map(\.text)
        #expect(Set(ids) == Set(rows.map(\.text)))
        let first = try #require(try await store.entries(in: Words.chinese, native: "en", matching: "tian", sort: .mostSeen).first)
        #expect(rows.first?.sightingCount == first.sightingCount && rows.first?.pronunciation == EntryListItem(first).pronunciation)
    }

    @Test func rowSnapshotHoldsWhatTheRowShows() async throws {
        let item = EntryListItem(try #require(try store.entry(for: "天气")))
        #expect(item.text == "天气")
        #expect(item.pronunciation == "tiān qì")
        #expect(item.gloss == "weather")
        #expect(item.familiarity == .unfamiliar && item.sightingCount == 1)
    }

    @Test func fiftyDeletesInARowLeaveTheRestIntact() async throws {
        let many = (0..<50).map { Words.token(String(UnicodeScalar(0x4E00 + $0)!)) }
        try await store.collect(many.map { Words.occasion([$0], at: 10) })
        for word in many { try store.delete(try #require(try store.entry(for: word.text))) }
        #expect(try store.count() == 3)
    }

    @Test func derivesMissingReadingsOnceAndStoresThem() async throws {
        let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: []))
        try await store.collect([Words.occasion([Words.token("茶")], text: "我喝茶")])
        let entry = try #require(try store.entry(for: "茶"))
        let occasion = try #require(entry.occasions.first)
        #expect(occasion.reading == nil)
        try store.deriveMissingReadings(of: entry, language: chinese)
        #expect(occasion.reading != nil)
        occasion.reading = "kept"
        try store.deriveMissingReadings(of: entry, language: chinese)
        #expect(occasion.reading == "kept")
    }
}

extension VocabularyStore {
    /// The stored words `listItems` shows, in its order (the rows carry ids, not models).
    func entries(in language: any LearningLanguage, native: String, familiarity: Familiarity? = nil,
                 matching query: String? = nil, sort: EntrySort = .newest, words: [String]? = nil) async throws -> [VocabEntry] {
        let rows = try await listItems(in: language, native: native, familiarity: familiarity, matching: query, sort: sort, words: words)
        let byID = Dictionary(uniqueKeysWithValues: try entries(withIDs: rows.map(\.id)).map { ($0.persistentModelID, $0) })
        return rows.compactMap { byID[$0.id] }
    }
}
