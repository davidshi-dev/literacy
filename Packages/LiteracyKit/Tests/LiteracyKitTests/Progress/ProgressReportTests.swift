import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 020 Story 1 and 2: a list's weekly numbers, rebuilt past weeks, closed weeks and reading coverage, from seeded
/// dated answers and sightings. Weeks start on Monday (UTC in the fake clock).
@MainActor
struct ProgressReportTests {
    static let monday = Date(timeIntervalSince1970: 1_699_833_600)   // 2023-11-13 00:00 UTC
    let store: VocabularyStore
    let clock = FakeWallClock(ProgressReportTests.monday.addingTimeInterval(18 * 86_400 + 3_600))   // Thursday, week 2

    init() throws { store = try VocabularyStore.inMemory() }

    static func day(_ n: Double) -> Date { monday.addingTimeInterval(n * 86_400 + 36_000) }

    @discardableResult
    func word(_ text: String, created: Double, level: Familiarity = .unfamiliar) -> VocabEntry {
        let entry = VocabEntry(language: "zh-Hans", native: "en", text: text, readings: [], createdAt: Self.day(created), familiarity: level)
        store.context.insert(entry)
        return entry
    }

    func answer(_ entry: VocabEntry, _ day: Double, right: Bool, isRepeat: Bool = false) {
        store.context.insert(PracticeAnswer(entry: entry, answeredAt: Self.day(day), kind: .read, correct: right, isRepeat: isRepeat))
    }

    func sight(_ entries: [VocabEntry], _ day: Double) {
        let occasion = Occasion(id: UUID(), text: "passage", cropJPEG: nil, origin: .screenshot, capturedAt: Self.day(day))
        store.context.insert(occasion)
        for entry in entries {
            occasion.entries.append(entry)
            entry.sightingCount += 1
        }
    }

    /// Three words from week 0; a fourth, set by hand, from week 1; answers in each week.
    @discardableResult
    func seedHistory() throws -> [VocabEntry] {
        let (a, b, c) = (word("甲", created: 0), word("乙", created: 0), word("丙", created: 0))
        let d = word("丁", created: 9, level: .know)
        sight([a, b, c], 1)
        answer(a, 2, right: true); answer(a, 3, right: true)       // run 2: recognize
        answer(b, 2, right: false)
        sight([a, d], 9)
        for day in [8.0, 9, 10] { answer(a, day, right: true) }    // run 5: confident
        answer(a, 15, right: false)                                // run 0
        answer(b, 16, right: true); answer(b, 17, right: true)     // run 2: recognize
        a.familiarity = .unfamiliar
        b.familiarity = .recognize
        try store.context.save()
        return [a, b, c, d]
    }

    func progress() async throws -> ProgressReport {
        try await store.progress(language: "zh-Hans", native: "en", clock: clock)
    }

    @Test func thisWeekCountsTheWeeksAnswersAndSightings() async throws {
        try seedHistory()
        let week = try await progress().thisWeek
        #expect(week.weekStart == Self.monday.addingTimeInterval(14 * 86_400))
        #expect((week.answers, week.answersRight, week.wordsPractised) == (3, 2, 2))
        #expect(week.percentRight == 67)
        #expect((week.wordsMet, week.newWords) == (0, 0))
        #expect(week.coverage == nil)
    }

    @Test func pastWeeksAreReplayedFromTheDatedAnswersAndHandSetLevelsCountFromTheirCreationWeek() async throws {
        try seedHistory()
        let weeks = try await progress().weeks
        #expect(weeks.count == 3)
        // Week 0: 甲 answered right twice (recognize), 乙 wrong, 丙 never answered; 丁 does not exist yet.
        #expect(weeks[0].levelCounts == [2, 1, 0, 0, 0])
        #expect((weeks[0].wordsMet, weeks[0].newWords, weeks[0].wordsPractised, weeks[0].answers, weeks[0].answersRight) == (3, 3, 2, 3, 2))
        // Week 1: 甲 reached confident, and 丁 (set by hand, no answers) counts at know from the week it was created.
        #expect(weeks[1].levelCounts == [2, 0, 1, 1, 0])
        #expect((weeks[1].wordsMet, weeks[1].newWords, weeks[1].wordsPractised, weeks[1].answers, weeks[1].answersRight) == (2, 1, 1, 3, 3))
        // This week uses each word's level as stored.
        #expect(weeks[2].levelCounts == [2, 1, 1, 0, 0])
    }

