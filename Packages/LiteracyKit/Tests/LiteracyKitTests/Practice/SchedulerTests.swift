import Foundation
import Testing
@testable import LiteracyKit

struct SchedulerTests {
    let now = Date(timeIntervalSince1970: 1_700_000_000)

    func days(_ from: Date, to: Date) -> Double { to.timeIntervalSince(from) / 86_400 }

    @Test func aFirstRightAnswerSchedulesTheWordAndStartsARun() throws {
        let state = Scheduler.answer(MemoryState(), correct: true, at: now)
        #expect(state.run == 1)
        #expect((state.stability ?? 0) > 1)
        #expect(state.difficulty != nil)
        #expect(state.lastAnsweredAt == now)
        #expect(days(now, to: try #require(state.dueAt)) >= 1)
    }

    @Test func aFirstWrongAnswerIsDueSoonerThanARightOne() throws {
        let right = Scheduler.answer(MemoryState(), correct: true, at: now)
        let wrong = Scheduler.answer(MemoryState(), correct: false, at: now)
        #expect(wrong.run == 0)
        #expect(try #require(wrong.dueAt) < #require(right.dueAt))
        #expect((wrong.stability ?? 0) < (right.stability ?? 0))
    }

    @Test func eachRightAnswerOnTheDayItIsDuePushesTheNextDueTimeFurtherOut() throws {
        var state = Scheduler.answer(MemoryState(), correct: true, at: now)
        var interval = days(now, to: try #require(state.dueAt))
        var at = now
        for expectedRun in 2...5 {
            at = try #require(state.dueAt)
            state = Scheduler.answer(state, correct: true, at: at)
            let next = days(at, to: try #require(state.dueAt))
            #expect(next > interval)
            #expect(state.run == expectedRun)
            interval = next
        }
    }

    @Test func aWrongAnswerEndsTheRunAndShortensTheInterval() throws {
        var state = MemoryState()
        var at = now
        for _ in 0..<4 {
            state = Scheduler.answer(state, correct: true, at: at)
            at = try #require(state.dueAt)
        }
        let before = try #require(state.stability)
        let after = Scheduler.answer(state, correct: false, at: at)
        #expect(after.run == 0)
        #expect(try #require(after.stability) < before)
    }

    @Test func difficultyStaysBetweenOneAndTen() throws {
        var state = MemoryState()
        var at = now
        for i in 0..<60 {
            state = Scheduler.answer(state, correct: i % 7 != 0, at: at)
            at = try #require(state.dueAt)
            #expect((1...10).contains(try #require(state.difficulty)))
        }
    }

    @Test func familiarityFollowsTheRunInBands() {
        let bands: [(Int, Familiarity)] = [(0, .unfamiliar), (1, .unfamiliar), (2, .recognize), (3, .know),
                                           (4, .know), (5, .confident), (40, .confident)]
        for (run, level) in bands { #expect(Scheduler.familiarity(forRun: run) == level, "run \(run)") }
    }

    @Test func aHandSetLevelStartsTheRunAtTheBandAndSchedulesFromIt() throws {
        let starts: [(Familiarity, Int, Double)] = [(.unfamiliar, 0, 0.5), (.recognize, 2, 4), (.know, 3, 14), (.confident, 5, 30)]
        for (level, run, stability) in starts {
            let state = Scheduler.settingFamiliarity(level, from: MemoryState(), at: now)
            #expect(state.run == run)
            #expect(state.stability == stability)
            #expect(Scheduler.familiarity(forRun: state.run) == level)
            #expect(days(now, to: try #require(state.dueAt)) == max(1, stability.rounded()))
        }
    }

    @Test func settingFullyFamiliarClearsTheSchedule() {
        let scheduled = Scheduler.answer(MemoryState(), correct: true, at: now)
        let state = Scheduler.settingFamiliarity(.fullyFamiliar, from: scheduled, at: now)
        #expect(state.dueAt == nil)
    }

    @Test func aWordNeverAnsweredStartsItsRunFromItsFamiliarity() {
        #expect(Scheduler.startingRun(of: .unfamiliar) == 0)
        #expect(Scheduler.startingRun(of: .recognize) == 2)
        #expect(Scheduler.startingRun(of: .know) == 3)
        #expect(Scheduler.startingRun(of: .confident) == 5)
    }
}
