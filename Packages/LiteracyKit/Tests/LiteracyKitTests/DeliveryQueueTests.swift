import Foundation
import Testing
@testable import LiteracyKit

/// Telemetry delivery (007-telemetry-logging Story 4) against a fake transport.
final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now: Date
    init(_ now: Date) { _now = now }
    var now: Date { get { lock.withLock { _now } } set { lock.withLock { _now = newValue } } }
}

struct DeliveryQueueTests {
    let appFolder = FileManager.default.temporaryDirectory.appending(path: "delivery-app-\(UUID().uuidString)")
    let groupFolder = FileManager.default.temporaryDirectory.appending(path: "delivery-group-\(UUID().uuidString)")
    let session = UUID()
    let server = InstallIdentity.Server(url: URL(string: "https://literacy-api.example.dev")!, key: "k")
    let transport = FakeTransport()
    let defaultsName = "delivery-\(UUID().uuidString)"
    // 2026-10-13 12:00 UTC
    let noon = Date(timeIntervalSince1970: 1_791_892_800)

    var appStore: TelemetryStore { TelemetryStore(folder: appFolder, delivering: true) }
    var groupStore: TelemetryStore { TelemetryStore(folder: groupFolder, delivering: true) }
    var defaults: UserDefaults { UserDefaults(suiteName: defaultsName)! }

    func queue(server: InstallIdentity.Server? = nil, clock: Clock? = nil, stores: [TelemetryStore]? = nil) -> DeliveryQueue {
        let clock = clock ?? Clock(noon)
        return DeliveryQueue(stores: stores ?? [appStore, groupStore], server: server ?? self.server, installID: UUID(),
                             appVersion: "0.1.0 (1)", transport: transport, defaults: defaults,
                             now: { clock.now })
    }

    func cleanUp() {
        for url in [appFolder, groupFolder] { try? FileManager.default.removeItem(at: url) }
        UserDefaults().removePersistentDomain(forName: defaultsName)
    }

