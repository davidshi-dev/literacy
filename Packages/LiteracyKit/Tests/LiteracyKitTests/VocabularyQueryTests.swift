import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct VocabularyQueryTests {
    let store: VocabularyStore

    /// 天气 first seen at 1 and seen 3×, 今天 at 2 (1×), 咖啡 at 3 (2×).
    init() throws {
        store = try VocabularyStore.inMemory()
        try store.collect([
            Words.occasion([Words.weather], at: 1),
            Words.occasion([Words.today], at: 2),
            Words.occasion([Words.coffee], at: 3),
            Words.occasion([Words.weather, Words.coffee], at: 4),
            Words.occasion([Words.weather], at: 5),
        ])
    }

    func words(_ query: String? = nil, familiarity: Familiarity? = nil, sort: EntrySort = .newest) throws -> [String] {
        try store.entries(in: Words.chinese, native: "en", familiarity: familiarity, matching: query, sort: sort).map(\.text)
    }

    @Test func listsNewestFirstByFirstSighting() throws {
        #expect(try words() == ["咖啡", "今天", "天气"])
    }

    @Test func sortsByMostSeenThenNewest() throws {
        try store.collect([Words.occasion([Words.today], at: 6)])   // 今天 now 2×, like 咖啡
        #expect(try words(sort: .mostSeen) == ["天气", "咖啡", "今天"])
    }

    @Test func matchesCharacters() throws {
        #expect(try words("天") == ["今天", "天气"])
    }

    @Test func matchesPinyinWithOrWithoutTonesAndSpaces() throws {
        #expect(try words("tianqi") == ["天气"])
        #expect(try words("tiān qì") == ["天气"])
        #expect(try words("Tian Qi") == ["天气"])
    }

    @Test func matchesEnglishCaseInsensitively() throws {
        #expect(try words("COFFEE") == ["咖啡"])
        #expect(try words("present") == ["今天"])
    }

    @Test func blankQueryMatchesAll() throws {
        #expect(try words("  ").count == 3)
    }

    @Test func setsAndFiltersByFamiliarity() throws {
        try store.setFamiliarity(.know, for: try #require(try store.entry(for: "今天")))
        #expect(try store.entry(for: "今天")?.familiarity == .know)
        #expect(try words(familiarity: .know) == ["今天"])
        #expect(try words(familiarity: .unfamiliar) == ["咖啡", "天气"])
        #expect(try words("coffee", familiarity: .know) == [])
    }

    @Test func onlyListsTheGivenLanguage() throws {
        try store.collect([Words.occasion([Words.weather])], language: StandInLanguage())
        #expect(try store.entries(in: StandInLanguage(), native: "en").map(\.text) == ["天气"])
        #expect(try store.entries(in: Words.chinese, native: "fr").isEmpty)
        #expect(try words().count == 3)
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

    @Test func mergeMovesThisPassagesSightingToTheMergedWord() throws {
        try store.collect([Words.occasion([one, piece], id: id), Words.occasion([one], at: 2)])
        try store.correct(occasion: id, removing: ["一", "个"], adding: [oneOf])
        #expect(try store.entry(for: "一个")?.sightingCount == 1)
        #expect(try store.entry(for: "一个")?.occasions.first?.id == id)
        #expect(try store.entry(for: "一")?.sightingCount == 1)          // still seen elsewhere
        #expect(try store.entry(for: "个") == nil)                       // only sighting was here
    }

    @Test func splitMovesSightingToEachCharacter() throws {
        try store.collect([Words.occasion([oneOf], id: id)])
        try store.correct(occasion: id, removing: ["一个"], adding: [one, piece])
        #expect(try store.entry(for: "一个") == nil)
        #expect(try store.entry(for: "一")?.sightingCount == 1)
        #expect(try store.entry(for: "个")?.sightingCount == 1)
    }

    @Test func userCreatedWordWithoutReadingsIsKept() throws {
        try store.collect([Words.occasion([one, piece], id: id)])
        try store.correct(occasion: id, removing: ["一", "个"], adding: [WordToken(text: "小明", readings: [])])
        #expect(try store.entry(for: "小明")?.readings == [])
        #expect(try store.entry(for: "小明")?.sightingCount == 1)
    }

    @Test func addingAWordAlreadyLinkedDoesNotDoubleCount() throws {
        try store.collect([Words.occasion([one, piece], id: id)])
        try store.correct(occasion: id, removing: [], adding: [one])
        #expect(try store.entry(for: "一")?.sightingCount == 1)
    }

    @Test func correctionRewritesReadingWhenGiven() throws {
        try store.collect([Words.occasion([one, piece], id: id, reading: "yī gè")])
        try store.correct(occasion: id, removing: ["一", "个"], adding: [oneOf], reading: "yīgè")
        #expect(try store.entry(for: "一个")?.occasions.first?.reading == "yīgè")
    }

    @Test func unknownOccasionIsANoOp() throws {
        try store.collect([Words.occasion([one])])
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

    @Test func deletesEntryAndOccasionsOnlyItUsed() throws {
        try store.collect([Words.occasion([Words.weather], text: "A"), Words.occasion([Words.weather, Words.today], text: "B")])
        try store.delete(try #require(try store.entry(for: "天气")))
        #expect(try store.entry(for: "天气") == nil)
        #expect(try store.occasionCount() == 1)                        // "B" still has 今天
        #expect(try store.entry(for: "今天")?.occasions.map(\.text) == ["B"])
        #expect(try store.entry(for: "今天")?.sightingCount == 1)
    }
}
