import Foundation
import Testing
@testable import LiteracyKit

struct GateLedgerTests {
    let suite = ScratchDefaults.suite("GateLedgerTests")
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

    @Test func fiveRightAnswersOpenTheAppAndTheNextOpenNeedsTen() {
        #expect(rightAnswers(5) == .passed)
        #expect(ledger.isOpen("a"))
        #expect(ledger.state(for: "a").needed == 10)
        #expect(rightAnswers(9) == .right(remaining: 1))
        #expect(rightAnswers(1) == .passed && ledger.state(for: "a").needed == 15)
    }

    @Test func theClockNeverClosesAnAppOnlyUseDoes() {
        clock.now = clock.calendar.startOfDay(for: clock.now).addingTimeInterval(10 * 3600)
        _ = rightAnswers(5)
        clock.now.addTimeInterval(6 * 3600)
        #expect(ledger.isOpen("a"), "leaving the app keeps what is left of its time of use")
        ledger.timeUp(for: "a")
        #expect(!ledger.isOpen("a"), "the time of use ran out")
        #expect(ledger.state(for: "a").remaining == 10, "getting back in is the next open, 5 more")
        #expect(rightAnswers(10) == .passed)
        #expect(ledger.isOpen("a"))
    }

    @Test func aFailedLiftKeepsTheAnswersAndOpensNothing() {
        _ = rightAnswers(5)
        ledger.failLift(for: "a")
        #expect(!ledger.isOpen("a"))
        #expect(ledger.state(for: "a").liftFailed)
        ledger.liftSucceeded(for: "a")
        #expect(ledger.isOpen("a") && !ledger.state(for: "a").liftFailed)
    }

    @Test func everyAppKeepsItsOwnCount() {
        _ = rightAnswers(5, app: "a")
        #expect(ledger.state(for: "a").needed == 10)
        #expect(ledger.state(for: "b").needed == 5)
        #expect(!ledger.isOpen("b"))
    }

    @Test func midnightGoesBackToFiveButAnAppInUseKeepsWhatIsLeft() {
        let midnight = clock.calendar.startOfDay(for: clock.now).addingTimeInterval(86_400)
        clock.now = midnight.addingTimeInterval(-60)
        _ = rightAnswers(5)
        _ = rightAnswers(2)
        #expect(ledger.state(for: "a").needed == 10)
        clock.now = midnight.addingTimeInterval(60)
        #expect(ledger.isOpen("a"), "in use across midnight keeps what is left of its time")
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

    @Test func fiveWrongAnswersInARowLockTheAppForTheLockoutTimeAndARightAnswerStartsTheRunAgain() {
        let defaults = ScratchDefaults.defaults("GateLockout")
        let ledger = GateLedger(defaults: defaults, clock: clock)
        let settings = GateSettings(defaults: defaults)
        #expect(settings.lockoutMinutes == 15)
        settings.lockoutMinutes = 5
        settings.lockoutMinutes = 7
        #expect(settings.lockoutMinutes == 5, "a value outside Off, 5, 15 and 30 is ignored")
        for _ in 0..<4 { ledger.record(correct: false, rightMeaning: "x", lockoutMinutes: 5, for: "a") }
        ledger.record(correct: true, rightMeaning: "x", lockoutMinutes: 5, for: "a")
        for _ in 0..<4 { ledger.record(correct: false, rightMeaning: "x", lockoutMinutes: 5, for: "a") }
        #expect(ledger.lockedUntil(for: "a") == nil, "a right answer started the run again")
        let outcome = ledger.record(correct: false, rightMeaning: "x", lockoutMinutes: 5, for: "a")
        #expect(outcome == .locked(until: clock.now.addingTimeInterval(300)))
        #expect(ledger.lockedUntil(for: "a") == clock.now.addingTimeInterval(300))
        #expect(ledger.lockedUntil(for: "b") == nil, "other apps are not affected")
        clock.now.addTimeInterval(301)
        #expect(ledger.lockedUntil(for: "a") == nil)
    }

    @Test func aLockSurvivesMidnight() {
        let ledger = GateLedger(defaults: ScratchDefaults.defaults("GateLockMidnight"), clock: clock)
        let midnight = clock.calendar.startOfDay(for: clock.now).addingTimeInterval(86400)
        clock.now = midnight.addingTimeInterval(-60)
        for _ in 0..<5 { ledger.record(correct: false, rightMeaning: "x", lockoutMinutes: 30, for: "b") }
        let lockedB = ledger.lockedUntil(for: "b")
        clock.now = midnight.addingTimeInterval(60)
        #expect(ledger.lockedUntil(for: "b") == lockedB, "a lock set before midnight holds after it")
        #expect(lockedB != nil && lockedB! > clock.now)
    }

    @Test func offLocksNothing() {
        let ledger = GateLedger(defaults: ScratchDefaults.defaults("GateLockoutOff"), clock: clock)
        for _ in 0..<8 { ledger.record(correct: false, rightMeaning: "x", lockoutMinutes: 0, for: "a") }
        #expect(ledger.lockedUntil(for: "a") == nil)
    }
}
