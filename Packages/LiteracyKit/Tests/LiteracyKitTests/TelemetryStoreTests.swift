import Foundation
import Testing
@testable import LiteracyKit

struct TestError: Error, CustomStringConvertible {
    let description: String
}

struct TelemetryStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "telemetry-\(UUID().uuidString)")
    var store: TelemetryStore { TelemetryStore(folder: folder) }

    func event(at t: TimeInterval = 1_000, passages: Int = 1) -> TelemetryEvent {
        TelemetryEvent(languagePairID: "zh-Hans>en", stages: ["recognize": .milliseconds(200)],
                       passageCount: passages, outcome: .ready, appVersion: "0.1.0 (1)",
                       createdAt: Date(timeIntervalSince1970: t))
    }

    func errorEntry(at t: TimeInterval = 1_000, message: String = "boom") -> TelemetryErrorEntry {
        TelemetryErrorEntry(stage: "translate", error: TestError(description: message),
                            languagePairID: "zh-Hans>en", appVersion: "0.1.0 (1)",
                            createdAt: Date(timeIntervalSince1970: t))
    }

    @Test func recordsAndListsEventsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1, passages: 1))
        try store.record(event(at: 2, passages: 2))
        #expect(try store.events().map(\.passageCount) == [2, 1])
    }

    @Test func recordsAndListsErrorsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(errorEntry(at: 1, message: "old"))
        try store.record(errorEntry(at: 2, message: "new"))
        #expect(try store.errors().map(\.message) == ["new", "old"])
    }

    @Test func evictsOldestEventsOverCap() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 0..<(TelemetryStore.eventCap + 3) {
            try store.record(event(at: TimeInterval(i), passages: i))
        }
        let events = try store.events()
        #expect(events.count == TelemetryStore.eventCap)
        #expect(events.map(\.passageCount).max() == TelemetryStore.eventCap + 2)
        #expect(events.map(\.passageCount).min() == 3)
    }

    @Test func evictsOldestErrorsOverCapIndependentlyOfEvents() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.record(event(at: 1))
        for i in 0..<(TelemetryStore.errorCap + 2) {
            try store.record(errorEntry(at: TimeInterval(i), message: "e\(i)"))
        }
        #expect(try store.errors().count == TelemetryStore.errorCap)
        #expect(try store.events().count == 1)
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
    }
}
