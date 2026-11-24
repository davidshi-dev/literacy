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

    private func collectWords() async throws {
        let words = ["河", "汉语", "天气", "水", "可以", "笔", "等", "好"].map { Words.token($0) }
        try await store.collect([Words.occasion(words)], language: language, native: native)
    }

    private func startedSession(collect: Bool = true) async throws -> PracticeSession {
        if collect { try await collectWords() }
        let session = PracticeSession(configuration: SessionConfiguration(length: 8, kinds: [.read], newPerDay: 8), store: store,
                                      language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
        await session.start()
        return session
    }

    @Test func newPartCardsComeAfterTheNewWordsTheyTieWithAndAnswersScheduleThePart() async throws {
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
        #expect(order.prefix(8).allSatisfy { $0 == "word" } && order.count > 8 && order.dropFirst(8).allSatisfy { $0 == "part" },
                "never-asked parts tie with new words and the word goes first; no fixed share")
        let due = try await store.dueParts(language: language.id, native: native, among: parts.map(\.part), limit: 50,
                                           now: clock.now.addingTimeInterval(86_400 * 3650))
        #expect(Set(due.map(\.part)) == Set(parts.map(\.part)), "answered parts are scheduled and come due later")
        #expect(try await store.dueParts(language: language.id, native: native, among: parts.map(\.part), limit: 50, now: clock.now).isEmpty)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aWrongPartAnswerIsMarkedWrong() async throws {
        let session = try await startedSession()
        for _ in 0..<8 { session.reveal(); await session.grade(knew: true); await session.advance() }
        let part = try #require(session.partCard)
        await session.choose(part: part.choices.first { $0 != part.rightChoice }!)
        #expect(session.result?.correct == false)
        #expect(session.result?.right == part.rightChoice)
        #expect(session.answers.count == 9 && session.answers.last?.correct == false && session.answers.last?.card == nil)
        await session.advance()
        #expect(session.summary.answered == 9 && session.summary.right == 8, "the part answer is in the summary's counts")
    }

    @Test func aDuePartCardComesBeforeANotYetDueWordCard() async throws {
        try await collectWords()
        let meanings = try await PartIndex(store: store, language: language, native: native).partMeanings()
        for part in meanings.keys { try await store.recordPart(language: language.id, native: native, part: part, correct: true, at: clock.now) }
        clock.now = clock.now.addingTimeInterval(86_400 * 3650)   // every part is overdue; the new words have no due date
        let session = try await startedSession(collect: false)
        #expect(session.partCard != nil && session.card == nil, "the part is due earlier than the word, so it is asked first")
    }
}
