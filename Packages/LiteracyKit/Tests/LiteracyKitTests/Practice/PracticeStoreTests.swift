import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

@MainActor
struct PracticeStoreTests {
    let store: VocabularyStore
    let clock = FakeWallClock()
    let language = VocabularyStore.defaultLanguage
    let native = VocabularyStore.defaultNative

    init() throws { store = try VocabularyStore.inMemory() }

    /// The entry as the store holds it now: the worker writes on its own context, which the main one doesn't see.
    func fresh(_ entry: VocabEntry) -> VocabEntry {
        let context = ModelContext(store.container)
        PracticeStoreTests.readers.append(context)
        return context.model(for: entry.persistentModelID) as! VocabEntry
    }

    nonisolated(unsafe) static var readers: [ModelContext] = []

    /// Learnable (Han) word number `i`.
    func w(_ i: Int) -> String { String("零一二三四五六七八九"[("零一二三四五六七八九".index("零一二三四五六七八九".startIndex, offsetBy: i))]) }

    /// Words with distinct first sightings: w(0) is oldest. `counts[i]` is how often wi was seen.
    @discardableResult
    func seed(counts: [Int]) async throws -> [VocabEntry] {
        for (i, count) in counts.enumerated() {
            for n in 0..<count {
                try await store.collect([Words.occasion([Words.token(w(i))], text: "p\(i)-\(n)", at: 1_000 + Double(i * 10 + n))])
            }
        }
        return try counts.indices.map { try #require(try store.entry(for: w($0))) }
    }

    func setDue(_ entry: VocabEntry, in days: Double?, introduced: Bool = true) throws {
        entry.dueAt = days.map { clock.now.addingTimeInterval($0 * 86_400) }
        entry.introducedAt = introduced ? clock.now.addingTimeInterval(-86_400 * 3) : nil
        try store.context.save()
    }

    func due(limit: Int = 50) async throws -> [String] {
        try await store.dueWords(language: language, native: native, limit: limit, now: clock.now).map(\.text)
    }

    func new(limit: Int = 50) async throws -> [String] {
        try await store.newWords(language: language, native: native, limit: limit).map(\.text)
    }

    @Test func dueWordsAreThoseDueNowMostOverdueFirstAndBounded() async throws {
        let entries = try await seed(counts: [1, 1, 1, 1])
        try setDue(entries[0], in: -1)
        try setDue(entries[1], in: -5)
        try setDue(entries[2], in: 2)
        try setDue(entries[3], in: nil, introduced: false)
        #expect(try await due() == [w(1), w(0)])
        #expect(try await due(limit: 1) == [w(1)])
    }

    @Test func fullyFamiliarWordsAreNeverDueOrNew() async throws {
        let entries = try await seed(counts: [1, 1])
        try setDue(entries[0], in: -1)
        entries[0].familiarity = .fullyFamiliar
        entries[1].familiarity = .fullyFamiliar
        try store.context.save()
        #expect(try await due().isEmpty)
        #expect(try await new().isEmpty)
    }

    @Test func newWordsAreMostSeenFirstThenOldestFirstSighting() async throws {
        let entries = try await seed(counts: [1, 3, 1, 3, 2])
        try setDue(entries[4], in: 1, introduced: true)
        #expect(try await new() == [w(1), w(3), w(0), w(2)])
        #expect(try await new(limit: 2) == [w(1), w(3)])
    }

    @Test func countsReportDueNewLeftTodayPractisedTodayAndTheNextDueTime() async throws {
        let entries = try await seed(counts: [1, 1, 1, 1, 1])
        try setDue(entries[0], in: -1)
        entries[0].lastAnsweredAt = clock.now.addingTimeInterval(-60)
        entries[0].introducedAt = clock.now.addingTimeInterval(-60)
        try setDue(entries[1], in: 3)
        try setDue(entries[2], in: 7)
        try setDue(entries[3], in: nil, introduced: false)
        try setDue(entries[4], in: nil, introduced: false)
        try store.context.save()
        let counts = try await store.practiceCounts(language: language, native: native, newPerDay: 10, clock: clock)
        #expect(counts.dueNow == 1)
        #expect(counts.newAvailable == 2)
        #expect(counts.newLeftToday == 9)
        #expect(counts.practisedToday == 1)
        #expect(counts.nextDueAt == entries[1].dueAt)
        let capped = try await store.practiceCounts(language: language, native: native, newPerDay: 1, clock: clock)
        #expect(capped.newLeftToday == 0)
    }

    @Test func theDayRollsOverAtLocalMidnight() async throws {
        let entries = try await seed(counts: [1, 1])
        let midnight = clock.calendar.startOfDay(for: clock.now)
        entries[0].introducedAt = midnight.addingTimeInterval(-1)
        entries[1].introducedAt = midnight
        try store.context.save()
        let counts = try await store.practiceCounts(language: language, native: native, newPerDay: 5, clock: clock)
        #expect(counts.newLeftToday == 4)
    }

    @Test func aRightAnswerSchedulesTheWordMarksItLearningAndRecordsTheAnswer() async throws {
        let entry = try await seed(counts: [1])[0]
        let words = try await store.newWords(language: language, native: native, limit: 1)
        let outcome = try await store.record(PracticeAnswerInput(word: words[0], kind: .read, correct: true, at: clock.now))
        #expect(outcome.after == .unfamiliar && outcome.memory.run == 1)
        let stored = fresh(entry)
        #expect(stored.learningStatus == .learning)
        #expect(stored.introducedAt == clock.now)
        #expect(stored.dueAt != nil && stored.stability != nil)
        #expect(stored.answers.count == 1)
        let answer = try #require(stored.answers.first)
        #expect(answer.correct && answer.kind == .read && answer.answeredAt == clock.now)
    }

    @Test func familiarityFollowsTheRunAndAWrongAnswerResetsIt() async throws {
        let entry = try await seed(counts: [1])[0]
        var words = try await store.newWords(language: language, native: native, limit: 1)
        for _ in 0..<5 {
            _ = try await store.record(PracticeAnswerInput(word: words[0], kind: .chooseMeaning, correct: true, at: clock.now))
            words = [try #require(try await store.word(id: entry.persistentModelID))]
        }
        #expect(fresh(entry).familiarity == .confident)
        _ = try await store.record(PracticeAnswerInput(word: words[0], kind: .read, correct: false, at: clock.now))
        let stored = fresh(entry)
        #expect(stored.familiarity == .unfamiliar)
        #expect(stored.run == 0)
        #expect(stored.answers.count == 6)
    }

    @Test func aRepeatIsRecordedButLeavesTheMemoryAlone() async throws {
        let entry = try await seed(counts: [1])[0]
        let word = try await store.newWords(language: language, native: native, limit: 1)[0]
        _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: false, at: clock.now))
        let after = try #require(try await store.word(id: entry.persistentModelID))
        let before = fresh(entry)
        let state = (before.run, before.stability, before.dueAt, before.familiarity)
        _ = try await store.record(PracticeAnswerInput(word: after, kind: .read, correct: true, at: clock.now, updatesMemory: false))
        let stored = fresh(entry)
        #expect(stored.run == state.0 && stored.stability == state.1 && stored.dueAt == state.2 && stored.familiarity == state.3)
        #expect(stored.answers.count == 2)
    }

