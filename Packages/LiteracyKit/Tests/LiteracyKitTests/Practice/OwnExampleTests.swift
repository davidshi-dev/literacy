import Foundation
import LiteracyDictionary
import Testing
@testable import LiteracyKit

/// 011 Story 10: a sentence the user wrote and knew is an example for read cards and hints when it is a good one.
@MainActor
struct OwnExampleTests {
    let fixture: SentenceFixture
    init() throws { fixture = try SentenceFixture() }

    /// The word 天气 met only in a sentence that is not good, so its own sentences are the only candidates.
    func word() async throws -> PracticeWord {
        try await fixture.sight("序列化天气。")
        let entry = try #require(try fixture.store.entry(for: "天气"))
        return PracticeWord(entry)
    }

    func keep(_ text: String, _ word: PracticeWord, kind: CardKind = .writeSentence, knew: Bool = true, at: Double = 10) async throws {
        let at = Date(timeIntervalSince1970: at)
        try await fixture.store.record(PracticeAnswerInput(word: word, kind: kind, correct: knew, at: at),
                                       ownSentence: OwnSentenceInput(text: text, original: nil, kind: kind, knew: knew, writtenAt: at))
    }

    func firstCard(_ kind: CardKind, language: any LearningLanguage, pick: @escaping @Sendable (Int) -> Int = { _ in 0 }) async -> PracticeSession {
        await fixture.session([kind], language: language, pick: pick)
    }

    @Test func aKnewGoodSentenceIsPickedByAReadCardAndByAHint() async throws {
        let word = try await word()
        try await keep("天气很好。", word)
        let language = try fixture.language(bank: [("天气好。", 9.9, ["天气", "好"])])
        let read = await firstCard(.read, language: language)
        #expect(read.card?.passage?.text == "天气很好。" && read.card?.passage?.sightingID == nil)
        var hinted = Set<String>()
        for index in 0..<2 {
            let session = await firstCard(.writeReading, language: language, pick: { _ in index })
            let card = try #require(session.card)
            hinted.insert(try #require(await session.hint(for: card)))
        }
        #expect(hinted == ["天气很好。", "天气好。"])
    }

    @Test func aForgotAReadingAidAHalfGoodAndAWordlessSentenceAreNotPicked() async throws {
        let word = try await word()
        try await keep("天气很好。", word, knew: false)
        try await keep("天气好。", word, kind: .writeSentenceReading)
        try await keep("序列化天气很好。", word)
        try await keep("今天很好。", word)
        let language = try fixture.language()
        let read = await firstCard(.read, language: language)
        #expect(read.card?.passage == nil)
        let other = await firstCard(.writeReading, language: language)
        let card = try #require(other.card)
        #expect(await other.hint(for: card) == nil)
    }

    @Test func aDeletedSentenceIsNoLongerPicked() async throws {
        let word = try await word()
        try await keep("天气很好。", word)
        let id = try #require(word.entryID)
        let kept = try #require(try await fixture.store.ownSentences(of: id).sentences.first)
        try await fixture.store.deleteOwnSentence(kept.id)
        let language = try fixture.language()
        #expect(await firstCard(.read, language: language).card?.passage == nil)
        let other = await firstCard(.writeReading, language: language)
        let card = try #require(other.card)
        #expect(await other.hint(for: card) == nil)
    }

    @Test func theLookupIsOneFetchPerCardAndOneForTheHintsPool() async throws {
        let word = try await word()
        try await keep("天气很好。", word)
        let worker = fixture.store.worker
        let before = await worker.ownSentenceFetches
        let session = await firstCard(.read, language: try fixture.language())
        #expect(await worker.ownSentenceFetches - before == 1, "the card")
        let card = try #require(session.card)
        _ = await session.hint(for: card)
        _ = await session.hint(for: card)
        #expect(await worker.ownSentenceFetches - before == 2, "the pool is read once for the card")
    }

    /// Worst case the data allows: a level-2 word whose many own sentences all fail the word test (more than are looked
    /// at), so the pool reads the shipped bank, on a 5,000-word list.
    @Test func latencyTheFirstCardOfALevelTwoWordWithManyOwnSentencesReadsTheBankWithinThreeTenths() async throws {
        try fixture.store.seed(5_000, language: "zh-Hans", native: "en")
        let bankLanguage = SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
            counts: ["很": 7000, "好": 5000, "大家": 6000], sentenceLines: SentenceLines(json: "[7]")),
                                             bank: try SentenceBank(url: BundledDictionary.sentencesURL!))
        let plain = Words.occasion([Words.token("什")], text: "大家很好。", at: 1)
        try await fixture.store.collect([NewOccasion(id: plain.id, text: plain.text, translation: nil, cropJPEG: nil,
                                                     origin: .screenshot, capturedAt: plain.capturedAt, words: [Words.token("什")])])
        let entry = try #require(try fixture.store.entry(for: "什"))
        try fixture.store.setFamiliarity(.recognize, for: entry)
        let word = PracticeWord(entry)
        for i in 0..<(StoreWorker.sightingsExamined + 10) {
            try await keep("大家很好什么。\(String(repeating: "很好", count: i % 5))", word, at: Double(i))
        }
        var card: Card?
        let elapsed = await bestTime(within: .milliseconds(300)) {
            let session = PracticeSession(configuration: SessionConfiguration(length: 20, kinds: [.fillGap], order: .bestKnownFirst, newPerDay: 10),
                                          store: fixture.store, language: bankLanguage, clock: fixture.clock)
            await session.start()
            card = session.card
        }
        #expect(card?.kind == .fillGap && card?.sentence != nil)
        #expect(elapsed < .milliseconds(300), "first card took \(elapsed)")
        #expect(await fixture.store.worker.mainThreadRuns == 0)
    }
}
