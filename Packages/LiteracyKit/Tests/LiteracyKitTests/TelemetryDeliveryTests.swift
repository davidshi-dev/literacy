import Foundation
import Testing
@testable import LiteracyKit

struct TelemetryDeliveryTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "tdelivery-\(UUID().uuidString)")
    let defaultsName = "tdelivery-\(UUID().uuidString)"
    let server = InstallIdentity.Server(url: URL(string: "https://literacy-api.example.dev")!, key: "k")

    func record(_ count: Int) throws {
        let store = TelemetryStore(folder: folder, delivering: true)
        for i in 0..<count {
            try store.record(TelemetryErrorEntry(stage: "translate", error: NSError(domain: "t", code: i),
                                                 languagePairID: "zh-Hans>en", appVersion: "1"))
        }
    }

    func delivery(_ transport: FakeTransport, replies: ReplyCapture = ReplyCapture()) -> TelemetryDelivery {
        TelemetryDelivery(stores: [TelemetryStore(folder: folder, delivering: true)], server: server, installID: UUID(),
                          appVersion: "1", session: UUID(), defaults: UserDefaults(suiteName: defaultsName)!) { onReply in
            replies.onReply = onReply
            return transport
        }
    }

    final class ReplyCapture: @unchecked Sendable {
        var onReply: (@Sendable ([TelemetryStore.Item], DeliveryReply) -> Void)?
    }

    @Test func aReplyFromTheTransportReachesTheQueue() async throws {
        defer { try? FileManager.default.removeItem(at: folder); UserDefaults().removePersistentDomain(forName: defaultsName) }
        try record(3)
        let transport = FakeTransport()
        let replies = ReplyCapture()
        let d = delivery(transport, replies: replies)
        await d.flush()
        let sent = transport.sent.flatMap(\.entries)
        #expect(sent.count == 3)
        replies.onReply?(sent, DeliveryReply(status: 200))
        let done = try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Sent").path)
        #expect(done.count == 3)
    }

    @Test func overlappingFlushesSendEachEntryOnce() async throws {
        defer { try? FileManager.default.removeItem(at: folder); UserDefaults().removePersistentDomain(forName: defaultsName) }
        try record(5)
        let transport = FakeTransport()
        transport.inFlightDelay = .milliseconds(50)
        let d = delivery(transport)
        async let a: Void = d.flush()
        async let b: Void = d.flush()
        async let c: Void = d.flush()
        _ = await (a, b, c)
        #expect(transport.sent.flatMap(\.entries).count == 5)
    }

    @Test func aFlushRequestedWhileOneRunsStillSeesWhatArrivedMeanwhile() async throws {
        defer { try? FileManager.default.removeItem(at: folder); UserDefaults().removePersistentDomain(forName: defaultsName) }
        try record(1)
        let transport = FakeTransport()
        transport.inFlightDelay = .milliseconds(80)
        let d = delivery(transport)
        async let first: Void = d.flush()
        try await Task.sleep(for: .milliseconds(20))
        try record(2)           // arrives after the first flush read the folder
        await d.flush()          // coalesced: asks the running flush to go once more
        await first
        #expect(transport.sent.flatMap(\.entries).count == 3)
    }

    @Test func aFinishedEventTellsTheWriterCallbackButAnInProgressOneDoesNot() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let writer = TelemetryWriter(store: TelemetryStore(folder: folder))
        let count = Counter()
        writer.onFinished { count.bump() }
        var event = TelemetryEvent(languagePairID: "zh-Hans>en", appVersion: "1", session: UUID())
        event.outcome = .inProgress
        writer.record(event)
        _ = await writer.recent(1)
        #expect(count.value == 0)
        event.outcome = .succeeded
        writer.record(event)
        writer.record(TelemetryErrorEntry(stage: "x", error: NSError(domain: "t", code: 1), languagePairID: "", appVersion: "1"))
        _ = await writer.recent(1)
        #expect(count.value == 2)
    }

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        var value: Int { lock.withLock { n } }
        func bump() { lock.withLock { n += 1 } }
    }
}
