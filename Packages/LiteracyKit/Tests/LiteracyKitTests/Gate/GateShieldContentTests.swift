import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct GateShieldContentTests {
    let suite = "GateShieldContentTests.\(UUID().uuidString)"
    let store: VocabularyStore
    let clock = FakeWallClock()
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    init() throws { store = try VocabularyStore.inMemory() }

    func gateWithCards() async throws -> Gate {
        let dictionary = FrequentDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })
        for (i, (text, pinyin, meaning)) in PracticeSessionTests.numbers.prefix(6).enumerated() {
            try await store.collect([Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))])
        }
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
            outcome = tap(gate, card.rightIndex == 0 ? .primary : .more(card.rightIndex - 1), errors: errors, lift: lift)
        }
        return outcome
    }

    @Test func theScreenShowsTheWordThePromptTheCountLeftAndTheFirstMeaningAsThePrimaryButton() async throws {
        let gate = try await gateWithCards()
        let shield = try #require(gate.shield(for: "a"))
        let content = GateShieldContent(shield)
        #expect(content.title.contains(shield.card.word))
        #expect(content.subtitle.contains("Choose the meaning"))
        #expect(content.subtitle.contains("5 more"))
        #expect(content.primary == shield.card.meanings[0])
        #expect(content.secondary == "More")
    }

    @Test func theCountIsPerApp() async throws {
        let gate = try await gateWithCards()
        gate.answer(choice: gate.shield(for: "a")!.card.rightIndex, for: "a")
        #expect(GateShieldContent(gate.shield(for: "a")).subtitle.contains("4 more"))
        #expect(GateShieldContent(gate.shield(for: "b")).subtitle.contains("5 more"))
    }

    @Test func aWrongAnswerSaysSoWithTheRightMeaningOnTheNextCard() async throws {
        let gate = try await gateWithCards()
        let card = try #require(gate.shield(for: "a")).card
        gate.answer(choice: (card.rightIndex + 1) % 4, for: "a")
        let content = GateShieldContent(gate.shield(for: "a"))
        #expect(content.subtitle.contains("Not quite"))
        #expect(content.subtitle.contains(card.rightMeaning))
        #expect(content.subtitle.contains("5 more"), "a wrong answer does not count")
    }

    @Test func withoutAPreparedCardItSaysToOpenTheAppAndOffersNoMeanings() {
        let content = GateShieldContent(Gate(defaults: defaults).shield(for: "a"))
        #expect(content.title == "No cards ready")
        #expect(content.subtitle == "Open Literacy once to prepare cards, then come back.")
        #expect(content.primary == nil)
        #expect(content.secondary == nil)
    }

    @Test func theOtherThreeMeaningsAreTheMoreChoices() async throws {
        let gate = try await gateWithCards()
        let shield = try #require(gate.shield(for: "a"))
        let content = GateShieldContent(shield)
        #expect(content.others == Array(shield.card.meanings.dropFirst()))
        #expect(content.others.count == 3)
        #expect(GateShieldContent(nil).others.isEmpty)
    }

    @Test func aTapOnTheFirstMeaningAnswersWithIt() async throws {
        let gate = try await gateWithCards()
        let card = try #require(gate.shield(for: "a")).card
        let outcome = try #require(tap(gate, .primary))
        #expect(card.rightIndex == 0 ? outcome == .right(remaining: 4) : outcome == .wrong(rightMeaning: card.rightMeaning))
    }

    @Test func aTapOnAMoreChoiceAnswersWithThatMeaning() async throws {
        let gate = try await gateWithCards()
        let card = try #require(gate.shield(for: "a")).card
        let others = Array(card.meanings.dropFirst())
        let right = try #require(others.firstIndex(of: card.rightMeaning))
        #expect(tap(gate, .more(right)) == .right(remaining: 4))
    }

    @Test func aWrongMoreChoiceDoesNotCountAndNamesTheRightMeaning() async throws {
        let gate = try await gateWithCards()
        let card = try #require(gate.shield(for: "a")).card
        let others = Array(card.meanings.dropFirst())
        let wrong = try #require(others.firstIndex { $0 != card.rightMeaning })
        #expect(tap(gate, .more(wrong)) == .wrong(rightMeaning: card.rightMeaning))
        #expect(gate.shield(for: "a")?.remaining == 5)
    }

    @Test func openingTheMoreMenuAnswersNothing() async throws {
        let gate = try await gateWithCards()
        let before = gate.shield(for: "a")
        #expect(tap(gate, .openMore) == nil)
        #expect(gate.shield(for: "a") == before)
    }

    @Test func theFifthRightTapPassesAndOpensTheAppForTheAllowedTime() async throws {
        let gate = try await gateWithCards()
        var outcome: GateOutcome?
        for _ in 0..<5 {
            let card = try #require(gate.shield(for: "a")).card
            outcome = tap(gate, card.rightIndex == 0 ? .primary : .more(card.rightIndex - 1))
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
        #expect(gate.answer(choice: 0, for: "a") == nil, "no card is asked")
        let content = gate.content(for: "a")
        #expect(content.title.contains("couldn't be opened"))
        #expect(content.subtitle.contains("Open Literacy to fix app blocking"))
        #expect(content.primary == nil && content.secondary == nil && content.others.isEmpty)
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
