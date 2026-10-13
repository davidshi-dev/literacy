import Foundation
import Testing
@testable import LiteracyKit

struct TestError: Error, CustomStringConvertible {
    let description: String
}

struct TelemetryStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "telemetry-\(UUID().uuidString)")
    let session = UUID()
    var store: TelemetryStore { TelemetryStore(folder: folder) }

    func event(at t: TimeInterval = 1_000, passages: Int = 1, session: UUID? = nil,
               outcome: TelemetryOutcome = .succeeded) -> TelemetryEvent {
        var e = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "0.1.0 (1)", session: session ?? self.session,
                               createdAt: Date(timeIntervalSince1970: t))
        e.steps = [TelemetryStep(.recognize, .succeeded, at: .milliseconds(200), done: passages)]
        e.passageCount = passages
        e.outcome = outcome
        return e
    }

    func errorEntry(at t: TimeInterval = 1_000, message: String = "boom") -> TelemetryErrorEntry {
        TelemetryErrorEntry(stage: "translate", error: TestError(description: message),
                            languagePairID: "zh-Hans>en", appVersion: "0.1.0 (1)",
                            createdAt: Date(timeIntervalSince1970: t))
    }

    /// Distinct modification dates, since `maintain` evicts by file date.
    func age(_ kind: String, by index: Int, of id: UUID) throws {
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: TimeInterval(index))],
                                              ofItemAtPath: folder.appending(path: "\(id.uuidString).\(kind).json").path)
    }

    @Test func recordsAndListsEventsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1, passages: 1))
        try store.record(event(at: 2, passages: 2))
        #expect(try store.events().map(\.passageCount) == [2, 1])
    }

    @Test func recordingAnEventAgainReplacesIt() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var e = event(outcome: .inProgress)
        try store.record(e)
        e.outcome = .succeeded
        e.steps.append(TelemetryStep(.translate, .succeeded, done: 1, total: 1))
        try store.record(e)
        let events = try store.events()
        #expect(events.count == 1)
        #expect(events[0].outcome == .succeeded)
        #expect(events[0].steps.map(\.name) == [.recognize, .translate])
    }

    /// A step's duration and the first-shown time are kept; events written before them still decode.
    @Test func keepsStepDurationsAndTheFirstShownTimeAndDecodesOlderEvents() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var e = event()
        e.steps = [TelemetryStep(.reread, .succeeded, at: .milliseconds(900), took: .milliseconds(540), done: 1, total: 4)]
        e.firstShownMs = 310
        try store.record(e)
        let back = try #require(try store.events().first)
        #expect(back.steps.first?.durationMs == 540 && back.firstShownMs == 310)

        let old = #"{"name":"recognize","outcome":"succeeded","atMs":200,"done":3}"#
        let step = try JSONDecoder().decode(TelemetryStep.self, from: Data(old.utf8))
        #expect(step.durationMs == nil && step.atMs == 200)
    }

    /// A UI flow reads the exact milliseconds from the debug timings line.
    @Test func figuresListEachTimeInMilliseconds() {
        var e = event()
        e.startupMs = 12
        e.firstShownMs = 410
        e.steps = [TelemetryStep(.recognize, .succeeded, at: .milliseconds(523)),
                   TelemetryStep(.engine, .succeeded, at: .milliseconds(60)),
                   TelemetryStep(.collect, .succeeded, at: .milliseconds(1400))]
        #expect(e.figures == "startup=12 firstShown=410 collect=1400 engine=60 recognize=523")
    }

    /// One record per passage, numbers only, and an event without them still decodes.
    @Test func keepsRereadRecordsAsNumbersOnly() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var e = event()
        e.rereads = [
            .notAttempted(reason: "rejected", confidence: 0.3, characters: 4),
            RereadRecord(outcome: .changed, reason: nil, confidenceBefore: 0.5, charactersBefore: 6,
                         confidenceAfter: 1, charactersAfter: 5),
        ]
        try store.record(e)
        let back = try #require(try store.events().first)
        #expect(back.rereads == e.rereads)
        let json = try String(contentsOf: #require(FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first))
        #expect(json.contains("\"charactersBefore\":6") && json.contains("\"reason\":\"rejected\""))
        #expect(!json.contains("text"))
    }

    @Test func recordsAndListsErrorsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(errorEntry(at: 1, message: "old"))
        try store.record(errorEntry(at: 2, message: "new"))
        #expect(try store.errors().map(\.message) == ["new", "old"])
    }

    @Test func recordsBenchmarks() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(TelemetryBenchmark(lines: ["batch of 10: 900 ms"], appVersion: "0.1.0 (1)"))
        #expect(try store.benchmarks().map(\.lines) == [["batch of 10: 900 ms"]])
    }

    @Test func recordingNeverEvicts() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 0..<(TelemetryStore.errorCap + 2) {
            try store.record(errorEntry(at: TimeInterval(i), message: "e\(i)"))
        }
        #expect(try store.errors().count == TelemetryStore.errorCap + 2)
    }

    @Test func maintainEvictsOldestOverCapPerKind() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1))
        for i in 0..<(TelemetryStore.errorCap + 3) {
            let e = errorEntry(at: TimeInterval(i), message: "e\(i)")
            try store.record(e)
            try age("error", by: i, of: e.id)
        }
        store.maintain(currentSession: session)
        let messages = try store.errors().map(\.message)
        #expect(messages.count == TelemetryStore.errorCap)
        #expect(messages.first == "e\(TelemetryStore.errorCap + 2)")
        #expect(messages.last == "e3")
        #expect(try store.events().count == 1)
    }

    @Test func maintainMarksEarlierLaunchesInProgressCapturesInterrupted() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let crashed = event(at: 1, session: UUID(), outcome: .inProgress)
        let running = event(at: 2, outcome: .inProgress)
        try store.record(crashed)
        try store.record(running)
        store.maintain(currentSession: session)
        let outcomes = Dictionary(uniqueKeysWithValues: try store.events().map { ($0.id, $0.outcome) })
        #expect(outcomes[crashed.id] == .interrupted)
        #expect(outcomes[running.id] == .inProgress)
    }

    @Test func survivesReopeningTheSameFolder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1))
        try store.record(errorEntry(at: 2))
        // A second instance over the same folder simulates the app relaunching after a crash.
        let reopened = TelemetryStore(folder: folder)
        #expect(try reopened.events().count == 1)
        #expect(try reopened.errors().count == 1)
    }

    @Test func recordReturnsOnlyAfterTheFileIsOnDisk() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let e = errorEntry()
        try store.record(e)
        // No async gap: the file must already exist the instant `record` returns.
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "\(e.id.uuidString).error.json").path))
    }

    @Test func writerWritesInOrderOffTheCallersThread() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let writer = TelemetryWriter(store: store)
        var e = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "0.1.0 (1)", session: writer.session)
        writer.record(e)
        e.outcome = .succeeded
        writer.record(e)
        // Reading through the writer waits for the writes above without blocking this thread.
        let recent = await writer.recent(5)
        #expect(recent.count == 1 && recent[0].summary.hasPrefix("capture succeeded"))
        #expect(try store.events().map(\.outcome) == [.succeeded])
    }

    /// The newest files by file date are the only ones decoded. The files' dates run
    /// opposite to their `createdAt`, so decoding all and sorting by `createdAt` would pick other events.
    @Test func recentDecodesOnlyTheNewestFilesByFileDate() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 0..<700 {
            let e = event(at: TimeInterval(1_000 - i), passages: i)
            try store.record(e)
            try age("event", by: i, of: e.id)
        }
        let start = ContinuousClock.now
        let recent = try store.recent(10)
        #expect(ContinuousClock.now - start < .milliseconds(50))
        let counts = recent.compactMap { Int($0.summary.split(separator: " · ").first { $0.hasSuffix(" passages") }?.dropLast(9) ?? "") }
        #expect(Set(counts) == Set(690..<700))
    }

    @Test func recentCombinesEventsAndErrorsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1, passages: 1))
        try store.record(errorEntry(at: 2, message: "oops"))
        try store.record(event(at: 3, passages: 3))
        let recent = try store.recent(2)
        #expect(recent.count == 2)
        #expect(recent[0].summary.contains("3 passages"))
        #expect(recent[1].summary.contains("oops"))
    }

    @Test func missingFolderListsNothing() throws {
        #expect(try store.events().isEmpty)
        #expect(try store.errors().isEmpty)
        #expect(try store.recent(5).isEmpty)
        store.maintain(currentSession: session)
    }

    @Test func pulledJSONIsReadable() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var e = event()
        e.firstTranslationMs = 773
        try store.record(e)
        let json = try String(contentsOf: folder.appending(path: "\(e.id.uuidString).event.json"), encoding: .utf8)
        #expect(json.contains("\"atMs\":200"))
        #expect(json.contains("\"firstTranslationMs\":773"))
    }
}