    @Test func aMigratedWordAtFamiliarityFourStaysThereAfterOneRightAnswer() async throws {
        let entry = try await seed(counts: [1])[0]
        entry.familiarity = .confident
        try store.context.save()
        let word = try await store.newWords(language: language, native: native, limit: 1)[0]
        let outcome = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: true, at: clock.now))
        #expect(outcome.before == .confident && outcome.after == .confident)
        #expect(fresh(entry).run == 6)
    }

    @Test func settingFamiliarityByHandRestartsTheRunAndSchedule() async throws {
        let entry = try await seed(counts: [1])[0]
        let word = try await store.newWords(language: language, native: native, limit: 1)[0]
        _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: true, at: clock.now))
        let live = try #require(try store.entry(for: entry.text))
        try store.setFamiliarity(.know, for: live, at: clock.now)
        #expect(live.familiarity == .know && live.run == 3)
        #expect(live.stability == 14)
        try store.setFamiliarity(.fullyFamiliar, for: live, at: clock.now)
        #expect(live.dueAt == nil)
        #expect(try await due().isEmpty)
    }

    @Test func markingKnownCanBeUndoneToThePreviousState() async throws {
        let entry = try await seed(counts: [1])[0]
        var word = try await store.newWords(language: language, native: native, limit: 1)[0]
        _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: true, at: clock.now))
        word = try #require(try await store.word(id: entry.persistentModelID))
        let before = MemorySnapshot(fresh(entry))
        let snapshot = try await store.markKnown(word, at: clock.now)
        let known = fresh(entry)
        #expect(known.familiarity == .fullyFamiliar && known.dueAt == nil)
        try await store.restore(snapshot)
        let restored = fresh(entry)
        #expect(MemorySnapshot(restored) == before)
        #expect(restored.answers.count == 1)
    }

    @Test func deletingAWordDeletesItsAnswers() async throws {
        let entry = try await seed(counts: [1])[0]
        let word = try await store.newWords(language: language, native: native, limit: 1)[0]
        _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: true, at: clock.now))
        try store.delete(entry)
        #expect(try store.context.fetchCount(FetchDescriptor<PracticeAnswer>()) == 0)
    }

    @Test func theLastFiveAnswersAreNewestFirst() async throws {
        let entry = try await seed(counts: [1])[0]
        var word = try await store.newWords(language: language, native: native, limit: 1)[0]
        for i in 0..<7 {
            clock.advance(days: 1)
            _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: i % 2 == 0, at: clock.now))
            word = try #require(try await store.word(id: entry.persistentModelID))
        }
        let last = try store.lastAnswers(for: entry, limit: 5)
        #expect(last.count == 5)
        #expect(last.map(\.answeredAt) == last.map(\.answeredAt).sorted(by: >))
    }

    @Test func aPassageIsTheNewestWithATranslationElseTheNewest() async throws {
        let entry = try await seed(counts: [3])[0]
        let word = try await store.newWords(language: language, native: native, limit: 1)[0]
        #expect(try await store.passage(for: word)?.text == "p0-2")
        let middle = try #require(entry.occasions.first { $0.text == "p0-1" })
        middle.translation = "translated"
        try store.context.save()
        let passage = try #require(try await store.passage(for: word))
        #expect(passage.text == "p0-1" && passage.translation == "translated")
    }

    @Test func meaningPoolHoldsOtherWordsFirstDefinitionsOnly() async throws {
        try await store.collect([Words.occasion([Words.weather, Words.today, Words.coffee])])
        let weather = try #require(try store.entry(for: "天气"))
        let pool = try await store.meaningPool(language: language, native: native, excluding: weather.persistentModelID, limit: 10)
        #expect(Set(pool) == ["today", "coffee (loanword)"])
    }
}
