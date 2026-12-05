import Foundation
import os
import SwiftData
import Testing
@testable import LiteracyKit

@MainActor
struct GateCardTests {
    let suite = ScratchDefaults.suite("GateCardTests")
    let store: VocabularyStore
    let clock = FakeWallClock()
    let dictionary = StubDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var language: any LearningLanguage { SimplifiedChinese(dictionary: dictionary) }

    init() throws { store = try VocabularyStore.inMemory() }

    func seed(_ count: Int) async throws { try await seedNumbers(into: store, count: count) }

    func preparer(set: [SetWord] = []) -> GatePreparer {
        GatePreparer(store: store, language: language, native: VocabularyStore.defaultNative, clock: clock,
                     monthSet: set, errors: .test, shuffle: { $0.sorted() })
    }

    @Test func cardsAskAboutOneMeaningHalfRightAndHalfAWrongOneDrawnAsPracticeDrawsThem() async throws {
        try await seed(6)
        let cards = await preparer().cards(count: 6)
        #expect(cards.count == 6)
        #expect(Set(cards.map(\.word)).count == 6, "one card per word")
        for card in cards {
            let expected = PracticeSessionTests.numbers.first { $0.0 == card.word }?.2
            #expect(card.rightMeaning == expected)
            #expect(card.entryID != nil)
            if !card.showsRightMeaning {
                #expect(PracticeSessionTests.numbers.map(\.2).contains(card.shown), "a wrong meaning is another word's")
            }
        }
        #expect(cards.filter(\.showsRightMeaning).count == 3)
    }

    @Test func whichCardsShowTheRightMeaningIsLeftToTheShuffle() async throws {
        try await seed(6)
        let sorted = await preparer().cards(count: 6).map(\.showsRightMeaning)
        let reversed = await GatePreparer(store: store, language: language, native: VocabularyStore.defaultNative, clock: clock,
                                          monthSet: [], errors: .test, shuffle: { $0.sorted().reversed() }).cards(count: 6).map(\.showsRightMeaning)
        #expect(sorted != reversed, "the order comes from the shuffle, not from the position")
    }

    /// Building the deck chooses words and reads the store for every card; none of it may run on the main thread.
    @Test func buildingTheDeckRunsNoStoreJobOnTheMainThread() async throws {
        try await seed(6)
        let cards = await preparer().cards(count: 5)
        #expect(cards.count == 5)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func anEmptyListUsesTheMonthsWordOfTheHourSet() async throws {
        let set = [SetWord(word: "八", reading: "bā", meaning: "eight"), SetWord(word: "九", reading: "jiǔ", meaning: "nine")]
        let cards = await preparer(set: set).cards(count: 2)
        #expect(cards.map(\.word) == ["八", "九"])
        #expect(cards.allSatisfy { $0.entryID == nil })
        #expect(cards[0].rightMeaning == "eight")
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
        let one = try #require(gate.shield(for: "a")?.card)
        #expect(gate.answer(yes: one.showsRightMeaning, for: "a") == .right(remaining: 4))
        let two = try #require(gate.shield(for: "a")?.card)
        #expect(two.word != one.word, "the next card replaces it")
        #expect(gate.answer(yes: !two.showsRightMeaning, for: "a") == .wrong(rightMeaning: two.rightMeaning))
        #expect(gate.shield(for: "a")?.missed == two.rightMeaning)
        #expect(gate.shield(for: "a")?.remaining == 4)

        await gate.recordPractice(in: store, errors: .test, startLevel: nil)
        let answered = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(answered.practisedToday == 2)
        let again = Gate(defaults: defaults, clock: clock)
        await again.recordPractice(in: store, errors: .test, startLevel: nil)
        let still = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(still.practisedToday == 2, "recorded once")
    }

    @Test func askedCardsComeAgainReshuffledNeverTheSameCardTwiceInARow() async throws {
        try await seed(3)
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil, shuffle: { $0 })
        gate.refill(with: await preparer().cards(count: 3))
        var shown: [GateCard] = []
        for _ in 0..<9 {
            shown.append(try #require(gate.shield(for: "a")).card)
            _ = gate.answer(yes: true, for: "a")
        }
        #expect(Set(shown.prefix(3).map(\.word)).count == 3)
        #expect(Set(shown.suffix(6).map(\.word)).count == 3, "the asked ones come again")
        #expect(zip(shown, shown.dropFirst()).allSatisfy { $0 != $1 }, "an identity shuffle would repeat the last card")
    }

