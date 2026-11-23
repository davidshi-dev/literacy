import Foundation
import Testing
@testable import LiteracyKit

/// 022 Story 3: part cards are mixed into a practice session and scheduled like word cards.
@MainActor
struct PartCardTests {
    let store: VocabularyStore
    let language = try! SimplifiedChinese.bundled()
    let native = VocabularyStore.defaultNative
    let clock = FakeWallClock()

    init() throws { store = try VocabularyStore.inMemory() }

    private func startedSession() async throws -> PracticeSession {
        let words = ["河", "汉语", "天气", "水", "可以", "笔", "等", "好"].map { Words.token($0) }
        try await store.collect([Words.occasion(words)], language: language, native: native)
        let session = PracticeSession(configuration: SessionConfiguration(length: 8, kinds: [.read], newPerDay: 8), store: store,
                                      language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
        await session.start()
        return session
    }

    @Test func aPartCardFollowsEveryFourthWordCardAndAnswersScheduleThePart() async throws {
        let session = try await startedSession()
        var order: [String] = []
        var parts: [PartCard] = []
        while session.state == .asking {
            if let part = session.partCard {
                order.append("part"); parts.append(part)
                #expect(session.card == nil)
                #expect(part.choices.contains(part.rightChoice) && part.choices.count > 1)
                await session.choose(part: part.rightChoice)
                #expect(session.result?.correct == true)
            } else {
                order.append("word")
                await session.grade(knew: true)   // no-op unless revealed
                session.reveal()
                await session.grade(knew: true)
            }
            await session.advance()
        }
        #expect(order == ["word", "word", "word", "word", "part", "word", "word", "word", "word", "part"])
        let due = try await store.dueParts(language: language.id, native: native, among: parts.map(\.part), limit: 5,
                                           now: clock.now.addingTimeInterval(86_400 * 3650))
        #expect(Set(due) == Set(parts.map(\.part)), "answered parts are scheduled and come due later")
        #expect(try await store.dueParts(language: language.id, native: native, among: parts.map(\.part), limit: 5, now: clock.now).isEmpty)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aWrongPartAnswerIsMarkedWrong() async throws {
        let session = try await startedSession()
        for _ in 0..<4 { session.reveal(); await session.grade(knew: true); await session.advance() }
        let part = try #require(session.partCard)
        await session.choose(part: part.choices.first { $0 != part.rightChoice }!)
        #expect(session.result?.correct == false)
        #expect(session.result?.right == part.rightChoice)
        #expect(session.answers.count == 5 && session.answers.last?.correct == false && session.answers.last?.card == nil)
        await session.advance()
        #expect(session.summary.answered == 5 && session.summary.right == 4, "the part answer is in the summary's counts")
    }
}
