import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 021 Story 1: picking and grading re-read passages.
@MainActor
struct RereadSessionTests {
    let store: VocabularyStore
    let now = Date(timeIntervalSince1970: 100 * 86_400)
    let names = ["天气", "今天", "咖啡", "学习", "工作", "朋友"]
    var words: [WordToken] { names.map { Words.token($0) } }

    init() throws { store = try VocabularyStore.inMemory() }

    /// A sighting of `count` of the words, `daysOld` days old.
    @discardableResult
    func sight(_ count: Int = 3, daysOld: Double = 10, text: String = UUID().uuidString) async throws -> UUID {
        let used = Array(words.prefix(count))   // a word is stored only if the passage text holds it
        let occasion = Words.occasion(used, text: used.map(\.text).joined() + text, at: now.timeIntervalSince1970 - daysOld * 86_400)
        try await store.collect([occasion])
        return occasion.id
    }

    func makeDue(_ texts: String...) throws {
        for text in texts { try store.entry(for: text)?.dueAt = now.addingTimeInterval(-60) }
        try store.context.save()
    }

    func session() -> RereadSession {
        let now = now
        return RereadSession(store: store, language: "zh-Hans", native: "en", now: { now })
    }

    func passages() async throws -> [RereadPassage] {
        try await store.rereadPassages(language: "zh-Hans", native: "en", now: now, limit: 5)
    }

    @Test func passagesComeMostDueWordsFirstOnlyAWeekOldWithThreeWordsAndADueWordAtMostFive() async throws {
        let one = try await sight(3, daysOld: 20, text: "一")
        try makeDue(names[0])
        try await sight(3, daysOld: 3, text: "新")
        try await sight(2, daysOld: 20, text: "短")
        #expect(try await passages().map(\.id) == [one], "the young and the two-word sightings are left out")
        for n in 1...6 { try await sight(4, daysOld: 8, text: "多\(n)") }
        try makeDue(names[0], names[1], names[2])
        let found = try await passages()
        #expect(found.count == 5)
        #expect(found.allSatisfy { $0.words.filter(\.isDue).count == 3 || $0.words.filter(\.isDue).count == 1 })
        #expect(found.first?.words.filter(\.isDue).count == 3)
    }

    @Test func aPassageWithNoDueWordIsLeftOut() async throws {
        try await sight()
        #expect(try await passages().isEmpty)
    }

    @Test func aDeletedSightingIsNotPicked() async throws {
        let id = try await sight()
        try makeDue(names[0])
        try store.removeOccasion(id)
        #expect(try await passages().isEmpty)
    }

    @Test func aPassageRestsThirtyDaysAfterItsReread() async throws {
        let id = try await sight()
        try makeDue(names[0])
        let reading = session()
        await reading.start()
        await reading.done()
        #expect(try store.context.fetch(FetchDescriptor<Occasion>()).first { $0.id == id }?.rereadAt == now)
        #expect(try await passages().isEmpty)
        let later = try await store.rereadPassages(language: "zh-Hans", native: "en", now: now.addingTimeInterval(31 * 86_400), limit: 5)
        #expect(later.map(\.id) == [id])
    }

    @Test func tappedWordsAreWrongUntappedDueWordsRightAndOtherWordsUngraded() async throws {
        try await sight(4)
        try makeDue(names[0], names[1])
        let reading = session()
        await reading.start()
        reading.tap(names[0])
        reading.tap(names[2])                   // not due: a tap still counts
        reading.tap("不在")                  // not in the passage: ignored
        await reading.done()
        func answers(_ text: String) throws -> [Bool] { try store.entry(for: text)?.answers.map(\.correct) ?? [] }
        #expect(try answers(names[0]) == [false] && answers(names[1]) == [true] && answers(names[2]) == [false] && answers(names[3]).isEmpty)
        #expect(try store.entry(for: names[1])?.answers.first?.kind == .reread)
        #expect(reading.isFinished)
    }

    @Test func aSessionIsAtMostFivePassagesAndDoneShowsTheNextAtOnce() async throws {
        for n in 1...7 { try await sight(3, daysOld: 8 + Double(n), text: "段\(n)") }
        try makeDue(names[0])
        let reading = session()
        await reading.start()
        var shown = 0
        while reading.passage != nil { shown += 1; await reading.done() }
        #expect(shown == 5 && reading.isFinished)
    }

    @Test func rereadIsNeverACardKindOrAPreference() {
        #expect(!CardKind.allCases.contains(.reread))
        let preferences = PracticePreferences(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        #expect(!preferences.kinds.contains(.reread))
        #expect(!SessionConfiguration(preferences).kinds.contains(.reread))
    }

    @Test func latencyPickingFiveOfTenThousandSightingsRunsOffTheMainActor() async throws {
        let context = store.context
        let entries = (1...3).map { n -> VocabEntry in
            let entry = VocabEntry(language: "zh-Hans", native: "en", text: names[n - 1], readings: [], createdAt: now)
            entry.dueAt = now.addingTimeInterval(-60)
            context.insert(entry)
            return entry
        }
        for n in 0..<10_000 {
            let occasion = Occasion(id: UUID(), text: "段\(n)", cropJPEG: nil, origin: .screenshot, capturedAt: now.addingTimeInterval(-10 * 86_400))
            context.insert(occasion)
            entries.forEach { context.link($0, occasion) }
        }
        try context.save()
        let start = Date()
        let found = try await passages()
        #expect(found.count == 5)
        #expect(Date().timeIntervalSince(start) < 0.3, "took \(Date().timeIntervalSince(start)) s")
        #expect(await store.worker.mainThreadRuns == 0)
    }
}