    @Test func whenTheCardsRunOutTheWrongOnesComeBackFirstThenTheRightOnes() async throws {
        try await seed(4)
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil, shuffle: { $0 })
        gate.refill(with: await preparer().cards(count: 4))
        var first: [GateCard] = []
        for right in [false, true, false, true] {
            let card = try #require(gate.shield(for: "a")).card
            first.append(card)
            _ = gate.answer(yes: right == card.showsRightMeaning, for: "a")
        }
        let again = (0..<4).compactMap { _ in
            let word = gate.shield(for: "a")?.card.word
            _ = gate.answer(yes: true, for: "a")
            return word
        }
        #expect(again == [first[0], first[2], first[1], first[3]].map(\.word), "the two missed, then the two right")
    }

    @Test func aCardComingBackChoosesAgainAndAWrongMeaningDiffersFromLastTime() async throws {
        try await seed(4)
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil, shuffle: { $0.reversed() })
        gate.refill(with: await preparer().cards(count: 4))
        var before: [String: String] = [:]
        for _ in 0..<4 {
            let card = try #require(gate.shield(for: "a")).card
            before[card.word] = card.shown
            _ = gate.answer(yes: true, for: "a")
        }
        for _ in 0..<4 {
            let card = try #require(gate.shield(for: "a")).card
            #expect(!card.showsRightMeaning, "the shuffle puts a wrong meaning first")
            #expect(card.shown != before[card.word], "a wrong one differs from the one shown last time")
            _ = gate.answer(yes: false, for: "a")
        }
    }

    private func answeredGate() async throws -> (gate: Gate, cards: [GateCard], answered: [String]) {
        try await seed(4)
        let cards = await preparer().cards(count: 4)
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil)
        gate.refill(with: cards)
        var answered: [String] = []
        for right in [true, false] {
            let card = try #require(gate.shield(for: "a")).card
            answered.append(card.word)
            _ = gate.answer(yes: right == card.showsRightMeaning, for: "a")
        }
        return (gate, cards, answered)
    }

    private func kept(_ key: String) throws -> [String] {
        try JSONDecoder().decode([GateCard].self, from: try #require(defaults.data(forKey: key))).map(\.word)
    }

    @Test func aWordStillInToLearnStaysAskedAndMissedWhenTheNewBatchLeavesItOut() async throws {
        let (gate, cards, answered) = try await answeredGate()
        let batch = cards.filter { !answered.contains($0.word) }
        gate.refill(with: batch, toLearn: Set(cards.map(\.word)))
        #expect(try kept(Gate.askedKey) == [answered[0]])
        #expect(try kept(Gate.missedKey) == [answered[1]])
    }

    @Test func aWordGoneFromToLearnLeavesAskedAndMissed() async throws {
        let (gate, cards, answered) = try await answeredGate()
        gate.refill(with: cards, toLearn: Set(cards.map(\.word)).subtracting([answered[0]]))
        #expect(try kept(Gate.askedKey) == [], "the deleted word left the right ones")
        #expect(try kept(Gate.missedKey) == [answered[1]])
    }

    @Test func thePreparerReadsTheToLearnWordsAndNoOthers() async throws {
        try await seed(3)
        let words = try #require(await preparer().toLearnWords())
        #expect(words == Set(PracticeSessionTests.numbers.prefix(3).map(\.0)))
    }

    @Test func aSingleCardCannotAvoidRepeating() async throws {
        try await seed(1)
        for _ in 0..<40 {
            let fresh = UserDefaults(suiteName: ScratchDefaults.suite("GateCardTests"))!
            let gate = Gate(defaults: fresh, clock: clock, lockFile: nil)
            gate.refill(with: await preparer().cards(count: 1))
            let only = try #require(gate.shield(for: "a")).card
            _ = gate.answer(yes: true, for: "a")
            let again = try #require(gate.shield(for: "a")).card
            #expect(again.word == only.word, "the one word comes again")
            #expect(again.shown == again.rightMeaning || again.shown != only.shown, "a wrong meaning is never the one shown before")
        }
    }

    @Test func aCardStoredWithoutWrongMeaningsStillReads() throws {
        let json = #"{"word":"词","reading":"cí","shown":"x","rightMeaning":"y"}"#
        let card = try JSONDecoder().decode(GateCard.self, from: Data(json.utf8))
        #expect(card.word == "词" && card.shown == "x" && card.rightMeaning == "y")
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil)
        defaults.set(Data("[\(json)]".utf8), forKey: Gate.cardsKey)
        #expect(gate.shield(for: "a")?.card.word == "词", "the blocking screen has a card")
    }

    @Test func theCardsWantedFollowEachAppsCount() async throws {
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil)
        #expect(gate.cardsWanted(for: []) == 0)
        #expect(gate.cardsWanted(for: ["a"]) == 30, "5, 10 and 15")
        #expect(gate.cardsWanted(for: ["a", "b"]) == 60)
        try await seed(8)
        gate.refill(with: await preparer().cards(count: 8))
        for _ in 0..<5 { _ = gate.answer(yes: gate.shield(for: "a")!.card.showsRightMeaning, for: "a") }
        #expect(gate.cardsWanted(for: ["a"]) == 10 + 15 + 20, "a has passed once")
        #expect(gate.needsCards(for: ["a"]))
        #expect(!gate.needsCards(for: []))
    }

    @Test func fiveRightAnswersThroughTheGateOpenTheApp() async throws {
        try await seed(6)
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer().cards(count: 6))
        var outcome: GateOutcome?
        for _ in 0..<5 { outcome = gate.answer(yes: gate.shield(for: "a")!.card.showsRightMeaning, for: "a") }
        #expect(outcome == .passed)
        #expect(gate.isOpen("a"))
    }

    @Test func nothingIsAskedWithoutAPreparedCard() {
        let gate = Gate(defaults: defaults, clock: clock)
        #expect(gate.shield(for: "a") == nil)
        #expect(gate.answer(yes: true, for: "a") == nil)
    }

    @Test func theDeckAsksForCardsWhenFewerThanTheAppsNeedAreLeft() async throws {
        try await seed(6)
        let gate = Gate(defaults: defaults, clock: clock)
        #expect(!gate.needsCards(for: []))
        #expect(gate.needsCards(for: ["a"]))
        gate.refill(with: await preparer().cards(count: gate.cardsWanted(for: ["a"])))
        #expect(gate.needsCards(for: ["a"]), "only 6 words exist, fewer than 30")
        #expect(gate.cardsWanted(for: ["a"]) > 6)
    }

    @Test func setupPreviewsTheCardsAnAppNeedsForItsNextOpen() async throws {
        try await seed(6)
        let gate = Gate(defaults: defaults, clock: clock)
        let deck = await preparer().cards(count: 6)
        gate.refill(with: deck)
        #expect(gate.upcoming(for: "a") == Array(deck.prefix(5)), "5 for a first open")
        for _ in 0..<5 { _ = gate.answer(yes: gate.shield(for: "a")!.card.showsRightMeaning, for: "a") }
        #expect(gate.upcoming(for: "a").count == 1, "10 are needed, but the deck has 1 left")
        #expect(gate.upcoming(for: "b").count == 1, "another app is still at 5, from the same deck")
        #expect(Gate(defaults: ScratchDefaults.defaults("none"), clock: clock).upcoming(for: "a").isEmpty)
    }

    // MARK: Recording and refilling

    @Test func answersTheStoreCannotRecordStayWaitingAndTheErrorIsRecorded() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "store.sqlite")
        let real = try VocabularyStore.local(at: url)
        for (i, (text, pinyin, meaning)) in PracticeSessionTests.numbers.prefix(3).enumerated() {
            try await real.collect([Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))])
        }
        let gate = Gate(defaults: defaults, clock: clock)
        let prepared = GatePreparer(store: real, language: language, clock: clock, monthSet: [], errors: .test, shuffle: { $0.sorted() })
        gate.refill(with: await prepared.cards(count: 3))
        _ = gate.answer(yes: true, for: "a")
        _ = gate.answer(yes: true, for: "a")
        let log = ErrorLog()
        await gate.recordPractice(in: try .readOnly(at: url), errors: log.reporter, startLevel: nil)
        #expect(try await log.recorded().map(\.stage).first == "gatePractice")
        await gate.recordPractice(in: real, errors: .test, startLevel: nil)
        let counts = try await real.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(counts.practisedToday == 2, "both kept and recorded by the next run")
    }

    @Test func anAnswerForADeletedWordIsDroppedAndTheNextOneIsSaved() async throws {
        try await seed(2)
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer().cards(count: 2))
        let first = try #require(gate.shield(for: "a")?.card)
        _ = gate.answer(yes: true, for: "a")
        _ = gate.answer(yes: true, for: "a")
        try store.delete(try #require(try store.entry(for: first.word)))
        let log = ErrorLog()
        await gate.recordPractice(in: store, errors: log.reporter, startLevel: nil)
        let counts = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(counts.practisedToday == 1, "the live word's answer is saved")
        #expect(try await log.recorded().isEmpty)
        let again = Gate(defaults: defaults, clock: clock)
        await again.recordPractice(in: store, errors: .test, startLevel: nil)
        let after = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(after.practisedToday == 1, "nothing is left waiting")
    }

    @Test func twoRunsAtOnceRecordTheAnswersOnce() async throws {
        try await seed(3)
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer().cards(count: 3))
        for _ in 0..<2 { _ = gate.answer(yes: true, for: "a") }
        let store = store
        async let first: Void = Task.detached { await gate.recordPractice(in: store, errors: .test, startLevel: nil) }.value
        async let second: Void = Task.detached { await gate.recordPractice(in: store, errors: .test, startLevel: nil) }.value
        _ = await (first, second)
        let counts = try await store.practiceCounts(language: "zh-Hans", native: VocabularyStore.defaultNative, newPerDay: 10, clock: clock)
        #expect(counts.practisedToday == 2)
    }

    static func card(_ word: String) throws -> GateCard {
        let json = #"{"word":"\#(word)","shown":"a","rightMeaning":"a","wrongs":[]}"#
        return try JSONDecoder().decode(GateCard.self, from: Data(json.utf8))
    }

    @Test func aRefillWhileAnAnswerIsBeingGivenNeverBringsAnAnsweredCardBack() throws {
        let lockFile = FileManager.default.temporaryDirectory.appending(path: "gate-\(UUID().uuidString).lock")
        let answering = Gate(defaults: defaults, clock: clock, lockFile: lockFile)
        let refilling = Gate(defaults: defaults, clock: clock, lockFile: lockFile)
        answering.refill(with: try (0..<60).map { try Self.card("first\($0)") })
        let batches = try (0..<150).map { batch in try (0..<60).map { try Self.card("b\(batch)-\($0)") } }
        let answered = OSAllocatedUnfairLock(initialState: [String]())
        DispatchQueue.concurrentPerform(iterations: 2) { role in
            if role == 0 {
                for _ in 0..<40 {
                    guard let front = answering.shield(for: "a")?.card.word else { continue }
                    answering.answer(yes: true, for: "a")
                    answered.withLock { $0.append(front) }
                }
            } else {
                for batch in batches { refilling.refill(with: batch) }
            }
        }
        let words = answered.withLock { $0 }
        #expect(Set(words).count == words.count, "an answered card came back to the front \(words)")
    }

    @Test func buildingTheDeckNeverLooksUpCommonWordsOnTheMainThread() async throws {
        let spy = ThreadSpy(common: dictionary.common)
        let language = SimplifiedChinese(dictionary: spy)
        let preparer = GatePreparer(store: store, language: language, clock: clock, monthSet: [], errors: .test, shuffle: { $0.sorted() })
        let cards = await preparer.cards(count: 4)
        #expect(cards.count == 4)
        #expect(!spy.commonWordsThreads.isEmpty)
        #expect(!spy.commonWordsThreads.contains(true), "a common-words lookup ran on the main thread")
    }

    @Test func theGateAsksNoCardWhileAnAppIsLocked() async throws {
        try await seed(3)
        GateSettings(defaults: defaults).lockoutMinutes = 30
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil)
        gate.refill(with: await preparer().cards(count: 3))
                func wrong() -> Bool { !gate.shield(for: "a")!.card.showsRightMeaning }
        for _ in 0..<4 { #expect(gate.answer(yes: wrong(), for: "a") != nil) }
        #expect(gate.answer(yes: wrong(), for: "a") == .locked(until: clock.now.addingTimeInterval(1800)))
        #expect(gate.lockedUntil(for: "a") == clock.now.addingTimeInterval(1800))
        #expect(gate.answer(yes: true, for: "a") == nil)
        #expect(gate.answer(yes: true, for: "b") != nil, "another app still gets cards")
    }
}

/// A dictionary that notes the thread of each common-words lookup.
final class ThreadSpy: DictionaryLookup, @unchecked Sendable {
    private let inner: StubDictionary
    private let lock = NSLock()
    private var threads: [Bool] = []
    var commonWordsThreads: [Bool] { lock.withLock { threads } }
    init(common: [WordToken]) { inner = StubDictionary(common: common) }
    func readings(for simplified: String) -> [Reading] { inner.readings(for: simplified) }
    func contains(_ simplified: String) -> Bool { inner.contains(simplified) }
    func words(meaning: String, limit: Int) -> [WordToken] { inner.words(meaning: meaning, limit: limit) }
    func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] {
        lock.withLock { threads.append(Thread.isMainThread) }
        return inner.commonWords(limit: limit, excluding: excluding)
    }
}
