import Foundation
import LiteracyDictionary
import os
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
    func language(bank rows: [(String, Double, [String])]) throws -> any LearningLanguage {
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
                                      store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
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
        let language = try language(bank: [("天气好。", 8.8, ["天气", "好"]), ("今天天气很好。", 9.1, ["今天", "天气", "很", "好"])])
        var shown: [PracticePassage] = []
        for _ in 0..<3 { shown.append(try #require(await card(language: language).first?.passage)) }
        #expect(shown.map(\.text) == ["今天天气很好。", "天气好。", "今天天气很好。"])
        #expect(shown[0].translation == nil && shown[0].cropJPEG == nil)
        #expect(await store.worker.mainThreadRuns == 0, "the bank lookup ran on the main thread")
    }

    @Test func aWordWithNoSentenceAnywhereShowsTheWordAloneAndStillWorks() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        let language = try language(bank: [("今天很好。", 9, ["今天", "很", "好"])])
        let cards = await card(language: language)
        #expect(cards.count == 1 && cards[0].passage == nil && cards[0].kind == .read)
    }

    @Test func aWordWithAGoodSentenceOfItsOwnNeverReadsTheBank() async throws {
        try await sight([Words.weather], "天气很好。", at: 10)
        let language = CountingLanguage(try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        #expect(try #require(await card(language: language).first?.passage).text == "天气很好。")
        #expect(language.bankLookups == 0, "the bank was read although the word had a sentence of its own")
    }

    /// The counter is live: a word with no sentence of its own does read the bank, once per card.
    @Test func aWordWithNoGoodSentenceOfItsOwnReadsTheBankOnce() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        let language = CountingLanguage(try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        #expect(try #require(await card(language: language).first?.passage).text == "天气好。")
        #expect(language.bankLookups == 1)
    }

    /// A word whose passage is gone (no sighting of it is stored any more) is still asked: with a bank sentence when
    /// the bank has one, else as the word alone.
    func wordWithNoSighting() throws {
        store.context.insert(VocabEntry(language: "zh-Hans", native: "en", text: "天气", readings: Words.weather.readings, createdAt: .now))
        try store.context.save()
    }

    @Test func aWordWhosePassageIsGoneGetsABankSentence() async throws {
        try wordWithNoSighting()
        let language = try language(bank: [("天气好。", 9.9, ["天气", "好"])])
        let passage = try #require(await card(language: language).first?.passage)
        #expect(passage.text == "天气好。" && passage.translation == nil && passage.cropJPEG == nil)
        #expect(await store.worker.mainThreadRuns == 0, "the bank lookup ran on the main thread")
    }

    @Test func aWordWhosePassageIsGoneAndTheBankLacksShowsTheWordAlone() async throws {
        try wordWithNoSighting()
        for language in [try language(bank: [("今天很好。", 9, ["今天", "很", "好"])]), self.language] {
            let cards = await card(language: language)
            #expect(cards.count == 1 && cards[0].passage == nil && cards[0].word.text == "天气" && cards[0].kind == .read)
        }
    }

    /// A word whose sightings are all typed (the keyboard's inserted text) uses that text as its sentence.
    @Test func aWordWhoseSightingsAreAllTypedUsesTheInsertedText() async throws {
        let plain = Words.occasion([Words.weather], text: "天气很好。", at: 10)
        try await store.collect([NewOccasion(id: plain.id, text: "天气很好。", translation: nil, cropJPEG: nil,
                                             origin: .keyboard, capturedAt: plain.capturedAt, words: [Words.weather])])
        let language = try language(bank: [("天气好。", 9.9, ["天气", "好"])])
        #expect(try #require(await card(language: language).first?.passage).text == "天气很好。")
    }

    /// Latency (Story 1's budget): on 5,000 words the first card, whose word has more sightings than are looked at,
    /// appears within 0.5 s, and no store job ran on the main thread.
    @Test func latencyTheFirstCardOn5000WordsStaysWithinHalfASecond() async throws {
        let (elapsed, card) = try await firstCardTime(of: Words.weather, sightedAs: "今天天气很好", language: language)
        #expect(card?.word.text == "天气" && card?.passage != nil)
        #expect(elapsed < .milliseconds(500), "first card took \(elapsed)")
    }

    /// The same for a word that falls back to the shipped bank, and the one whose lookup was slowest: 什 sits inside
    /// longer words (什么), which the bank's old scan matched thousands of times. None of its 60 sightings holds it as
    /// a word, so the card reads the bank.
    @Test func latencyTheFirstCardOfAWordThatNeedsTheBankOn5000WordsStaysWithinHalfASecond() async throws {
        let withBank = SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
            counts: ["很": 7000, "好": 5000, "大家": 6000], sentenceLines: SentenceLines(json: "[7]")),
                                         bank: try SentenceBank(url: BundledDictionary.sentencesURL!))
        let bankSentence = try #require(withBank.exampleSentences(containing: "什", limit: StoreWorker.bankSentencesRotated).first)
        let (elapsed, card) = try await firstCardTime(of: Words.token("什"), sightedAs: "大家很好", language: withBank)
        #expect(card?.word.text == "什" && card?.passage?.text == bankSentence, "got \(String(describing: card?.passage))")
        #expect(elapsed < .milliseconds(500), "first card took \(elapsed)")
    }

    /// A 5,000-word list whose `word` has more sightings than are looked at (each `text` plus a few repeats of 很好,
    /// then 。); the best time to the session's first card, and that card.
    func firstCardTime(of word: WordToken, sightedAs text: String, language: any LearningLanguage) async throws -> (Duration, Card?) {
        try store.seed(5_000, language: "zh-Hans", native: "en")
        for i in 0..<(StoreWorker.sightingsExamined + 10) {
            try await sight([word], "\(text)\(String(repeating: "很好", count: i % 5))。", at: Double(i))
        }
        var first: Card?
        let elapsed = await bestTime(within: .milliseconds(500)) {
            let session = PracticeSession(configuration: SessionConfiguration(length: 20, kinds: [.read], newPerDay: 10),
                                          store: store, language: language, errors: .test, clock: clock)
            await session.start()
            first = session.card
        }
        #expect(await store.worker.mainThreadRuns == 0, "choosing cards ran store work on the main thread")
        return (elapsed, first)
    }
}

