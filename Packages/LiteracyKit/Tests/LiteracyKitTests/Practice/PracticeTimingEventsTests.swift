import Foundation
import Testing
@testable import LiteracyKit

/// The practice times reach telemetry as usage events (011 targets, 007 Story 7).
@MainActor
struct PracticeTimingEventsTests {
    let fixture: SentenceFixture
    let tele: TelemetryStore
    let writer: TelemetryWriter
    let events: EventRecorder

    init() throws {
        fixture = try SentenceFixture()
        tele = TelemetryStore(folder: FileManager.default.temporaryDirectory.appending(path: "practice-events-\(UUID().uuidString)"))
        writer = TelemetryWriter(store: tele)
        events = EventRecorder(writer: writer, declarations: UsageEvents.all, installID: UUID(), appVersion: "1")
    }

    func sent() async throws -> [TelemetryUsageEntry] {
        _ = await writer.recent(1)
        #expect(try tele.list(TelemetryErrorEntry.self).isEmpty, "an event was dropped")
        return try tele.list(TelemetryUsageEntry.self)
    }

    func session(_ kind: CardKind, commenter: any SentenceCommenting = FakeSentenceCommenter()) async throws -> PracticeSession {
        try await fixture.sight("天气很好。")
        return await fixture.session([kind], language: try fixture.language(), commenter: commenter, events: events)
    }

    @Test func startSendsTheFirstCardTime() async throws {
        let session = try await session(.chooseMeaning)
        #expect(session.card != nil)
        let first = try #require(try await sent().first { $0.name == "practiceFirstCard" })
        guard case .number(let ms) = first.values["ms"] else { Issue.record("no ms"); return }
        #expect(ms >= 0)
    }

    @Test func leavingSendsOneNextCardSummary() async throws {
        let session = try await session(.chooseMeaning)
        await session.choose("no")
        await session.advance()
        #expect(session.card != nil, "a wrong answer comes back once")
        session.leave()
        session.leave()
        let summaries = try await sent().filter { $0.name == "practiceNextCards" }
        #expect(summaries.count == 1)
        let summary = try #require(summaries.first)
        #expect(summary.values["count"] == .number(1))
        guard case .number(let slowest) = summary.values["maxMs"] else { Issue.record("no maxMs"); return }
        #expect(slowest >= 0)
    }

    @Test func aSubmittedSentenceSendsItsCommentTime() async throws {
        let session = try await session(.writeSentence)
        await session.submit(sentence: "天气很好")
        #expect(await eventually("the comment") { session.comment != .checking })
        let sent = try await sent().filter { $0.name == "practiceComment" }
        #expect(sent.count == 1)
        #expect(sent.first?.values["outcome"] == .choice("ready"))
        guard case .number = sent.first?.values["ms"] else { Issue.record("no ms"); return }
    }

    @Test func noModelSendsNoneWithoutATime() async throws {
        let session = try await session(.writeSentence, commenter: FakeSentenceCommenter(availability: .unavailable(.notEnabled)))
        await session.submit(sentence: "天气很好")
        #expect(await eventually("the reason") { session.comment != .checking })
        let sent = try await sent().filter { $0.name == "practiceComment" }
        #expect(sent.first?.values["outcome"] == .choice("none"))
        #expect(sent.first?.values["ms"] == nil)
    }
}
