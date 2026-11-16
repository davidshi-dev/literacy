import Foundation
import Testing
@testable import LiteracyKit

/// `code` is the error's code in an event; `text` is what its description would print.
struct TestError: CustomNSError, CustomStringConvertible {
    let code: Int
    var text = "boom"
    var errorCode: Int { code }
    var description: String { text }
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

    func errorEntry(at t: TimeInterval = 1_000, code: Int = 0) -> TelemetryErrorEntry {
        TelemetryErrorEntry(stage: "translate", error: TestError(code: code),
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
        #expect(try store.list(TelemetryEvent.self).map(\.passageCount) == [2, 1])
    }

    @Test func recordingAnEventAgainReplacesIt() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var e = event(outcome: .inProgress)
        try store.record(e)
        e.outcome = .succeeded
        e.steps.append(TelemetryStep(.translate, .succeeded, done: 1, total: 1))
        try store.record(e)
        let events = try store.list(TelemetryEvent.self)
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
        let back = try #require(try store.list(TelemetryEvent.self).first)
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
        let back = try #require(try store.list(TelemetryEvent.self).first)
        #expect(back.rereads == e.rereads)
        let json = try String(contentsOf: #require(FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first), encoding: .utf8)
        #expect(json.contains("\"charactersBefore\":6") && json.contains("\"reason\":\"rejected\""))
        #expect(!json.contains("text"))
    }

    @Test func recordsAndListsErrorsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(errorEntry(at: 1, code: 1))
        try store.record(errorEntry(at: 2, code: 2))
        #expect(try store.list(TelemetryErrorEntry.self).map(\.message).map { $0.split(separator: " ").last! } == ["2", "1"])
    }

