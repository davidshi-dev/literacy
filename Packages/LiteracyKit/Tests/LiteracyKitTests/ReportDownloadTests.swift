import Foundation
import Testing
@testable import LiteracyKit

/// A server stand-in, found by host, so tests run side by side.
final class StubServer: URLProtocol, @unchecked Sendable {
    struct Behaviour {
        var status = 200
        var reports: [(id: UUID, receivedAt: String, image: Data?)] = []
        var unreachable = false
        var requested: [String] = []
        var authorization: Set<String> = []
    }

    nonisolated(unsafe) static var servers: [String: Behaviour] = [:]
    static let lock = NSLock()

    static func session(_ behaviour: Behaviour) -> (URLSession, URL) {
        let host = "\(UUID().uuidString.lowercased()).test"
        lock.withLock { servers[host] = behaviour }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        return (URLSession(configuration: configuration), URL(string: "https://\(host)")!)
    }

    static func behaviour(_ url: URL) -> Behaviour { lock.withLock { servers[url.host()!]! } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        var b = Self.lock.withLock { Self.servers[url.host()!]! }
        b.requested.append(url.path())
        b.authorization.insert(request.value(forHTTPHeaderField: "Authorization") ?? "")
        defer { Self.lock.withLock { Self.servers[url.host()!] = b } }
        if b.unreachable { return client!.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)) }
        var headers = ["Content-Type": "application/json"]
        var body = Data()
        if b.status == 200 {
            if url.path() == "/v1/word-reports" {
                body = Data(#"{"reports":[\#(b.reports.map { #"{"id":"\#($0.id.uuidString.lowercased())","receivedAt":"\#($0.receivedAt)"}"# }.joined(separator: ","))],"truncated":false}"#.utf8)
            } else if let report = b.reports.first(where: { url.lastPathComponent == $0.id.uuidString.lowercased() }) {
                var form = Multipart()
                form.add(name: "report", contentType: "application/json",
                         data: Data(#"{"id":"\#(report.id.uuidString.lowercased())","kind":"word"}"#.utf8))
                if let image = report.image { form.add(name: "original", contentType: "image/png", data: image, filename: "original.png") }
                headers["Content-Type"] = form.contentType
                body = form.finished
            }
        }
        client!.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: b.status, httpVersion: nil, headerFields: headers)!,
                            cacheStoragePolicy: .notAllowed)
        client!.urlProtocol(self, didLoad: body)
        client!.urlProtocolDidFinishLoading(self)
    }
}

/// The backtest copies the server's word reports into the inbox before it replays (008 Story 3).
struct ReportDownloadTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "download-\(UUID().uuidString)")
    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 1, 2, 255])
    let fakeKey = "not-a-real-key"

    func download(_ behaviour: StubServer.Behaviour) -> (ReportDownload, URL) {
        let (session, url) = StubServer.session(behaviour)
        return (ReportDownload(server: url, key: fakeKey, session: session), url)
    }

    func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path())) ?? []).sorted()
    }

    @Test func newReportsAndTheirImagesAreWritten() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = UUID(), b = UUID()
        var behaviour = StubServer.Behaviour()
        behaviour.reports = [(a, "2026-11-01T10:00:00Z", png), (b, "2026-11-02T10:00:00Z", nil)]
        let (download, url) = download(behaviour)

        let outcome = await download.copyMissing(into: folder)

        #expect(outcome == .init(copied: [a, b], problem: nil))
        #expect(try Data(contentsOf: folder.appending(path: "\(a.uuidString).png")) == png)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "\(a.uuidString).json"))) as? [String: String]
        #expect(json?["kind"] == "word")
        #expect(files() == [a, b].flatMap { $0 == a ? ["\($0.uuidString).json", "\($0.uuidString).png"] : ["\($0.uuidString).json"] }.sorted())
        #expect(StubServer.behaviour(url).authorization == ["Bearer \(fakeKey)"])
    }

    @Test func aReportAlreadyInTheInboxIsNotFetchedAgain() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let have = UUID(), fresh = UUID()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: folder.appending(path: "\(have.uuidString).json"))
        var behaviour = StubServer.Behaviour()
        behaviour.reports = [(have, "2026-11-01T10:00:00Z", png), (fresh, "2026-11-02T10:00:00Z", png)]
        let (download, url) = download(behaviour)

        let outcome = await download.copyMissing(into: folder)

        #expect(outcome.copied == [fresh])
        #expect(StubServer.behaviour(url).requested == ["/v1/word-reports", "/v1/word-reports/\(fresh.uuidString.lowercased())"])
        #expect(try String(contentsOf: folder.appending(path: "\(have.uuidString).json"), encoding: .utf8) == "{}")
    }

    @Test func anUnreachableServerLeavesTheInboxAsItWas() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: folder.appending(path: "\(UUID().uuidString).json"))
        let before = files()
        var behaviour = StubServer.Behaviour()
        behaviour.unreachable = true
        behaviour.reports = [(UUID(), "2026-11-01T10:00:00Z", png)]

        let outcome = await download(behaviour).0.copyMissing(into: folder)

        #expect(outcome.copied.isEmpty)
        #expect(outcome.problem?.contains("unreachable") == true)
        #expect(files() == before)
    }

    @Test func aRefusedKeyLeavesTheInboxAsItWasAndSaysSoWithoutTheKey() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var behaviour = StubServer.Behaviour()
        behaviour.status = 401
        behaviour.reports = [(UUID(), "2026-11-01T10:00:00Z", png)]

        let outcome = await download(behaviour).0.copyMissing(into: folder)

        #expect(outcome.copied.isEmpty)
        #expect(outcome.problem?.contains("401") == true)
        #expect(outcome.problem?.contains(fakeKey) == false)
        #expect(files().isEmpty)
    }

    @Test func theEnvironmentNamesWhatIsMissing() {
        #expect(ReportDownload.fromEnvironment([:]).why?.contains("LITERACY_API_URL") == true)
        #expect(ReportDownload.fromEnvironment(["LITERACY_API_URL": "https://x.test"]).why?.contains("LITERACY_OWNER_KEY") == true)
        let set = ReportDownload.fromEnvironment(["LITERACY_API_URL": "https://x.test", "LITERACY_OWNER_KEY": "k"])
        #expect(set.0?.server.host() == "x.test" && set.why == nil)
    }
}
