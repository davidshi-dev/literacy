import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 2: a read card shows the good sentence of the word's own sightings that is its turn, cut from the
/// sighting that held it.
@MainActor
struct ReadSentenceChoiceTests {
    let store: VocabularyStore
    let clock = FakeWallClock()
    /// Every sentence of 1 or more words passes at 7 (a mean log frequency); 序列化 (frequency 3) pulls a sentence under.
    let language: any LearningLanguage = SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
        counts: ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000, "序列化": 3, "大": 6000, "大家": 6000],
        sentenceLines: SentenceLines(json: "[7]")))

    init() throws { store = try VocabularyStore.inMemory() }

    /// The same language with a bank of these sentences.
    func language(bank rows: [(String, Double)]) throws -> any LearningLanguage {
        SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
            counts: ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000, "序列化": 3], sentenceLines: SentenceLines(json: "[7]")),
                          bank: try SentenceBank(url: SentenceBankTests.makeBank(rows)))
    }

    func sight(_ words: [WordToken], _ text: String, at t: TimeInterval, translation: String? = nil) async throws {
        let plain = Words.occasion(words, text: text, at: t)
        try await store.collect([NewOccasion(id: plain.id, text: text, translation: translation, cropJPEG: plain.cropJPEG,
                                             origin: .screenshot, capturedAt: plain.capturedAt, words: words)])
    }

    /// Scores 8.86, 8.82 and 8.80 (best first) and one below the line.
    func seedThreeGoodSentences() async throws {
        try await sight([Words.weather], "今天天气很好。", at: 10, translation: "whole")
        try await sight([Words.weather], "天气好。我喜欢序列化。", at: 20)
        try await sight([Words.weather], "天气很好。", at: 30)
        try await sight([Words.weather], "序列化天气。", at: 40)
    }

    /// A session for the best known words: a word answered before is still asked.
    func card(wrong: Set<String> = [], language: (any LearningLanguage)? = nil) async -> [Card] {
        let language = language ?? self.language
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], order: .bestKnownFirst, newPerDay: 10),
                                      store: store, language: language, clock: clock, shuffle: { $0.sorted() })
        await session.start()
        var cards: [Card] = []
        while session.state == .asking, let card = session.card, cards.count < 5 {
            cards.append(card)
            session.reveal()
            await session.grade(knew: !wrong.contains(card.word.text) || card.isRepeat)
            await session.advance()
        }
        return cards
    }

    @Test func aSightingIsCutToTheSentenceHoldingTheWordWithoutItsCropOrTranslation() async throws {
        try await sight([Words.weather], "天气好。我喜欢序列化。", at: 20, translation: "two sentences")
        let cut = try #require(await card().first?.passage)
        #expect(cut.text == "天气好。" && cut.translation == nil && cut.cropJPEG == nil)
    }

    @Test func aSentenceThatIsTheWholeSightingKeepsItsCropAndTranslation() async throws {
        try await sight([Words.weather], "今天天气很好。", at: 30, translation: "whole")
        let whole = try #require(await card().first?.passage)
        #expect(whole.text == "今天天气很好。" && whole.translation == "whole" && whole.cropJPEG != nil)
    }

    @Test func aSubstringThatIsNotTheWordDoesNotCount() async throws {
        try await sight([Words.token("大")], "大家很好。", at: 10)
        #expect(try #require(await card().first).passage == nil)
    }

    @Test func goodSentencesRotateBestFirstAndNeverTheOnesBelowTheLine() async throws {
        try await seedThreeGoodSentences()
        var shown: [String] = []
        for _ in 0..<4 { shown.append(try #require(await card().first?.passage).text) }
        #expect(shown == ["今天天气很好。", "天气很好。", "天气好。", "今天天气很好。"])
        #expect(await store.worker.mainThreadRuns == 0, "choosing the sentence ran on the main thread")
    }

    @Test func equalScoresAreChosenNewestFirst() async throws {
        try await sight([Words.weather], "好天气。", at: 10)
        try await sight([Words.weather], "天气好。", at: 20)
        #expect(try #require(await card().first?.passage).text == "天气好。")
    }

    @Test func aWrongWordsRepeatKeepsItsSentenceAndTheNextCardMovesOn() async throws {
        try await seedThreeGoodSentences()
        let cards = await card(wrong: ["天气"])
        #expect(cards.count == 2 && cards[1].isRepeat)
        #expect(cards[0].passage?.text == "今天天气很好。" && cards[1].passage == cards[0].passage)
        #expect(try #require(await card().first?.passage).text == "天气很好。", "the repeat did not use up a turn")
    }

    @Test func aWordWithNoGoodSentenceOfItsOwnGetsNone() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        #expect(try #require(await card().first).passage == nil)
    }

    /// Fallback (research R10): the bank's sentences, rotated by the same read-answer count; translated later by the
    /// session like any cut sentence, so none is stored.
    @Test func aWordWithNoGoodSentenceOfItsOwnGetsABankSentenceRotatedLikeItsOwn() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        let language = try language(bank: [("天气好。", 8.8), ("今天天气很好。", 9.1)])
        var shown: [PracticePassage] = []
        for _ in 0..<3 { shown.append(try #require(await card(language: language).first?.passage)) }
        #expect(shown.map(\.text) == ["今天天气很好。", "天气好。", "今天天气很好。"])
        #expect(shown[0].translation == nil && shown[0].cropJPEG == nil)
        #expect(await store.worker.mainThreadRuns == 0, "the bank lookup ran on the main thread")
    }

    @Test func aWordWithNoSentenceAnywhereShowsTheWordAloneAndStillWorks() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        let language = try language(bank: [("今天很好。", 9)])
        let cards = await card(language: language)
        #expect(cards.count == 1 && cards[0].passage == nil && cards[0].kind == .read)
    }

    @Test func aWordWithAGoodSentenceOfItsOwnNeverReadsTheBank() async throws {
        try await sight([Words.weather], "天气很好。", at: 10)
        let language = try language(bank: [("天气好。", 9.9)])
        #expect(try #require(await card(language: language).first?.passage).text == "天气很好。")
    }

    /// A word whose sightings are all typed (the keyboard's inserted text) uses that text as its sentence.
    @Test func aWordWhoseSightingsAreAllTypedUsesTheInsertedText() async throws {
        let plain = Words.occasion([Words.weather], text: "天气很好。", at: 10)
        try await store.collect([NewOccasion(id: plain.id, text: "天气很好。", translation: nil, cropJPEG: nil,
                                             origin: .keyboard, capturedAt: plain.capturedAt, words: [Words.weather])])
        let language = try language(bank: [("天气好。", 9.9)])
        #expect(try #require(await card(language: language).first?.passage).text == "天气很好。")
    }

    /// Latency (Story 1's budget): on 5,000 words the first card, whose word has more sightings than are looked at,
    /// appears within 0.5 s, and no store job ran on the main thread.
    @Test func latencyTheFirstCardOn5000WordsStaysWithinHalfASecond() async throws {
        try store.seed(5_000, language: "zh-Hans", native: "en")
        for i in 0..<(StoreWorker.sightingsExamined + 10) {
            try await sight([Words.weather], "今天天气很好\(String(repeating: "很好", count: i % 5))。", at: Double(i))
        }
        let elapsed = await bestTime(within: .milliseconds(500)) {
            let session = PracticeSession(configuration: SessionConfiguration(length: 20, kinds: [.read], newPerDay: 10),
                                          store: store, language: language, clock: clock)
            await session.start()
            #expect(session.card?.word.text == "天气" && session.card?.passage != nil)
        }
        #expect(elapsed < .milliseconds(500), "first card took \(elapsed)")
        #expect(await store.worker.mainThreadRuns == 0, "choosing cards ran store work on the main thread")
    }
}