    /// 007 Story 2 (#91): the message is the error's kind and code. A description, `userInfo` or an enum case's
    /// associated value can hold passage text, and error events go to the owner's server.
    @Test func anErrorEventHoldsItsKindAndCodeNeverItsText() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        enum Failure: Error { case rejected(text: String), other }
        let passage = "今天天气很好"
        let nsError = NSError(domain: "NSCocoaErrorDomain", code: 1570, userInfo: [
            NSLocalizedDescriptionKey: "record \(passage)", "NSValidationErrorObject": passage])
        let errors: [Error] = [nsError, TestError(code: 7, text: passage), Failure.rejected(text: passage)]
        for (i, error) in errors.enumerated() {
            try store.record(TelemetryErrorEntry(stage: "save", error: error, languagePairID: "zh-Hans>en",
                                                 appVersion: "0.1.0 (1)", createdAt: Date(timeIntervalSince1970: TimeInterval(i))))
        }
        let messages = try store.list(TelemetryErrorEntry.self).reversed().map(\.message)
        #expect(messages[0] == "NSCocoaErrorDomain 1570")
        #expect(messages[1].hasSuffix("TestError 7"))
        #expect(messages[2].hasSuffix("Failure 0"))
        let stored = folder
        let raw = try FileManager.default.subpathsOfDirectory(atPath: stored.path)
            .compactMap { try? String(contentsOf: stored.appending(path: $0), encoding: .utf8) }.joined()
        #expect(!raw.contains(passage))
    }

    @Test func recordsBenchmarks() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(TelemetryBenchmark(lines: ["batch of 10: 900 ms"], appVersion: "0.1.0 (1)"))
        #expect(try store.list(TelemetryBenchmark.self).map(\.lines) == [["batch of 10: 900 ms"]])
    }

    @Test func recordingNeverEvicts() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 0..<(TelemetryStore.errorCap + 2) {
            try store.record(errorEntry(at: TimeInterval(i), code: i))
        }
        #expect(try store.list(TelemetryErrorEntry.self).count == TelemetryStore.errorCap + 2)
    }

    @Test func maintainEvictsOldestOverCapPerKind() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1))
        for i in 0..<(TelemetryStore.errorCap + 3) {
            let e = errorEntry(at: TimeInterval(i), code: i)
            try store.record(e)
            try age("error", by: i, of: e.id)
        }
        store.maintain(currentSession: session)
        let codes = try store.list(TelemetryErrorEntry.self).map { $0.message.split(separator: " ").last! }
        #expect(codes.count == TelemetryStore.errorCap)
        #expect(codes.first == "\(TelemetryStore.errorCap + 2)")
        #expect(codes.last == "3")
        #expect(try store.list(TelemetryEvent.self).count == 1)
    }

    @Test func maintainMarksEarlierLaunchesInProgressCapturesInterrupted() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let crashed = event(at: 1, session: UUID(), outcome: .inProgress)
        let running = event(at: 2, outcome: .inProgress)
        try store.record(crashed)
        try store.record(running)
        store.maintain(currentSession: session)
        let outcomes = Dictionary(uniqueKeysWithValues: try store.list(TelemetryEvent.self).map { ($0.id, $0.outcome) })
        #expect(outcomes[crashed.id] == .interrupted)
        #expect(outcomes[running.id] == .inProgress)
    }

    @Test func survivesReopeningTheSameFolder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1))
        try store.record(errorEntry(at: 2))
        // A second instance over the same folder simulates the app relaunching after a crash.
        let reopened = TelemetryStore(folder: folder)
        #expect(try reopened.list(TelemetryEvent.self).count == 1)
        #expect(try reopened.list(TelemetryErrorEntry.self).count == 1)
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
        #expect(try store.list(TelemetryEvent.self).map(\.outcome) == [.succeeded])
    }

    /// The newest files by file date are the only ones decoded. The files' dates run
    /// opposite to their `createdAt`, so decoding all and sorting by `createdAt` would pick other events.
    @Test func latencyRecentDecodesOnlyTheNewestFilesByFileDate() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 0..<700 {
            let e = event(at: TimeInterval(1_000 - i), passages: i)
            try store.record(e)
            try age("event", by: i, of: e.id)
        }
        var recent: [TelemetrySnapshotEntry] = []
        #expect(try bestTime(within: .milliseconds(50)) { recent = try store.recent(10) } < .milliseconds(50))
        let counts = recent.compactMap { Int($0.summary.split(separator: " · ").first { $0.hasSuffix(" passages") }?.dropLast(9) ?? "") }
        #expect(Set(counts) == Set(690..<700))
    }

    @Test func recentCombinesEventsAndErrorsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1, passages: 1))
        try store.record(errorEntry(at: 2))
        try store.record(event(at: 3, passages: 3))
        let recent = try store.recent(2)
        #expect(recent.count == 2)
        #expect(recent[0].summary.contains("3 passages"))
        #expect(recent[1].summary.hasPrefix("error @translate"))
    }

    @Test func missingFolderListsNothing() throws {
        #expect(try store.list(TelemetryEvent.self).isEmpty)
        #expect(try store.list(TelemetryErrorEntry.self).isEmpty)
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
        let json = try String(decoding: JSONEncoder.iso8601().encode(record), as: UTF8.self)
        #expect(!json.contains("淘"))
    }

    @Test func roundTripsInAnEvent() throws {
        var event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "t", session: UUID())
        event.passages = [PassageRecord(logo), PassageRecord(Passage(text: "你好", boundingBox: .zero))]
        let decoded = try JSONDecoder.iso8601.decode(TelemetryEvent.self, from: JSONEncoder.iso8601().encode(event))
        #expect(decoded.passages == event.passages)
    }

    @Test func eventsWrittenBefore008StillDecode() throws {
        let event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "t", session: UUID())
        var json = try JSONSerialization.jsonObject(with: JSONEncoder.iso8601().encode(event)) as! [String: Any]
        json["passages"] = nil
        let decoded = try JSONDecoder.iso8601.decode(TelemetryEvent.self, from: JSONSerialization.data(withJSONObject: json))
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

/// Delivery (007-telemetry-logging Story 4): a file's folder is its sent state.
extension TelemetryStoreTests {
    var delivering: TelemetryStore { TelemetryStore(folder: folder, delivering: true) }

    func names(_ sub: String? = nil) -> [String] {
        let dir = sub.map { folder.appending(path: $0) } ?? folder
        return ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
    }

