import Foundation
import Testing
@testable import LiteracyKit

/// The real transport's pure parts (007-telemetry-logging R7): the request, the session settings, the task
/// description and how a finished task becomes a reply. The OS's background upload itself is the thin adapter
/// left unchecked.
struct BackgroundTransportTests {
    let server = InstallIdentity.Server(url: URL(string: "https://literacy-api.example.dev")!, key: "secret")
    let installID = UUID()

    func item(_ ids: [UUID] = [UUID(), UUID()]) -> DeliveryItem {
        DeliveryItem(entries: ids.map { TelemetryStore.Item(id: $0, kind: .error) }, body: Data("{}".utf8))
    }

    @Test func requestIsAPostToTheTelemetryRouteWithTheInstallHeaders() {
        let request = BackgroundTransport.request(to: server, installID: installID, appVersion: "0.3.0 (12)")
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://literacy-api.example.dev/v1/telemetry")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
        #expect(request.value(forHTTPHeaderField: "X-Install-ID") == installID.uuidString)
        #expect(request.value(forHTTPHeaderField: "X-App-Version") == "0.3.0 (12)")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func theSessionIsBackgroundAndNotDiscretionaryAndWakesTheApp() {
        let configuration = BackgroundTransport.configuration(identifier: "com.davidshi.literacy.delivery")
        #expect(configuration.identifier == "com.davidshi.literacy.delivery")
        #expect(configuration.sessionSendsLaunchEvents)
        #expect(!configuration.isDiscretionary)
    }

    @Test func theTaskDescriptionNamesTheBodyFileAndEveryEntry() {
        let sent = item()
        let description = BackgroundTransport.description(for: sent)
        let parsed = BackgroundTransport.parse(description)
        #expect(parsed?.batch == sent.id)
        #expect(parsed?.entries == sent.entries)
        #expect(BackgroundTransport.parse("nonsense") == nil)
    }

    @Test(arguments: [(200, nil as String?), (413, "body too large"), (401, nil), (503, nil)] as [(Int, String?)])
    func aFinishedTaskBecomesAReplyAndDeletesItsBodyFile(status: Int, text: String?) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "bg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let sent = item()
        let file = folder.appending(path: sent.id.uuidString)
        try Data("{}".utf8).write(to: file)
        let replies = ReplyBox()
        let transport = BackgroundTransport(identifier: "test-\(UUID().uuidString)", bodyFolder: folder) { replies.add($0, $1) }
        let body = text.map { Data(#"{"error":"\#($0)"}"#.utf8) }
        transport.finish(description: BackgroundTransport.description(for: sent), status: status, body: body)
        #expect(replies.all.count == 1)
        #expect(replies.all[0].entries == sent.entries)
        #expect(replies.all[0].reply.status == status)
        #expect(replies.all[0].reply.errorText == text)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aTaskWithNoReplyIsANetworkFailure() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "bg-\(UUID().uuidString)")
        let sent = item()
        let replies = ReplyBox()
        let transport = BackgroundTransport(identifier: "test-\(UUID().uuidString)", bodyFolder: folder) { replies.add($0, $1) }
        transport.finish(description: BackgroundTransport.description(for: sent), status: nil, body: nil)
        #expect(replies.all.first?.reply.status == nil)
        #expect(replies.all.count == 1)
    }
}

final class ReplyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _all: [(entries: [TelemetryStore.Item], reply: DeliveryReply)] = []
    var all: [(entries: [TelemetryStore.Item], reply: DeliveryReply)] { lock.withLock { _all } }
    func add(_ entries: [TelemetryStore.Item], _ reply: DeliveryReply) { lock.withLock { _all.append((entries, reply)) } }
}