/// A language that counts the bank lookups made through it.
final class CountingLanguage: LearningLanguage, @unchecked Sendable {
    private let base: any LearningLanguage
    private let count = OSAllocatedUnfairLock(initialState: 0)

    init(_ base: any LearningLanguage) { self.base = base }

    var bankLookups: Int { count.withLock { $0 } }
    func exampleSentences(containing word: String, limit: Int) -> [String] {
        count.withLock { $0 += 1 }
        return base.exampleSentences(containing: word, limit: limit)
    }

    var id: String { base.id }
    var locale: Locale.Language { base.locale }
    var speechLanguage: String { base.speechLanguage }
    var displayName: String { base.displayName }
    var recognitionLanguages: [Locale.Language] { base.recognitionLanguages }
    var definitionLanguage: Locale.Language { base.definitionLanguage }
    var dictionaryAttribution: String { base.dictionaryAttribution }
    var typingAttribution: String { base.typingAttribution }
    var searchPrompt: String { base.searchPrompt }
    var sampleText: String { base.sampleText }
    var segmenter: any WordSegmenting { base.segmenter }
    var minimumRecognitionConfidence: Float { base.minimumRecognitionConfidence }
    func containsLearnableText(_ text: String) -> Bool { base.containsLearnableText(text) }
    func isLearnable(_ word: WordToken) -> Bool { base.isLearnable(word) }
    func matches(query: String, text: String, readings: [Reading]) -> Bool { base.matches(query: query, text: text, readings: readings) }
    func gloss(for text: String, native: Locale.Language) -> String? { base.gloss(for: text, native: native) }
    func words(meaning: String, limit: Int) -> [WordToken] { base.words(meaning: meaning, limit: limit) }
    func sentenceReading(of text: String, words: [WordToken]) -> String? { base.sentenceReading(of: text, words: words) }
    func sentences(in text: String) -> [String] { base.sentences(in: text) }
    func sentenceScore(_ text: String) -> SentenceScore? { base.sentenceScore(text) }
    var goodSentenceLines: SentenceLines? { base.goodSentenceLines }
}