    @Test func unsentListsTopLevelFilesOldestFirstUpToTheLimit() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var ids: [UUID] = []
        for i in 0..<5 {
            let e = i.isMultiple(of: 2) ? event(at: TimeInterval(i), passages: i) : nil
            if let e {
                try store.record(e); try age("event", by: 10 - i, of: e.id); ids.append(e.id)
            } else {
                let x = errorEntry(at: TimeInterval(i)); try store.record(x); try age("error", by: 10 - i, of: x.id); ids.append(x.id)
            }
        }
        let all = store.unsent(limit: 100)
        #expect(all.map(\.id) == ids.reversed())
        #expect(all.first?.kind == .event)
        #expect(store.unsent(limit: 2).map(\.id) == Array(ids.reversed().prefix(2)))
        // The body is the file as stored.
        let decoded = try JSONDecoder.iso8601.decode(TelemetryEvent.self, from: all[0].body)
        #expect(decoded.id == all[0].id)
    }

    @Test func unsentHoldsBackEveryCaptureStillInProgressUntilItFinishesOrIsMarkedInterrupted() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let mine = event(at: 1, session: session, outcome: .inProgress)
        let other = event(at: 2, session: UUID(), outcome: .inProgress)
        try store.record(mine)
        try store.record(other)
        #expect(store.unsent(limit: 100).isEmpty)
        // Finishing releases it; so does maintain marking an earlier launch's capture interrupted.
        var done = mine; done.outcome = .succeeded
        try store.record(done)
        store.maintain(currentSession: session)
        #expect(Set(store.unsent(limit: 100).map(\.id)) == [mine.id, other.id])
    }

    @Test func markSentMovesTheFilesToSentAndOutOfUnsent() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let e = event(at: 1), x = errorEntry(at: 2), keep = event(at: 3)
        try store.record(e); try store.record(x); try store.record(keep)
        let items = store.unsent(limit: 100)
        store.markSent(items.filter { $0.id != keep.id })
        #expect(names("Sent") == ["\(e.id.uuidString).event.json", "\(x.id.uuidString).error.json"].sorted())
        #expect(store.unsent(limit: 100).map(\.id) == [keep.id])
        #expect(try store.list(TelemetryEvent.self).map(\.id) == [keep.id])
    }

    @Test func rejectMovesTheFilesToRejected() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let e = event(at: 1)
        try store.record(e)
        store.reject(store.unsent(limit: 100))
        #expect(names("Rejected") == ["\(e.id.uuidString).event.json"])
        #expect(store.unsent(limit: 100).isEmpty)
    }

    @Test func recentReadsSentAndRejectedFilesToo() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = event(at: 1, passages: 1), mid = event(at: 2, passages: 2), new = event(at: 3, passages: 3)
        for (i, e) in [old, mid, new].enumerated() { try store.record(e); try age("event", by: i + 1, of: e.id) }
        let items = store.unsent(limit: 100)
        store.markSent(items.filter { $0.id == old.id })
        store.reject(items.filter { $0.id == mid.id })
        let recent = try store.recent(3)
        #expect(recent.count == 3)
        #expect(recent[0].summary.contains("3 passages") && recent[2].summary.contains("1 passages"))
    }

    @Test func whileDeliveringMaintainTrimsOnlySentAndRejectedAndNeverUnsent() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let total = TelemetryStore.errorCap + 5
        for i in 0..<total {
            let x = errorEntry(at: TimeInterval(i), code: i)
            try store.record(x); try age("error", by: i, of: x.id)
        }
        // Send the oldest 3 + cap; 2 stay unsent beyond the cap of the unsent folder.
        let items = delivering.unsent(limit: total)
        delivering.markSent(Array(items.prefix(TelemetryStore.errorCap + 3)))
        delivering.maintain(currentSession: session)
        #expect(names("Sent").count == TelemetryStore.errorCap)
        #expect(delivering.unsent(limit: total).count == 2)
    }

    @Test func whileDeliveringUnsentFilesSurviveEvenPastTheCap() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 0..<(TelemetryStore.errorCap + 4) {
            let x = errorEntry(at: TimeInterval(i)); try store.record(x); try age("error", by: i, of: x.id)
        }
        delivering.maintain(currentSession: session)
        #expect(names().count == TelemetryStore.errorCap + 4)
    }
}
