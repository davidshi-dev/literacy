import Foundation
import Testing
@testable import LiteracyKit

struct GateLedgerTests {
    let suite = "GateLedgerTests.\(UUID().uuidString)"
    let clock = FakeWallClock(Date(timeIntervalSince1970: 1_700_000_000))
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var ledger: GateLedger { GateLedger(defaults: defaults, clock: clock) }

    func rightAnswers(_ count: Int, app: String = "a") -> GateOutcome? {
        var last: GateOutcome?
        for _ in 0..<count { last = ledger.record(correct: true, rightMeaning: "m", for: app) }
        return last
    }

    @Test func allowedTimeIsFiveFifteenOrThirtyAndDefaultsToFifteen() {
        let settings = GateSettings(defaults: defaults)
        #expect(settings.allowedMinutes == 15)
        settings.allowedMinutes = 30
        #expect(settings.allowedMinutes == 30)
        settings.allowedMinutes = 7
        #expect(settings.allowedMinutes == 30, "a value outside 5, 15 and 30 is ignored")
    }

    @Test func aNewAppNeedsFiveRightAnswersAndWrongOnesDoNotCount() {
        #expect(ledger.state(for: "a").remaining == 5)
        #expect(ledger.record(correct: false, rightMeaning: "one", for: "a") == .wrong(rightMeaning: "one"))
        #expect(ledger.state(for: "a").remaining == 5)
        #expect(ledger.record(correct: true, rightMeaning: "m", for: "a") == .right(remaining: 4))
        #expect(!ledger.isOpen("a"))
    }

    @Test func fiveRightAnswersOpenTheAppForTheAllowedTimeAndTheNextOpenNeedsTen() {
        GateSettings(defaults: defaults).allowedMinutes = 5
        #expect(rightAnswers(5) == .passed(until: clock.now.addingTimeInterval(300)))
        #expect(ledger.isOpen("a"))
        clock.now.addTimeInterval(299)
        #expect(ledger.isOpen("a"))
        clock.now.addTimeInterval(2)
        #expect(!ledger.isOpen("a"), "blocked again when the allowed time is over")
        #expect(ledger.state(for: "a").needed == 10)
        #expect(rightAnswers(9) == .right(remaining: 1))
        #expect(rightAnswers(1) != nil && ledger.state(for: "a").needed == 15)
    }

    @Test func everyAppKeepsItsOwnCount() {
        _ = rightAnswers(5, app: "a")
        #expect(ledger.state(for: "a").needed == 10)
        #expect(ledger.state(for: "b").needed == 5)
        #expect(!ledger.isOpen("b"))
    }

    @Test func midnightGoesBackToFiveButAnOpenAppKeepsItsTime() {
        let midnight = clock.calendar.startOfDay(for: clock.now).addingTimeInterval(86_400)
        clock.now = midnight.addingTimeInterval(-60)
        _ = rightAnswers(5)
        _ = rightAnswers(2)
        #expect(ledger.state(for: "a").needed == 10)
        clock.now = midnight.addingTimeInterval(60)
        #expect(ledger.isOpen("a"), "opened across midnight keeps its allowed time")
        #expect(ledger.state(for: "a").needed == 5)
        #expect(ledger.state(for: "a").remaining == 5, "answers toward an unfinished open go too")
    }

    @Test func aWrongAnswerIsRememberedUntilTheNextAnswer() {
        _ = ledger.record(correct: false, rightMeaning: "one", for: "a")
        #expect(ledger.state(for: "a").missed == "one")
        _ = ledger.record(correct: true, rightMeaning: "m", for: "a")
        #expect(ledger.state(for: "a").missed == nil)
    }

    @Test func statsCountGatesPassedAndCardsAnsweredToday() {
        _ = rightAnswers(5)
        _ = ledger.record(correct: false, rightMeaning: "m", for: "a")
        let today = GateStats(defaults: defaults, clock: clock).today
        #expect(today == GateTally(passes: 1, answered: 6))
    }

    @Test func statsCountTheCalendarWeekAndKeepTwoWeeks() {
        _ = rightAnswers(5)
        let first = clock.now
        clock.now = clock.calendar.dateInterval(of: .weekOfYear, for: first)!.end.addingTimeInterval(3_600)
        _ = rightAnswers(5)
        var stats = GateStats(defaults: defaults, clock: clock)
        #expect(stats.today == GateTally(passes: 1, answered: 5))
        #expect(stats.thisWeek == GateTally(passes: 1, answered: 5), "last week is not this week")
        clock.now = first
        stats = GateStats(defaults: defaults, clock: clock)
        #expect(stats.thisWeek == GateTally(passes: 1, answered: 5))
        for day in 1...30 {
            clock.now = first.addingTimeInterval(Double(day) * 86_400)
            _ = rightAnswers(1)
        }
        #expect(GateStats(defaults: defaults, clock: clock).dayCount <= 14)
    }
}
