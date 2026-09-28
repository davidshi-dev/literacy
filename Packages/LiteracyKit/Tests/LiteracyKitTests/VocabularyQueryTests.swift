import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct VocabularyQueryTests {
    let store: VocabularyStore

    init() throws {
        store = try VocabularyStore.inMemory()
        try save("天气", "tiān qì", "tianqi", ["weather"], at: 1)
        try save("今天", "jīn tiān", "jintian", ["today", "at the present"], at: 2)
        try save("咖啡", "kā fēi", "kafei", ["coffee (loanword)"], at: 3)
    }

    func save(_ word: String, _ pinyin: String, _ plain: String, _ defs: [String], at t: TimeInterval) throws {
        let token = WordToken(text: word, readings: [Reading(pinyin: pinyin, pinyinPlain: plain, definitions: defs)])
        try store.save([token], source: NewSource(sentence: word, cropJPEG: Data(), origin: .screenshot,
                                                  capturedAt: Date(timeIntervalSince1970: t)))
    }

    func words(tier: PriorityTier? = nil, _ query: String? = nil) throws -> [String] {
        try store.entries(tier: tier, matching: query).map(\.simplified)
    }

    @Test func listsNewestFirst() throws {
        #expect(try words() == ["咖啡", "今天", "天气"])
    }

    @Test func matchesCharacters() throws {
        #expect(try words(tier: nil, "天") == ["今天", "天气"])
    }

    @Test func matchesPinyinWithOrWithoutTonesAndSpaces() throws {
        #expect(try words(tier: nil, "tianqi") == ["天气"])
        #expect(try words(tier: nil, "tiān qì") == ["天气"])
        #expect(try words(tier: nil, "Tian Qi") == ["天气"])
    }

    @Test func matchesEnglishCaseInsensitively() throws {
        #expect(try words(tier: nil, "COFFEE") == ["咖啡"])
        #expect(try words(tier: nil, "present") == ["今天"])
    }

    @Test func blankQueryMatchesAll() throws {
        #expect(try words(tier: nil, "  ").count == 3)
    }

    @Test func pushBackMovesDownOneTierAndStopsAtRarely() throws {
        let entry = try #require(try store.entry(for: "天气"))
        try store.pushBack(entry)
        #expect(entry.tier == .later)
        try store.pushBack(entry)
        #expect(entry.tier == .rarely)
        try store.pushBack(entry)
        #expect(entry.tier == .rarely)
    }

    @Test func bringForwardReturnsToNow() throws {
        let entry = try #require(try store.entry(for: "天气"))
        try store.pushBack(entry)
        try store.pushBack(entry)
        try store.bringForward(entry)
        #expect(entry.tier == .now)
    }

    @Test func filtersByTier() throws {
        try store.pushBack(try #require(try store.entry(for: "今天")))
        #expect(try words(tier: .later) == ["今天"])
        #expect(try words(tier: .now) == ["咖啡", "天气"])
        #expect(try words(tier: .later, "coffee") == [])
    }

    @Test func resavingLeavesTierUnchanged() throws {
        try store.pushBack(try #require(try store.entry(for: "天气")))
        try save("天气", "tiān qì", "tianqi", ["weather"], at: 10)
        #expect(try store.entry(for: "天气")?.tier == .later)
    }
}
