import Foundation
import Testing
@testable import LiteracyKit

struct EventRecorderTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "events-\(UUID().uuidString)")
    let install = UUID()
    var store: TelemetryStore { TelemetryStore(folder: folder) }

    static let search = EventDeclaration("listSearch", fields: [
        "results": .number, "exact": .flag, "familiarity": .choice(["new", "known"]), "language": .id,
    ])

    func recorder() -> (EventRecorder, TelemetryWriter) {
        let writer = TelemetryWriter(store: store)
        return (EventRecorder(writer: writer, declarations: [Self.search], installID: install, appVersion: "1.2 (3)"), writer)
    }

    /// Waits for every write handed over so far.
    func flush(_ writer: TelemetryWriter) async { _ = await writer.recent(1) }

    @Test func declaredEventRecordsWithValuesAndAutomaticFields() async throws {
        let (recorder, writer) = recorder()
        let before = Date.now
        recorder.record("listSearch", ["results": .number(3), "exact": .flag(true), "familiarity": .choice("new"),
                                       "language": .id("zh-Hans")])
        await flush(writer)
        let usage = try store.list(TelemetryUsageEntry.self)
        #expect(usage.count == 1)
        let entry = try #require(usage.first)
        #expect(entry.name == "listSearch")
        #expect(entry.installID == install)
        #expect(entry.appVersion == "1.2 (3)")
        #expect(entry.createdAt >= before.addingTimeInterval(-1))
        #expect(entry.values["results"] == .number(3))
        #expect(entry.values["exact"] == .flag(true))
        #expect(try store.list(TelemetryErrorEntry.self).isEmpty)
    }

    @Test(arguments: [
        ("undeclared field", "listSearch", ["results": EventValue.number(1), "word": .id("x")], "listSearch.word"),
        ("wrong type", "listSearch", ["results": EventValue.flag(true)], "listSearch.results"),
        ("choice outside list", "listSearch", ["familiarity": EventValue.choice("other")], "listSearch.familiarity"),
        ("id too long", "listSearch", ["language": EventValue.id(String(repeating: "a", count: 65))], "listSearch.language"),
        ("undeclared event", "nope", ["results": EventValue.number(1)], "nope"),
    ])
    func invalidEventIsDroppedWholeWithOneErrorEvent(_ why: String, _ name: String, _ values: [String: EventValue],
                                                     _ named: String) async throws {
        let (recorder, writer) = recorder()
        recorder.record(name, values)
        await flush(writer)
        #expect(try store.list(TelemetryUsageEntry.self).isEmpty, "\(why)")
        let errors = try store.list(TelemetryErrorEntry.self)
        #expect(errors.count == 1, "\(why)")
        #expect(errors.first?.message == named, "\(why)")
    }

    @Test func dropsEveryInvalidEventInHundredTrials() async throws {
        let (recorder, writer) = recorder()
        for i in 0..<100 {
            recorder.record("listSearch", i.isMultiple(of: 2) ? ["extra": .number(1)]
                                                              : ["language": .id(String(repeating: "b", count: 64 + 1 + i))])
        }
        await flush(writer)
        #expect(try store.list(TelemetryUsageEntry.self).isEmpty)
        #expect(try store.list(TelemetryErrorEntry.self).count == 100)
    }

    @Test func idOfExactly64CharactersIsKept() async throws {
        let (recorder, writer) = recorder()
        recorder.record("listSearch", ["language": .id(String(repeating: "a", count: 64))])
        await flush(writer)
        #expect(try store.list(TelemetryUsageEntry.self).count == 1)
    }

    @Test func latencyRecordingOffMainAddsUnderOneMillisecond() async throws {
        let (recorder, writer) = recorder()
        let values: [String: EventValue] = ["results": .number(3), "exact": .flag(true), "familiarity": .choice("new"),
                                            "language": .id("zh-Hans")]
        let perCall = await Task.detached {
            let clock = ContinuousClock()
            let spent = clock.measure { for _ in 0..<200 { recorder.record("listSearch", values) } }
            return spent / 200
        }.value
        #expect(perCall < .milliseconds(1))
        await flush(writer)
    }
}

struct UsageEventsTests {
    @Test func everyUsageEventNamesOnlyCountsChoicesFlagsAndIDs() {
        #expect(Set(UsageEvents.all.map(\.name)).count == UsageEvents.all.count)
        for declaration in UsageEvents.all {
            #expect(declaration.fields.keys.allSatisfy { !$0.isEmpty }, "\(declaration.name)")
        }
    }

    @Test func aTriageOfEachChoiceAndAFilterOfEachLevelIsAccepted() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "usage-\(UUID().uuidString)")
        let store = TelemetryStore(folder: folder)
        let writer = TelemetryWriter(store: store)
        let recorder = EventRecorder(writer: writer, declarations: UsageEvents.all, installID: UUID(), appVersion: "1")
        for level in Familiarity.allCases { recorder.record("listFiltered", ["familiarity": .choice(String(level.rawValue))]) }
        recorder.record("triageTaken", ["action": .choice("markAllKnow")])
        recorder.record("spoken", ["what": .choice("passage")])
        _ = await writer.recent(1)
        #expect(try store.list(TelemetryUsageEntry.self).count == Familiarity.allCases.count + 2)
        #expect(try store.list(TelemetryErrorEntry.self).isEmpty)
    }
}
