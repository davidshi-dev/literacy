import Foundation
import Testing
@testable import LiteracyKit

struct WordScheduleTests {
    let url = FileManager.default.temporaryDirectory.appending(path: "wordofthehour-\(UUID().uuidString).json")
    let pair = "zh-Hans|en"

    func entry(_ word: String, at t: TimeInterval, collected: Bool = false) -> ScheduledWord {
        ScheduledWord(id: UUID(), date: Date(timeIntervalSince1970: t), word: word, reading: "r", meaning: "m",
                      sentence: nil, collected: collected)
    }

    @Test func theFileRoundTrips() throws {
        let file = WordScheduleFile(url: url)
        let planned = entry("你", at: 100)
        try file.update { $0.pairs[pair, default: PairSchedule()].plan(planned) }
        let read = WordScheduleFile(url: url).read()
        #expect(read.pairs[pair]?.entries == [planned])
    }

    @Test func aMissingOrCorruptFileReadsAsEmptyAndIsReplacedOnTheNextWrite() throws {
        let file = WordScheduleFile(url: url)
        #expect(file.read().pairs.isEmpty)
        try Data("not json {".utf8).write(to: url)
        #expect(file.read().pairs.isEmpty)
        try file.update { $0.pairs[pair, default: PairSchedule()].plan(entry("好", at: 1)) }
        #expect(file.read().pairs[pair]?.entries.map(\.word) == ["好"])
    }

    @Test func twoWritersNeverLoseAnEntry() async throws {
        let (a, b) = (WordScheduleFile(url: url), WordScheduleFile(url: url))
        let pair = pair
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (writer, name) in [(a, "a"), (b, "b")] {
                group.addTask {
                    for i in 0..<25 {
                        try writer.update { $0.pairs[pair, default: PairSchedule()]
                            .plan(ScheduledWord(id: UUID(), date: Date(timeIntervalSince1970: Double(i)), word: "\(name)\(i)",
                                                reading: "", meaning: "", sentence: nil, collected: false)) }
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(a.read().pairs[pair]?.entries.count == 50)
    }

    func deckSchedule(_ words: [String]) -> PairSchedule {
        var schedule = PairSchedule()
        schedule.makeSet(words.map { SetWord(word: $0, reading: "r", meaning: "m") }, month: "2024-1", shuffle: { $0 })
        return schedule
    }

    @Test func droppingTheFutureReturnsTheirWordsToTheFrontOfTheDeckAndKeepsThePast() {
        var schedule = deckSchedule(["一", "二", "三", "四", "五"])
        for t in [10.0, 20, 30, 40] { _ = schedule.draw(at: Date(timeIntervalSince1970: t), shuffle: { $0 }, sentence: { _ in nil }) }
        #expect(schedule.deck == ["五"])
        schedule.dropFuture(after: Date(timeIntervalSince1970: 20))
        #expect(schedule.entries.map(\.word) == ["一", "二"])
        #expect(schedule.deck == ["三", "四", "五"])
    }

    @Test func aSecondPassIsShuffledAgainNeverRepeatsAWordBackToBackAndAnUncollectedRepeatIsEnteredCollected() {
        var schedule = deckSchedule(["一", "二"])
        let reversed: ([String]) -> [String] = { $0.reversed() }
        let drawn = (1...5).map { schedule.draw(at: Date(timeIntervalSince1970: Double($0)), shuffle: reversed, sentence: { _ in nil })! }
        #expect(drawn.map(\.word) == ["一", "二", "一", "二", "一"], "the first pass in the deck's order, then the reversed shuffle with no word twice in a row")
        #expect(drawn.map(\.collected) == [false, false, true, true, true], "a repeat of a word not yet collected adds nothing")
        schedule.markCollected(Set(drawn.prefix(2).map(\.id)))
        let later = schedule.draw(at: Date(timeIntervalSince1970: 6), shuffle: reversed, sentence: { _ in nil })
        #expect(later?.collected == true, "a repeat of a collected word adds nothing")
    }

    @Test func removingDeletedWordsTakesThemOutOfTheSetTheDeckAndTheListed() {
        var schedule = deckSchedule(["一", "二", "三"])
        let first = schedule.draw(at: Date(timeIntervalSince1970: 1), shuffle: { $0 }, sentence: { _ in nil })!
        schedule.markCollected([first.id])
        schedule.remove(["一", "三"], after: Date(timeIntervalSince1970: 1))
        #expect(schedule.set.map(\.word) == ["二"] && schedule.deck == ["二"] && schedule.listed.isEmpty)
    }

    @Test func removingDeletedWordsAlsoDropsTheirHoursPlannedAfterNow() {
        var schedule = deckSchedule(["一", "二"])
        schedule.plan(entry("一", at: 10))
        schedule.plan(entry("一", at: 20))
        schedule.plan(entry("二", at: 30))
        schedule.remove(["一"], after: Date(timeIntervalSince1970: 15))
        #expect(schedule.entries.map(\.word) == ["一", "二"], "the hour at 20 is gone; the one already shown stays")
    }

    @Test func aWordPlannedForALaterHourIsCollectedByAnEarlierShowingAndNotAgainAtItsHour() {
        var schedule = deckSchedule(["二", "一"])
        schedule.plan(entry("二", at: 20))
        let shown = schedule.draw(at: Date(timeIntervalSince1970: 10), shuffle: { $0 }, sentence: { _ in nil })!
        #expect(shown.word == "二" && !shown.collected, "the showing now is the one that brings it to the list")
        #expect(schedule.entries.last { $0.word == "二" }?.collected == true, "the later hour adds nothing")
    }

    @Test func aListedWordStaysKnownWhenTheNextMonthsSetIsMade() {
        var schedule = deckSchedule(["一"])
        let first = schedule.draw(at: Date(timeIntervalSince1970: 1), shuffle: { $0 }, sentence: { _ in nil })!
        schedule.markCollected([first.id])
        schedule.makeSet([SetWord(word: "二", reading: "r", meaning: "m")], month: "2024-2", shuffle: { $0 })
        #expect(schedule.listed == ["一"])
    }

    @Test func pruningKeepsTheCurrentEntryAndTheUncollectedOnes() {
        var schedule = PairSchedule()
        schedule.plan(entry("old-collected", at: 10, collected: true))
        schedule.plan(entry("old-uncollected", at: 20))
        schedule.plan(entry("current", at: 30, collected: true))
        schedule.plan(entry("future", at: 40))
        schedule.prune(now: Date(timeIntervalSince1970: 35))
        #expect(schedule.entries.map(\.word) == ["old-uncollected", "current", "future"])
        #expect(schedule.current(at: Date(timeIntervalSince1970: 35))?.word == "current")
    }
}

struct WordScheduleWriteFailureTests {
    @Test func aWriteThatFailsThrowsInsteadOfReturningAsIfSaved() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "readonly-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
        #expect(throws: (any Error).self) { try WordScheduleFile(url: directory.appending(path: "w.json")).update { _ in 1 } }
    }
}