struct TelemetryOutcomeTests {
    typealias S = TelemetryStep

    @Test func allStepsOkIsSucceeded() {
        #expect(TelemetryEvent.overall([S(.recognize, .succeeded, done: 2), S(.availability, .succeeded),
                                        S(.translate, .succeeded), S(.crop, .succeeded), S(.collect, .succeeded)]) == .succeeded)
    }

    @Test func aFailedOrPartialLaterStepIsPartial() {
        #expect(TelemetryEvent.overall([S(.recognize, .succeeded, done: 2), S(.translate, .failed, note: "notInstalled")]) == .partial)
        #expect(TelemetryEvent.overall([S(.recognize, .succeeded, done: 2), S(.translate, .succeeded),
                                        S(.crop, .partial, done: 1, total: 2)]) == .partial)
    }

    @Test func recognitionDecidesFailureAndNoText() {
        #expect(TelemetryEvent.overall([S(.recognize, .failed)]) == .failed)
        #expect(TelemetryEvent.overall([S(.recognize, .succeeded, done: 0), S(.translate, .skipped)]) == .noLearnableText)
        #expect(TelemetryEvent.overall([]) == .cancelled)
    }

    @Test func closingEarlyIsCancelled() {
        #expect(TelemetryEvent.overall([S(.recognize, .succeeded, done: 2), S(.translate, .cancelled, done: 1, total: 2),
                                        S(.crop, .succeeded), S(.collect, .succeeded)]) == .cancelled)
    }

    @Test func aRetriedStepCountsItsLastAttempt() {
        #expect(TelemetryEvent.overall([S(.recognize, .succeeded, done: 1), S(.translate, .failed, note: "notInstalled"),
                                        S(.translate, .succeeded)]) == .succeeded)
    }
}