    @Test func movedWordsAreTheOnesWhoseReplayedLevelChangedThisWeek() async throws {
        try seedHistory()
        let moved = try await progress().moved
        #expect(moved == [LevelMove(text: "乙", from: .unfamiliar, to: .recognize),
                          LevelMove(text: "甲", from: .confident, to: .unfamiliar)])
        #expect(moved.map(\.isUp) == [true, false])
    }

    @Test func coverageIsTheShareOfAWeeksPassageWordsAtKnowOrAbove() async throws {
        try seedHistory()
        let weeks = try await progress().weeks
        #expect(weeks[0].coverage == 0)      // 甲 乙 丙 at the end of week 0: none at 3
        #expect(weeks[1].coverage == 1)      // 甲 confident, 丁 know
    }

    @Test func aWordWithOnlyRepeatAnswersKeepsItsLevelAndCountsAsPractised() async throws {
        let a = word("甲", created: 0, level: .recognize)
        answer(a, 1, right: false, isRepeat: true)
        try store.context.save()
        let report = try await progress()
        #expect(report.weeks[0].levelCounts == [0, 1, 0, 0, 0])
        #expect(report.weeks[0].answers == 1)
        #expect(report.moved.isEmpty)
    }

    @Test func closedWeeksAreWrittenOnceAndLaterDeletesAndEditsDoNotChangeThem() async throws {
        let words = try seedHistory()
        let first = try await progress()
        #expect(try store.context.fetchCount(FetchDescriptor<WeekSummary>()) == 2)

        store.context.delete(words[2])
        try store.setFamiliarity(.fullyFamiliar, for: words[3])
        try store.context.save()
        clock.advance(days: 1)
        let second = try await progress()
        #expect(Array(second.weeks.prefix(2)) == Array(first.weeks.prefix(2)))
        #expect(try store.context.fetchCount(FetchDescriptor<WeekSummary>()) == 2)

        // The next week closes the one that was open, once, with the list as it is then.
        clock.advance(days: 7)
        let third = try await progress()
        #expect(Array(third.weeks.prefix(2)) == Array(first.weeks.prefix(2)))
        #expect(third.weeks[2].levelCounts == [1, 1, 0, 0, 1])
        #expect(try store.context.fetchCount(FetchDescriptor<WeekSummary>()) == 3)
        #expect(third.weeks.count == 4)
    }

    @Test func aStoreWithNoWordsHasThisWeekAlone() async throws {
        let report = try await progress()
        #expect(report.weeks.count == 1)
        #expect(report.thisWeek.answers == 0)
        #expect(report.thisWeek.levelCounts == [0, 0, 0, 0, 0])
    }

    @Test func listsDoNotShareWeeks() async throws {
        try seedHistory()
        let other = VocabEntry(language: "zh-Hans", native: "fr", text: "戊", readings: [], createdAt: Self.day(0))
        store.context.insert(other)
        try store.context.save()
        let report = try await progress()
        #expect(report.weeks[0].levelCounts == [2, 1, 0, 0, 0])
    }

    @Test func theSummaryNamesNewWordsMovesAndPercentRightOrSaysNoPractice() async throws {
        try seedHistory()
        word("戊", created: 17)
        try store.context.save()
        #expect(ProgressSummary.text(for: try await progress()) == "1 new word, 1 moved up, 67% right")
        clock.advance(days: 7)
        #expect(ProgressSummary.text(for: try await progress()) == "No practice this week")
    }

    // MARK: Round 2: the live start level, recorded levels, moves agree with counts

    @Test func aWordPlacedAtKnowAndAnsweredRightOnceReplaysAtKnow() async throws {
        let a = word("甲", created: 0, level: .know)
        a.run = 4                                        // stored by the live rule: started at run 3, one right answer
        answer(a, 8, right: true)
        try store.context.save()
        let weeks = try await progress().weeks
        #expect(weeks[0].levelCounts == [0, 0, 1, 0, 0])
        #expect(weeks[1].levelCounts == [0, 0, 1, 0, 0])
    }

    @Test func theLiveAnswerRecordsTheLevelItLeftTheWordAt() async throws {
        try await store.collect([Words.occasion([Words.weather])])
        let id = try #require(try store.entry(for: "天气")).persistentModelID
        let word = try #require(try await store.word(id: id))
        try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: true, at: clock.now,
                                                    updatesMemory: true, startLevel: nil))
        try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: false, at: clock.now.addingTimeInterval(60),
                                                    updatesMemory: false, startLevel: nil))
        let answers = try store.context.fetch(FetchDescriptor<PracticeAnswer>()).sorted { $0.answeredAt < $1.answeredAt }
        #expect(answers.map(\.familiarityAfter) == [.unfamiliar, .unfamiliar])
    }

    @Test func anAnswersRecordedLevelIsUsedAndALevelSetByHandRestartsTheRun() async throws {
        let a = word("甲", created: 0, level: .know)
        a.run = 4
        store.context.insert(PracticeAnswer(entry: a, answeredAt: Self.day(1), kind: .read, correct: false, familiarityAfter: .unfamiliar))
        // set by hand to know (no answer), then answered right at the new level
        store.context.insert(PracticeAnswer(entry: a, answeredAt: Self.day(8), kind: .read, correct: true, familiarityAfter: .know))
        try store.context.save()
        let weeks = try await progress().weeks
        #expect(weeks[0].levelCounts == [1, 0, 0, 0, 0])
        #expect(weeks[1].levelCounts == [0, 0, 1, 0, 0])
    }

    @Test func aWordCreatedThisWeekAndAnsweredUpCountsAsMovedFromItsStartLevel() async throws {
        let a = word("甲", created: 15)
        a.run = 2; a.familiarity = .recognize
        answer(a, 16, right: true); answer(a, 17, right: true)
        try store.context.save()
        let report = try await progress()
        #expect(report.moved == [LevelMove(text: "甲", from: .unfamiliar, to: .recognize)])
        #expect(report.thisWeek.levelCounts == [0, 1, 0, 0, 0])
        #expect(ProgressSummary.text(for: report) == "1 new word, 1 moved up, 100% right")
    }

    @Test func aMovedWordEndsAtTheLevelThisWeeksCountsGiveIt() async throws {
        let a = word("甲", created: 0, level: .recognize)   // stored level differs from what the answers replay to
        answer(a, 16, right: true)
        try store.context.save()
        let report = try await progress()
        #expect(report.moved == [LevelMove(text: "甲", from: .unfamiliar, to: .recognize)])
        #expect(report.thisWeek.levelCounts == [0, 1, 0, 0, 0])
    }

    // MARK: Budget

    @Test func latencyAYearOfHistoryIsComputedOffTheMainActorWithinASecond() async throws {
        var entries: [VocabEntry] = []
        for i in 0..<2_000 {
            entries.append(VocabEntry(language: "zh-Hans", native: "en", text: "词\(i)", readings: [],
                                      createdAt: Self.day(Double(i % 365)), familiarity: .unfamiliar))
            store.context.insert(entries[i])
        }
        for day in 0..<365 {
            for k in 0..<20 {
                store.context.insert(PracticeAnswer(entry: entries[(day * 5 + k) % 2_000], answeredAt: Self.day(Double(day)),
                                                    kind: .read, correct: k % 4 != 0))
            }
            for p in 0..<3 {
                let occasion = Occasion(id: UUID(), text: "p\(day)-\(p)", cropJPEG: nil, origin: .screenshot, capturedAt: Self.day(Double(day)))
                store.context.insert(occasion)
                for w in 0..<8 { occasion.entries.append(entries[(day * 5 + p * 8 + w) % 2_000]) }
            }
        }
        try store.context.save()
        clock.now = Self.day(365)
        // The first open is the worst case: it replays and closes every week.
        let started = ContinuousClock.now
        let report = try await progress()
        let elapsed = ContinuousClock.now - started
        #expect(report.weeks.count >= 52)
        #expect(try store.context.fetchCount(FetchDescriptor<WeekSummary>()) == report.weeks.count - 1)
        #expect(elapsed < .seconds(1), "the first open took \(elapsed)")
        let again = ContinuousClock.now
        _ = try await progress()
        #expect(ContinuousClock.now - again < .seconds(1), "a later open took \(ContinuousClock.now - again)")
        #expect(await store.worker.mainThreadRuns == 0, "the report ran store work on the main thread")
    }
}
