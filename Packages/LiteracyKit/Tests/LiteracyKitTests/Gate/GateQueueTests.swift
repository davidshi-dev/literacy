import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 016 Story 2 / 012 Story 2: the gate and the alarm share one question queue.
@MainActor
struct GateQueueTests {
    let suite = ScratchDefaults.suite("GateQueueTests")
    let store: VocabularyStore
    let clock = FakeWallClock()
    let dictionary = StubDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var language: any LearningLanguage { SimplifiedChinese(dictionary: dictionary) }

    init() throws { store = try VocabularyStore.inMemory() }

    func gateWithCards(_ count: Int) async throws -> Gate {
        try await seedNumbers(into: store, count: count)
        let preparer = GatePreparer(store: store, language: language, native: VocabularyStore.defaultNative, clock: clock,
                                    monthSet: [], errors: .test, shuffle: { $0.sorted() })
        let gate = Gate(defaults: defaults, clock: clock, lockFile: nil)
        gate.refill(with: await preparer.cards(count: count).reversed())
        return gate
    }

    func challenge(_ gate: Gate) -> AlarmChallenge {
        AlarmChallenge(store: store, language: language, errors: .test, clock: clock, gate: gate, shuffle: { $0.sorted() })
    }

    @Test func anAlarmAnswerRemovesTheWordsPreparedCardButNotTheOneOnScreen() async throws {
        let gate = try await gateWithCards(4)
        let challenge = challenge(gate)
        await challenge.start()
        let word = try #require(challenge.session.card).word.text
        #expect(gate.upcoming(for: "a").map(\.word).contains(word))
        #expect(gate.shield(for: "a")?.card.word != word, "the deck is in the other order, so the screen shows another word")
        await challenge.dontKnow()
        let onScreen = try #require(gate.shield(for: "a")).card.word
        #expect(gate.upcoming(for: "a").count == (onScreen == word ? 4 : 3), "the card on the screen stays, the others of the word go")
        #expect(onScreen == word || !gate.upcoming(for: "a").map(\.word).contains(word))
    }

    @Test func gateAnswersAreSavedBeforeTheAlarmChoosesItsCards() async throws {
        let gate = try await gateWithCards(6)
        let card = try #require(gate.shield(for: "a")?.card)
        gate.answer(yes: card.showsRightMeaning, for: "a")
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<PracticeAnswer>()) == 0)
        await challenge(gate).start()
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<PracticeAnswer>()) == 1)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aFirstGateAnswerSavedByTheAlarmRaisesTheEnteredCount() async throws {
        let gate = try await gateWithCards(6)
        let start = StartLevel(defaults: defaults)
        let card = try #require(gate.shield(for: "a")?.card)
        gate.answer(yes: card.showsRightMeaning, for: "a")
        let alarm = AlarmChallenge(store: store, language: language, errors: .test, clock: clock, gate: gate,
                                   shuffle: { $0.sorted() }, startLevel: start)
        #expect(start.entered == 0)
        await alarm.start()
        #expect(start.entered == 1)
    }

    @Test func aRefillHoldsEachWordOnce() async throws {
        let gate = try await gateWithCards(4)
        let again = gate.upcoming(for: "a")
        let all = Gate(defaults: defaults, clock: clock, lockFile: nil)
        all.refill(with: again + again)
        #expect(all.upcoming(for: "a").count == Set(again.map(\.word)).count)
        #expect(Set(all.upcoming(for: "a").map(\.word)).count == all.upcoming(for: "a").count)
    }
}
