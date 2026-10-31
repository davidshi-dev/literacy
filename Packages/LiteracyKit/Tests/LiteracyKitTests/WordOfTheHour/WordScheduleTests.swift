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
        #expect(read.pairs[pair]?.shown == ["你"])
    }

    @Test func aMissingOrCorruptFileReadsAsEmptyAndIsReplacedOnTheNextWrite() throws {
        let file = WordScheduleFile(url: url)
        #expect(file.read().pairs.isEmpty)
        try Data("not json {".utf8).write(to: url)
        #expect(file.read().pairs.isEmpty)
        try file.update { $0.pairs[pair, default: PairSchedule()].plan(entry("好", at: 1)) }
        #expect(file.read().pairs[pair]?.shown == ["好"])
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
        #expect(a.read().pairs[pair]?.shown.count == 50)
    }

    @Test func droppingTheFutureRemovesTheirWordsFromShownAndKeepsThePast() {
        var schedule = PairSchedule()
        for (word, t) in [("一", 10.0), ("二", 20), ("三", 30), ("四", 40)] { schedule.plan(entry(word, at: t)) }
        schedule.dropFuture(after: Date(timeIntervalSince1970: 20))
        #expect(schedule.entries.map(\.word) == ["一", "二"])
        #expect(schedule.shown == ["一", "二"])
    }

    @Test func pruningKeepsTheCurrentEntryAndTheUncollectedOnes() {
        var schedule = PairSchedule()
        schedule.plan(entry("old-collected", at: 10, collected: true))
        schedule.plan(entry("old-uncollected", at: 20))
        schedule.plan(entry("current", at: 30, collected: true))
        schedule.plan(entry("future", at: 40))
        schedule.prune(now: Date(timeIntervalSince1970: 35))
        #expect(schedule.entries.map(\.word) == ["old-uncollected", "current", "future"])
        #expect(schedule.shown.contains("old-collected"), "a pruned word was shown once and stays shown")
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
