import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct GateShieldContentTests {
    let suite = ScratchDefaults.suite("GateShieldContentTests")
    let store: VocabularyStore
    let clock = FakeWallClock()
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    init() throws { store = try VocabularyStore.inMemory() }

    func gateWithCards() async throws -> Gate {
        let dictionary = StubDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })
        try await seedNumbers(into: store)
        let preparer = GatePreparer(store: store, language: SimplifiedChinese(dictionary: dictionary), clock: clock,
                                    monthSet: [], errors: .test, shuffle: { $0.sorted() })
        let gate = Gate(defaults: defaults, clock: clock)
        gate.refill(with: await preparer.cards(count: 5))
        return gate
    }

    func tap(_ gate: Gate, _ tap: GateTap, errors: ErrorReporter = .test, lift: (Int) throws -> Void = { _ in }) -> GateOutcome? {
        gate.tap(tap, for: "a", errors: errors, lift: lift)
    }

    func passOnce(_ gate: Gate, errors: ErrorReporter = .test, lift: (Int) throws -> Void = { _ in }) throws -> GateOutcome? {
        var outcome: GateOutcome?
        for _ in 0..<5 {
            let card = try #require(gate.shield(for: "a")).card
            outcome = tap(gate, card.rightTap, errors: errors, lift: lift)
        }
        return outcome
    }

    @Test func theScreenShowsTheWordTheQuestionTheCountLeftAndYesAndNo() async throws {
        let gate = try await gateWithCards()
        let shield = try #require(gate.shield(for: "a"))
        let content = GateShieldContent(shield)
        #expect(content.title.contains(shield.card.word))
        #expect(content.subtitle.contains("Does it mean \(shield.card.shown)?"))
        #expect(content.subtitle.contains("5 more"))
        #expect(content.primary == "Yes")
        #expect(content.secondary == "No")
    }

    @Test func fiveWrongAnswersInARowDrawNoCardAndSayLockedAndUntilWhen() async throws {
        let gate = try await gateWithCards()
        for _ in 0..<5 { gate.answer(yes: !gate.shield(for: "a")!.card.showsRightMeaning, for: "a") }
        let content = gate.content(for: "a")
        #expect(content.title == "Locked for guessing")
        #expect(content.subtitle.contains(clock.now.addingTimeInterval(15 * 60).formatted(date: .omitted, time: .shortened)))
        #expect(content.primary == nil && content.secondary == nil)
        #expect(gate.content(for: "b").primary == "Yes", "another app is not locked")
    }

    @Test func theCountIsPerApp() async throws {
        let gate = try await gateWithCards()
        gate.answer(yes: gate.shield(for: "a")!.card.showsRightMeaning, for: "a")
        #expect(GateShieldContent(gate.shield(for: "a")).subtitle.contains("4 more"))
        #expect(GateShieldContent(gate.shield(for: "b")).subtitle.contains("5 more"))
    }

    @Test func aWrongAnswerSaysSoWithTheRightMeaningOnTheNextCard() async throws {
        let gate = try await gateWithCards()
        let card = try #require(gate.shield(for: "a")).card
        gate.answer(yes: !card.showsRightMeaning, for: "a")
        let content = GateShieldContent(gate.shield(for: "a"))
        #expect(content.subtitle.contains("Not quite"))
        #expect(content.subtitle.contains(card.rightMeaning))
        #expect(content.subtitle.contains(try #require(card.reading)))
        #expect(content.subtitle.contains("5 more"), "a wrong answer does not count")
        let bare = GateShieldContent(GateShield(card: card, remaining: 5, missed: "one", missedReading: nil))
        #expect(bare.subtitle.contains("Not quite: it means one."))
        #expect(content.subtitle.contains("Not quite: \(card.reading!) means "))
    }

    @Test func withoutAPreparedCardItSaysToOpenTheAppAndOffersNoMeanings() {
        let content = GateShieldContent(Gate(defaults: defaults).shield(for: "a"))
        #expect(content.title == "No cards ready")
        #expect(content.subtitle == "Open Literacy once to prepare cards, then come back.")
        #expect(content.primary == nil)
        #expect(content.secondary == nil)
    }

    @Test func aRightTapCountsAndAWrongTapDoesNotAndNamesTheRightMeaning() async throws {
        let gate = try await gateWithCards()
        let card = try #require(gate.shield(for: "a")).card
        #expect(tap(gate, card.rightTap) == .right(remaining: 4))
        let next = try #require(gate.shield(for: "a")).card
        #expect(tap(gate, next.rightTap == .yes ? .no : .yes) == .wrong(rightMeaning: next.rightMeaning))
        #expect(gate.shield(for: "a")?.remaining == 4)
    }

    @Test func theFifthRightTapPassesAndOpensTheAppForTheAllowedTime() async throws {
        let gate = try await gateWithCards()
        var outcome: GateOutcome?
        for _ in 0..<5 {
            let card = try #require(gate.shield(for: "a")).card
            outcome = tap(gate, card.rightTap)
        }
        #expect(outcome == .passed)
        #expect(gate.isOpen("a"))
        #expect(!gate.isOpen("b"))
    }

    @Test func thePassLiftsTheBlockForTheAllowedMinutesOnce() async throws {
        let gate = try await gateWithCards()
        var lifted: [Int] = []
        _ = try passOnce(gate) { lifted.append($0) }
        #expect(lifted == [15])
    }

    struct LiftFailed: Error {}

    @Test func ifLiftingFailsTheAnswersStillCountAndNoMoreCardsAreAsked() async throws {
        let gate = try await gateWithCards()
        let log = ErrorLog()
        let outcome = try passOnce(gate, errors: log.reporter) { _ in throw LiftFailed() }
        #expect(outcome == .unlockFailed)
        #expect(!gate.isOpen("a"))
        #expect(gate.unlockFailed(for: "a"))
        #expect(gate.answer(yes: true, for: "a") == nil, "no card is asked")
        let content = gate.content(for: "a")
        #expect(content.title.contains("couldn't be opened"))
        #expect(content.subtitle.contains("Open Literacy to fix app blocking"))
        #expect(content.primary == nil && content.secondary == nil)
        #expect(GateStats(defaults: defaults, clock: clock).today.passes == 1, "the pass was earned")
        #expect(try await log.recorded().map(\.stage) == ["gateLift"])
    }

    @Test func onceTheBlockCanBeLiftedTheAppOpensWithoutMoreAnswers() async throws {
        let gate = try await gateWithCards()
        _ = try passOnce(gate) { _ in throw LiftFailed() }
        var lifted: [Int] = []
        gate.retryUnlock(for: "a", errors: .test) { lifted.append($0) }
        #expect(lifted == [15])
        #expect(gate.isOpen("a") && !gate.unlockFailed(for: "a"))
        #expect(gate.shield(for: "a")?.remaining == 10, "the next open needs 10")
        gate.retryUnlock(for: "a", errors: .test) { lifted.append($0) }
        #expect(lifted == [15], "nothing to retry")
    }

    @Test func whenTheTimeOfUseRunsOutTheAppIsClosedAndTheNextOpenNeedsFiveMore() async throws {
        clock.now = clock.calendar.startOfDay(for: clock.now).addingTimeInterval(10 * 3600)
        let gate = try await gateWithCards()
        _ = try passOnce(gate)
        clock.now.addTimeInterval(3 * 3600)
        #expect(gate.isOpen("a"), "leaving the app and coming back later keeps what is left")
        gate.timeUp(for: "a")
        #expect(!gate.isOpen("a"))
        #expect(gate.shield(for: "a")?.remaining == 10)
    }

    @Test func theCardShowsTheWordWithoutItsReading() async throws {
        let gate = try await gateWithCards()
        let shield = try #require(gate.shield(for: "a"))
        #expect(shield.card.reading != nil)
        #expect(GateShieldContent(shield).title == shield.card.word)
    }
}

extension GateCard {
    /// The tap that answers the card rightly.
    var rightTap: GateTap { showsRightMeaning ? .yes : .no }
}
