import Foundation
import Testing
@testable import LiteracyKit

/// 001 Story 12: deleting a sentence or picture keeps its words.
@MainActor
struct RemoveSightingTests {
    let store: VocabularyStore

    init() throws { store = try VocabularyStore.inMemory() }

    private func count(_ word: WordToken) throws -> Int? { try store.entry(for: word.text)?.sightingCount }

    private func typed(_ words: [WordToken], text: String, at t: TimeInterval) -> NewOccasion {
        NewOccasion(id: UUID(), text: text, reading: nil, cropJPEG: nil, origin: .keyboard,
                    capturedAt: Date(timeIntervalSince1970: t), words: words)
    }

    @Test func aSightingLeavesEveryWordItGaveAndTheWordsStayWithLowerCounts() async throws {
        let shared = Words.occasion([Words.weather, Words.today, Words.coffee], text: "今天天气很好，咖啡", at: 3)
        let other = Words.occasion([Words.weather], text: "天气", at: 2)
        try await store.collect([shared, other])
        try await store.removeSighting(shared.id)
        #expect(try count(Words.weather) == 1)
        #expect(try count(Words.today) == 0)
        #expect(try count(Words.coffee) == 0)          // a word left with no sightings stays
        #expect(try store.entry(for: "今天")?.occasions.isEmpty == true)
        #expect(try store.occasionCount() == 1)         // the crop went with its sighting
        #expect(try store.sightingCounts(for: ["天气", "今天"]) == ["天气": 1, "今天": 0])
    }

    @Test func mostSeenFollowsTheDrop() async throws {
        try await store.collect([Words.occasion([Words.weather], text: "a", at: 1), Words.occasion([Words.weather], text: "b", at: 2),
                                 Words.occasion([Words.coffee], text: "c", at: 3)])
        let first = try await store.listItems(in: Words.chinese, native: "en", sort: .mostSeen).map(\.text)
        #expect(first.first == "天气")
        let gone = try #require(try store.entry(for: "天气")?.occasions.first)
        try await store.removeSighting(gone.id)
        try await store.removeSighting(try #require(try store.entry(for: "天气")?.occasions.first).id)
        let after = try await store.listItems(in: Words.chinese, native: "en", sort: .mostSeen).map(\.text)
        #expect(after.contains("天气") && after.first == "咖啡")
    }

    @Test func everyOtherSightingOfTheSameTextHeldByOneOfItsWordsGoesToo() async throws {
        let first = Words.occasion([Words.weather, Words.today], text: "今天天气", at: 1)
        // A capture stores a text once per list; typed and word-of-the-hour sightings are stored every time.
        let again = typed([Words.weather], text: "今天天气", at: 2)
        let elsewhere = typed([Words.coffee], text: "今天天气", at: 3)   // no word in common: stays
        let differentText = Words.occasion([Words.weather], text: "天气好", at: 4)
        try await store.collect([first, again, elsewhere, differentText])
        try await store.removeSighting(first.id)
        #expect(try count(Words.weather) == 1)          // 3 -> 1: the copy went too
        #expect(try count(Words.today) == 0)
        #expect(try count(Words.coffee) == 1)
        #expect(try store.occasionCount() == 2)
    }

    @Test func aRememberedCorrectionLeadingToTheDeletedTextIsForgotten() async throws {
        let passage = Words.occasion([Words.coffee], text: "咖啡")
        try await store.collect([passage])
        store.corrections.record(first: "咖非", corrected: "咖啡", sentences: ["咖啡"])
        try await store.removeSighting(passage.id)
        #expect(store.corrections.corrected("咖非") == nil)
    }

    @Test func anUnknownIdChangesNothing() async throws {
        try await store.collect([Words.occasion([Words.coffee])])
        try await store.removeSighting(UUID())
        #expect(try count(Words.coffee) == 1)
    }

    @Test func aWordWithNoSightingStillOpensInTheKit() async throws {
        let only = Words.occasion([Words.coffee], text: "咖啡")
        try await store.collect([only])
        try await store.removeSighting(only.id)
        let entry = try #require(try store.entry(for: "咖啡"))
        try store.deriveMissingReadings(of: entry, language: Words.chinese)
        #expect(try await store.entries(in: Words.chinese, native: "en").count == 1)
        #expect(try await store.entries(in: Words.chinese, native: "en", matching: "kafei").count == 1)
        #expect(try store.count() == 1)
    }

    @Test func sightingsAreRemovedByPassageTextWhateverIdTheCallerHolds() async throws {
        let stored = Words.occasion([Words.weather, Words.today], text: "今天天气", at: 1)
        let kept = Words.occasion([Words.weather], text: "天气", at: 2)
        try await store.collect([stored, kept])
        try await store.removeSightings(ofTexts: ["今天天气"], language: "zh-Hans", native: "en")
        #expect(try count(Words.weather) == 1)
        #expect(try count(Words.today) == 0)
        #expect(try store.occasionCount() == 1)
    }

    @Test func aDeleteWhoseCallerIsCancelledStillSaves() async throws {
        let only = Words.occasion([Words.weather], text: "天气", at: 1)
        try await store.collect([only])
        let store = store
        let caller = Task { try await store.removeSighting(only.id) }
        caller.cancel()
        _ = try? await caller.value
        #expect(try store.occasionCount() == 0)
        #expect(try count(Words.weather) == 0)
    }
}
