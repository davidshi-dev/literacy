import Foundation
import Testing
@testable import LiteracyKit

/// Reports ride the telemetry queue (006-error-and-feature-reports Story 3).
struct ReportDeliveryTests {
    let feedbackFolder = FileManager.default.temporaryDirectory.appending(path: "rd-feedback-\(UUID().uuidString)")
    let telemetryFolder = FileManager.default.temporaryDirectory.appending(path: "rd-telemetry-\(UUID().uuidString)")
    let defaultsName = "rd-\(UUID().uuidString)"
    let server = InstallIdentity.Server(url: URL(string: "https://literacy-api.example.dev")!, key: "k")
    let noon = Date(timeIntervalSince1970: 1_791_892_800)   // 2026-10-13 12:00 UTC
    let transport = FakeTransport()
    let png = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 7, 7])

    var feedback: FeedbackStore { FeedbackStore(folder: feedbackFolder) }
    var telemetry: TelemetryStore { TelemetryStore(folder: telemetryFolder, delivering: true) }

    func queue(clock: Clock? = nil, feedback store: FeedbackStore? = nil) -> DeliveryQueue {
        let clock = clock ?? Clock(noon)
        return DeliveryQueue(stores: [telemetry], feedback: store ?? feedback, server: server, installID: UUID(),
                             appVersion: "0.1.0 (1)", transport: transport,
                             defaults: UserDefaults(suiteName: defaultsName)!, now: { clock.now })
    }

    func cleanUp() {
        for url in [feedbackFolder, telemetryFolder] { try? FileManager.default.removeItem(at: url) }
        UserDefaults().removePersistentDomain(forName: defaultsName)
    }

    @discardableResult
    func file(_ text: String, at t: TimeInterval = 1_000, images: Bool = true) throws -> FeedbackReport {
        let r = FeedbackReport(kind: .bug, description: text, expected: "fine", screen: "To Learn", appVersion: "0.1.0 (1)",
                               telemetry: nil, createdAt: Date(timeIntervalSince1970: t))
        try feedback.add(r, attachment: images ? png : nil, translatedView: images ? png : nil)
        return r
    }

    /// The part names and contents of a multipart body.
    func parts(_ item: DeliveryItem) -> [String: Data] {
        let boundary = item.contentType.components(separatedBy: "boundary=").last ?? ""
        var found: [String: Data] = [:]
        let marker = Data("--\(boundary)".utf8)
        var rest = item.body[...]
        var chunks: [Data] = []
        while let range = rest.range(of: marker) {
            chunks.append(Data(rest[rest.startIndex..<range.lowerBound]))
            rest = rest[range.upperBound...]
        }
        for chunk in chunks.dropFirst() {
            guard let split = chunk.range(of: Data("\r\n\r\n".utf8)),
                  let head = String(data: chunk[..<split.lowerBound], encoding: .utf8),
                  let nameRange = head.range(of: "name=\""),
                  let end = head[nameRange.upperBound...].firstIndex(of: "\"") else { continue }
            var content = Data(chunk[split.upperBound...])
            if content.suffix(2) == Data("\r\n".utf8) { content = content.dropLast(2) }
            found[String(head[nameRange.upperBound..<end])] = content
        }
        return found
    }

    @Test func aWaitingReportBecomesOneMultipartRequestWithItsJSONAndBothImages() async throws {
        defer { cleanUp() }
        let r = try file("crash")
        let items = await queue().pending()
        let item = try #require(items.first)
        #expect(items.count == 1 && item.reportID == r.id && item.path == "/v1/reports")
        #expect(item.contentType.hasPrefix("multipart/form-data; boundary="))
        let sent = parts(item)
        #expect(Set(sent.keys) == ["report", "original", "translated"])
        #expect(sent["original"] == png && sent["translated"] == png)
        let decoded = try JSONDecoder.iso8601.decode(FeedbackReport.self, from: try #require(sent["report"]))
        #expect(decoded.id == r.id && decoded.description == "crash")
    }

    @Test func anOldLongReportIsCutOnlyInTheUpload() async throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: feedbackFolder, withIntermediateDirectories: true)
        var long = FeedbackReport(kind: .bug, description: String(repeating: "c", count: 3_000), expected: nil,
                                  screen: "x", appVersion: "1", telemetry: nil)
        long.sent = false
        try JSONEncoder.iso8601(pretty: true).encode(long).write(to: feedbackFolder.appending(path: "\(long.id.uuidString).json"))
        let item = try #require(await queue().pending().first)
        let decoded = try JSONDecoder.iso8601.decode(FeedbackReport.self, from: try #require(parts(item)["report"]))
        #expect(decoded.description.count == 2_000)
        #expect(try feedback.all().first?.description.count == 3_000)
    }

    @Test func aReportWithoutImagesSendsOnlyItsJSON() async throws {
        defer { cleanUp() }
        try file("note", images: false)
        let item = try #require(await queue().pending().first)
        #expect(Set(parts(item).keys) == ["report"])
    }

    @Test func telemetryGoesFirstThenReportsOldestFirst() async throws {
        defer { cleanUp() }
        try file("second", at: 20)
        try file("first", at: 10)
        try telemetry.record(TelemetryErrorEntry(stage: "s", error: NSError(domain: "t", code: 1), languagePairID: "", appVersion: "1"))
        let items = await queue().pending()
        #expect(items.count == 3)
        #expect(items[0].reportID == nil && items[0].path == "/v1/telemetry")
        let ids = items.dropFirst().compactMap(\.reportID)
        let descriptions = try ids.map { id in try #require(try feedback.all().first { $0.id == id }).description }
        #expect(descriptions == ["first", "second"])
    }

    @Test func aConfirmedReportIsMarkedSentAndLosesItsImages() async throws {
        defer { cleanUp() }
        let r = try file("crash")
        let q = queue()
        let item = try #require(await q.pending().first)
        q.complete(item.payload, reply: DeliveryReply(status: 200))
        let saved = try #require(try feedback.all().first)
        #expect(saved.sent && !saved.hasAttachment && saved.id == r.id)
        #expect(await q.pending().isEmpty)
    }

    @Test(arguments: [401, 500, 503, nil] as [Int?])
    func aFailureLeavesTheReportWaiting(status: Int?) async throws {
        defer { cleanUp() }
        try file("crash")
        let q = queue()
        let item = try #require(await q.pending().first)
        q.complete(item.payload, reply: DeliveryReply(status: status))
        #expect(try feedback.all().first?.sent == false && feedback.all().first?.failed == nil)
        #expect(await q.pending().count == 1)
    }

    @Test(arguments: [400, 413])
    func aRefusedReportFailsWithTheServersReasonAndRecordsOneErrorEvent(status: Int) async throws {
        defer { cleanUp() }
        try file("crash")
        let q = queue()
        let item = try #require(await q.pending().first)
        q.complete(item.payload, reply: DeliveryReply(status: status, errorText: "body over 25 MB"))
        #expect(try feedback.all().first?.failed == "body over 25 MB")
        let errors = try telemetry.errors()
        #expect(errors.count == 1 && errors[0].stage == "delivery" && errors[0].message == "LiteracyKit.DeliveryRejected \(status)")
        #expect(!errors[0].message.contains("body over 25 MB"))
        // Not offered again until retried; the error entry is the only thing left (telemetry).
        #expect(await q.pending().compactMap(\.reportID).isEmpty)
        try feedback.retry(try #require(feedback.all().first).id)
        #expect(await q.pending().compactMap(\.reportID).count == 1)
    }

    @Test func a429HoldsReportsUntilTheNextUTCDayAndNeverFailsThem() async throws {
        defer { cleanUp() }
        try file("crash")
        let clock = Clock(noon)
        let q = queue(clock: clock)
        let item = try #require(await q.pending().first)
        q.complete(item.payload, reply: DeliveryReply(status: 429, errorText: "daily limit reached"))
        #expect(try feedback.all().first?.failed == nil)
        #expect(await q.pending().isEmpty)
        clock.now = noon.addingTimeInterval(12 * 3_600 + 1)
        #expect(await q.pending().count == 1)
    }

    @Test func a429OnReportsDoesNotHoldTelemetryOrTheOtherWayRound() async throws {
        defer { cleanUp() }
        try file("crash")
        try telemetry.record(TelemetryErrorEntry(stage: "s", error: NSError(domain: "t", code: 1), languagePairID: "", appVersion: "1"))
        let q = queue()
        let report = try #require(await q.pending().first { $0.reportID != nil })
        q.complete(report.payload, reply: DeliveryReply(status: 429))
        #expect(await q.pending().contains { $0.reportID == nil })
        let batch = try #require(await q.pending().first { $0.reportID == nil })
        q.complete(batch.payload, reply: DeliveryReply(status: 429))
        // Held telemetry still leaves reports held: both are held now.
        #expect(await q.pending().isEmpty)
    }

    @Test func aReportAlreadyInFlightIsNotReturned() async throws {
        defer { cleanUp() }
        let r = try file("crash")
        transport.holdInFlight([r.id])
        #expect(await queue().pending().isEmpty)
    }

    @Test func requeueCancelsTheUploadInFlightForThatReport() async throws {
        defer { cleanUp() }
        let r = try file("crash")
        await queue().requeue(r.id)
        #expect(transport.cancelled == [r.id])
    }

    @Test func flushHandsReportsToTheTransportOnTheReportsRoute() async throws {
        defer { cleanUp() }
        try file("crash")
        await queue().flush()
        #expect(transport.sent.map(\.path) == ["/v1/reports"])
    }

    @Test func noServerSendsNoReports() async throws {
        defer { cleanUp() }
        try file("crash")
        let q = DeliveryQueue(stores: [telemetry], feedback: feedback, server: nil, installID: UUID(), appVersion: "v",
                              transport: transport, defaults: UserDefaults(suiteName: defaultsName)!)
        #expect(await q.pending().isEmpty)
    }
}