/// Per-passage numbers for tuning the picture filter, never the passage's text.
struct PassageRecordTests {
    let logo = Passage(text: "淘 宝", boundingBox: .zero, confidence: 0.5, relativeHeight: 4.5678, rejection: .pictureLike)

    @Test func recordsNumbersNotText() throws {
        let record = PassageRecord(logo)
        #expect(record == PassageRecord(confidence: 0.5, relativeHeight: 4.57, characters: 2, kept: false,
                                        reason: "pictureLike", accepted: nil))
        let json = try String(decoding: JSONEncoder.telemetry.encode(record), as: UTF8.self)
        #expect(!json.contains("淘"))
    }

    @Test func roundTripsInAnEvent() throws {
        var event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "t", session: UUID())
        event.passages = [PassageRecord(logo), PassageRecord(Passage(text: "你好", boundingBox: .zero))]
        let decoded = try JSONDecoder.telemetry.decode(TelemetryEvent.self, from: JSONEncoder.telemetry.encode(event))
        #expect(decoded.passages == event.passages)
    }

    @Test func eventsWrittenBefore008StillDecode() throws {
        let event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "t", session: UUID())
        var json = try JSONSerialization.jsonObject(with: JSONEncoder.telemetry.encode(event)) as! [String: Any]
        json["passages"] = nil
        let decoded = try JSONDecoder.telemetry.decode(TelemetryEvent.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.passages == nil)
    }

    @Test func summaryCountsRejectedPassages() {
        var event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "t", session: UUID())
        event.passageCount = 2
        #expect(!TelemetrySnapshotEntry(event).summary.contains("rejected"))
        event.passages = [PassageRecord(logo), PassageRecord(Passage(text: "你好", boundingBox: .zero))]
        #expect(TelemetrySnapshotEntry(event).summary.contains("2 passages · 1 rejected"))
    }
}