    @discardableResult
    func record(_ store: TelemetryStore, count: Int, from first: Int = 0, kind: String = "error") throws -> [UUID] {
        var ids: [UUID] = []
        for i in first..<(first + count) {
            let e = TelemetryErrorEntry(stage: "translate", error: NSError(domain: "t", code: i), languagePairID: "zh-Hans>en",
                                        appVersion: "0.1.0 (1)", createdAt: Date(timeIntervalSince1970: TimeInterval(i)))
            try store.record(e)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: TimeInterval(i))],
                                                  ofItemAtPath: store.folder.appending(path: "\(e.id.uuidString).error.json").path)
            ids.append(e.id)
        }
        return ids
    }

    func sentNames(_ store: TelemetryStore) -> Int {
        ((try? FileManager.default.contentsOfDirectory(atPath: store.folder.appending(path: "Sent").path)) ?? []).count
    }

    @Test func pendingBatchesAreAtMost100EntriesOldestFirstAcrossBothStores() async throws {
        defer { cleanUp() }
        let appIDs = try record(appStore, count: 120, from: 0)          // dates 0..119
        let groupIDs = try record(groupStore, count: 30, from: 1_000)   // newer
        let batches = await queue().pending()
        #expect(batches.map(\.entries.count) == [100, 50])
        #expect(batches.flatMap(\.entries).map(\.id) == appIDs + groupIDs)
    }

    @Test func aBatchBodyHoldsEachEntryAsKindIdAndBody() async throws {
        defer { cleanUp() }
        let ids = try record(appStore, count: 2)
        let batch = try #require(await queue().pending().first)
        let object = try #require(JSONSerialization.jsonObject(with: batch.body) as? [String: Any])
        let entries = try #require(object["entries"] as? [[String: Any]])
        #expect(entries.map { $0["kind"] as? String } == ["error", "error"])
        #expect(entries.map { $0["id"] as? String } == ids.map(\.uuidString))
        #expect((entries[0]["body"] as? [String: Any])?["stage"] as? String == "translate")
    }

    @Test func aConfirmedBatchMovesToSentInTheStoreItCameFrom() async throws {
        defer { cleanUp() }
        try record(appStore, count: 2, from: 0)
        try record(groupStore, count: 1, from: 10)
        let q = queue()
        for batch in await q.pending() { q.complete(.telemetry(batch.entries), reply: DeliveryReply(status: 200)) }
        #expect(sentNames(appStore) == 2)
        #expect(sentNames(groupStore) == 1)
        #expect(await q.pending().isEmpty)
    }

    @Test(arguments: [401, 500, 503, nil] as [Int?])
    func aFailureChangesNothing(status: Int?) async throws {
        defer { cleanUp() }
        try record(appStore, count: 3)
        let q = queue()
        for batch in await q.pending() { q.complete(.telemetry(batch.entries), reply: DeliveryReply(status: status)) }
        #expect(sentNames(appStore) == 0)
        #expect(await q.pending().flatMap(\.entries).count == 3)
        #expect(try appStore.errors().count == 3)
    }

    @Test(arguments: [400, 413])
    func aRejectedBatchIsSetAsideAndRecordedOnce(status: Int) async throws {
        defer { cleanUp() }
        try record(appStore, count: 2)
        let q = queue()
        let batch = try #require(await q.pending().first)
        q.complete(.telemetry(batch.entries), reply: DeliveryReply(status: status, errorText: "an id that is not a UUID"))
        let rejected = try FileManager.default.contentsOfDirectory(atPath: appFolder.appending(path: "Rejected").path)
        #expect(rejected.count == 2)
        let errors = try appStore.errors()
        #expect(errors.count == 1)
        #expect(errors[0].stage == "delivery")
        #expect(errors[0].message == "LiteracyKit.DeliveryRejected \(status)")
        // The two rejected entries are never offered again; the error entry is the only thing left to send.
        #expect(await q.pending().flatMap(\.entries).map(\.id) == [errors[0].id])
    }

    @Test func anEntryAlreadyInFlightIsNotReturned() async throws {
        defer { cleanUp() }
        let ids = try record(appStore, count: 4)
        transport.holdInFlight([ids[0], ids[1]])
        let entries = await queue().pending().flatMap(\.entries)
        #expect(entries.map(\.id) == [ids[2], ids[3]])
    }

    @Test func noServerSendsNothing() async throws {
        defer { cleanUp() }
        try record(appStore, count: 2)
        let q = DeliveryQueue(stores: [appStore], server: nil, installID: UUID(), appVersion: "v",
                              transport: transport, defaults: defaults)
        #expect(await q.pending().isEmpty)
        await q.flush()
        #expect(transport.sent.isEmpty)
    }

    @Test func flushHandsEveryPendingBatchToTheTransport() async throws {
        defer { cleanUp() }
        try record(appStore, count: 150)
        await queue().flush()
        #expect(transport.sent.map(\.entries.count) == [100, 50])
    }

    @Test func aCaptureStillInProgressIsHeldBackWhateverLaunchWroteIt() async throws {
        defer { cleanUp() }
        for launch in [session, UUID()] {
            var e = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "v", session: launch)
            e.outcome = .inProgress
            try appStore.record(e)
        }
        #expect(await queue().pending().isEmpty)
    }

    // MARK: daily cap

    @Test func atMost1000EntriesAreHandedOutPerUTCDayAndMoreAfterMidnight() async throws {
        defer { cleanUp() }
        try record(appStore, count: 1_200)
        let clock = Clock(noon)
        let q = queue(clock: clock)
        var total = 0
        while let batch = await q.pending().first {
            total += batch.entries.count
            q.complete(.telemetry(batch.entries), reply: DeliveryReply(status: 200))
        }
        #expect(total == 1_000)
        #expect(await q.pending().isEmpty)
        clock.now = noon.addingTimeInterval(12 * 3_600 + 1)   // just past 00:00 UTC
        #expect(await q.pending().flatMap(\.entries).count == 200)
    }

    @Test func aFailedSendDoesNotCountAgainstTheDay() async throws {
        defer { cleanUp() }
        try record(appStore, count: 1_000)
        let q = queue()
        for batch in await q.pending() { q.complete(.telemetry(batch.entries), reply: DeliveryReply(status: nil)) }
        #expect(await q.pending().flatMap(\.entries).count == 1_000)
    }

    @Test func entriesInFlightCountAgainstTheDay() async throws {
        defer { cleanUp() }
        let ids = try record(appStore, count: 1_100)
        transport.holdInFlight(Set(ids.prefix(950)))
        #expect(await queue().pending().flatMap(\.entries).count == 50)
    }

    @Test func theCountSurvivesARelaunch() async throws {
        defer { cleanUp() }
        try record(appStore, count: 1_050)
        let first = queue()
        for batch in await first.pending().prefix(10) { first.complete(.telemetry(batch.entries), reply: DeliveryReply(status: 200)) }
        #expect(sentNames(appStore) == 1_000)
        #expect(await queue().pending().isEmpty)   // a new queue over the same defaults
    }

    @Test func a429HoldsTelemetryUntilTheNextUTCDay() async throws {
        defer { cleanUp() }
        try record(appStore, count: 5)
        let clock = Clock(noon)
        let q = queue(clock: clock)
        let batch = try #require(await q.pending().first)
        q.complete(.telemetry(batch.entries), reply: DeliveryReply(status: 429))
        #expect(sentNames(appStore) == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: appFolder.path).filter { $0 == "Rejected" }.isEmpty)
        #expect(await q.pending().isEmpty)
        clock.now = noon.addingTimeInterval(12 * 3_600 + 1)
        #expect(await q.pending().flatMap(\.entries).count == 5)
    }
}
