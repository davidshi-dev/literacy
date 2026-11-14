import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

@MainActor
struct GateCardTests {
    let suite = "GateCardTests.\(UUID().uuidString)"
    let store: VocabularyStore
    let clock = FakeWallClock()
    let dictionary = FrequentDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var language: any LearningLanguage { SimplifiedChinese(dictionary: dictionary) }

    init() throws { store = try VocabularyStore.inMemory() }

    func seed(_ count: Int) async throws {
        for (i, (text, pinyin, meaning)) in PracticeSessionTests.numbers.prefix(count).enumerated() {
            try await store.collect([Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))])
        }
    }

    func preparer(set: [SetWord] = []) -> GatePreparer {
        GatePreparer(store: store, language: language, native: VocabularyStore.defaultNative, clock: clock,
                     monthSet: set, errors: .test, shuffle: { $0.sorted() })
    }

    @Test func cardsAreChooseTheMeaningWithFourMeaningsFromTheToLearnList() async throws {
        try await seed(6)
        let cards = await preparer().cards(count: 5)
        #expect(cards.count == 5)
        #expect(Set(cards.map(\.word)).count == 5, "one card per word")
        for card in cards {
            #expect(card.meanings.count == 4)
            #expect(Set(card.meanings).count == 4)
            let expected = PracticeSessionTests.numbers.first { $0.0 == card.word }?.2
            #expect(card.meanings[card.rightIndex] == expected)
            #expect(card.entryID != nil)
        }
    }

    @Test func anEmptyListUsesTheMonthsWordOfTheHourSet() async throws {
        let set = [SetWord(word: "八", reading: "bā", meaning: "eight"), SetWord(word: "九", reading: "jiǔ", meaning: "nine")]
        let cards = await preparer(set: set).cards(count: 2)
        #expect(cards.map(\.word) == ["八", "九"])
        #expect(cards.allSatisfy { $0.entryID == nil && $0.meanings.count == 4 })
        #expect(cards[0].meanings[cards[0].rightIndex] == "eight")
    }

    @Test func theListComesFirstAndTheSetFillsWhatIsShort() async throws {
        try await seed(2)
        let set = [SetWord(word: "八", reading: "bā", meaning: "eight"), SetWord(word: "九", reading: "jiǔ", meaning: "nine")]
        let cards = await preparer(set: set).cards(count: 4)
        #expect(cards.count == 4)
        #expect(Set(cards.prefix(2).map(\.word)) == ["一", "二"])
        #expect(Set(cards.suffix(2).map(\.word)) == ["八", "九"])
    }

    @Test func answersCountAsPracticeForTheWord() async throws {
        try await seed(3)
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer().cards(count: 3))
        let first = try #require(gate.shield(for: "a")?.card)
        let right = first.rightIndex
        #expect(gate.answer(choice: right, for: "a") == .right(remaining: 4))
        let second = try #require(gate.shield(for: "a")?.card)
        #expect(second.word != first.word, "the next card replaces it")
        #expect(gate.answer(choice: (second.rightIndex + 1) % 4, for: "a") == .wrong(rightMeaning: second.meanings[second.rightIndex]))
        #expect(gate.shield(for: "a")?.missed == second.meanings[second.rightIndex])
        #expect(gate.shield(for: "a")?.remaining == 4)

        await gate.recordPractice(in: store)
        let answered = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(answered.practisedToday == 2)
        let again = Gate(defaults: defaults, clock: clock)
        await again.recordPractice(in: store)
        let still = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(still.practisedToday == 2, "recorded once")
    }

    @Test func theLastPreparedCardStaysWhenNoMoreCome() async throws {
        try await seed(2)
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer().cards(count: 2))
        _ = gate.answer(choice: 0, for: "a")
        let last = try #require(gate.shield(for: "a")?.card)
        _ = gate.answer(choice: 0, for: "a")
        #expect(gate.shield(for: "a")?.card == last)
    }

    @Test func fiveRightAnswersThroughTheGateOpenTheApp() async throws {
        try await seed(6)
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer().cards(count: 6))
        var outcome: GateOutcome?
        for _ in 0..<5 { outcome = gate.answer(choice: gate.shield(for: "a")!.card.rightIndex, for: "a") }
        #expect(outcome == .passed(until: clock.now.addingTimeInterval(15 * 60)))
        #expect(gate.isOpen("a"))
    }

    @Test func nothingIsAskedWithoutAPreparedCard() {
        let gate = Gate(defaults: defaults, clock: clock)
        #expect(gate.shield(for: "a") == nil)
        #expect(gate.answer(choice: 0, for: "a") == nil)
    }

    @Test func theDeckAsksForCardsWhenFewAreLeft() async throws {
        try await seed(6)
        let gate = Gate(defaults: defaults, clock: clock)
        #expect(gate.needsCards)
        gate.refill(with: await preparer().cards(count: 6))
        #expect(!gate.needsCards)
        for _ in 0..<4 { _ = gate.answer(choice: 0, for: "a") }
        #expect(gate.needsCards)
    }

    @Test func setupPreviewsTheCardsAnAppNeedsForItsNextOpen() async throws {
        try await seed(6)
        let gate = Gate(defaults: defaults, clock: clock)
        let deck = await preparer().cards(count: 6)
        gate.refill(with: deck)
        #expect(gate.upcoming(for: "a") == Array(deck.prefix(5)), "5 for a first open")
        for _ in 0..<5 { _ = gate.answer(choice: gate.shield(for: "a")!.card.rightIndex, for: "a") }
        #expect(gate.upcoming(for: "a").count == 1, "10 are needed, but the deck has 1 left")
        #expect(gate.upcoming(for: "b").count == 1, "another app is still at 5, from the same deck")
        #expect(Gate(defaults: UserDefaults(suiteName: "none.\(UUID())")!, clock: clock).upcoming(for: "a").isEmpty)
    }
}
