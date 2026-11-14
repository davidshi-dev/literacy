import Foundation
import LiteracyDictionary
import Testing
@testable import LiteracyKit

/// 011 Story 9: the hint is a random pick from the word's own good sentences and the bank's together, never the
/// one the card shows, off the main actor, and it leaves grading alone.
@MainActor
struct HintTests {
    let store: VocabularyStore
    let clock = FakeWallClock()
    static let counts = ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000, "序列化": 3]

    init() throws { store = try VocabularyStore.inMemory() }

    func language(bank rows: [(String, Double, [String])]) throws -> any LearningLanguage {
        SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(counts: Self.counts, sentenceLines: SentenceLines(json: "[7]")),
                          bank: try SentenceBank(url: SentenceBankTests.makeBank(rows)))
    }

    func sight(_ words: [WordToken], _ text: String, at t: TimeInterval) async throws {
        let plain = Words.occasion(words, text: text, at: t)
        try await store.collect([NewOccasion(id: plain.id, text: text, translation: nil, cropJPEG: nil,
                                             origin: .screenshot, capturedAt: plain.capturedAt, words: words)])
    }

    /// A session on its first card; `pick` chooses among the hint's sentences.
    func session(_ kind: CardKind, language: any LearningLanguage, pick: @escaping @Sendable (Int) -> Int = { _ in 0 }) async -> PracticeSession {
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [kind], order: .bestKnownFirst, newPerDay: 10),
                                      store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() }, pick: pick)
        await session.start()
        return session
    }

    /// Two sentences of its own (8.86 and 8.82) and two of the bank's.
    func seed() async throws -> any LearningLanguage {
        try await sight([Words.weather], "今天天气很好。", at: 10)
        try await sight([Words.weather], "天气很好。", at: 20)
        return try language(bank: [("天气好。", 9.9, ["天气", "好"]), ("今天天气好。", 9.5, ["今天", "天气", "好"])])
    }

    @Test func theHintIsDrawnFromTheOwnAndTheBankSentencesTogether() async throws {
        let language = try await seed()
        var seen = Set<String>()
        for index in 0..<4 {
            let session = await session(.writeReading, language: language, pick: { _ in index })
            let card = try #require(session.card)
            seen.insert(try #require(await session.hint(for: card)))
        }
        #expect(seen == ["今天天气很好。", "天气很好。", "天气好。", "今天天气好。"])
    }

    @Test func theHintIsAtRandomAmongThemUsingTheInjectedSource() async throws {
        let language = try await seed()
        let counted = CountBox()
        let session = await session(.chooseMeaning, language: language, pick: { counted.set($0); return 0 })
        let card = try #require(session.card)
        _ = await session.hint(for: card)
        #expect(counted.value == 4)
    }

    @Test func theHintNeverReturnsTheSentenceTheCardShows() async throws {
        let language = try await seed()
        for index in 0..<3 {
            let session = await session(.read, language: language, pick: { _ in index })
            let card = try #require(session.card)
            let shown = try #require(card.passage?.text)
            #expect(await session.hint(for: card) != shown)
        }
    }

    @Test func twoTapsInARowNeverReturnTheSameSentence() async throws {
        let language = try await seed()
        for kind in [CardKind.read, .writeReading] {
            // A pick that always takes the first sentence would repeat it without the rule.
            let session = await session(kind, language: language, pick: { _ in 0 })
            let card = try #require(session.card)
            var last = try #require(await session.hint(for: card))
            for _ in 0..<4 {
                let next = try #require(await session.hint(for: card))
                #expect(next != last)
                last = next
            }
        }
    }

    @Test func withOneSentenceBesidesTheCardsOwnTheSecondTapReturnsTheCardsOwn() async throws {
        try await sight([Words.weather], "天气很好。", at: 10)
        let session = await session(.read, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        let card = try #require(session.card)
        let shown = try #require(card.passage?.text)
        #expect(await session.hint(for: card) == "天气好。")
        #expect(await session.hint(for: card) == shown)
    }

    @Test func askingWhetherAHintIsAvailableUsesUpNothing() async throws {
        try await sight([Words.weather], "天气很好。", at: 10)
        let session = await session(.read, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        let card = try #require(session.card)
        #expect(await session.hintAvailable(for: card))
        #expect(await session.hintAvailable(for: card))
        // Had asking taken the hint, the first tap would now give the card's own sentence.
        #expect(await session.hint(for: card) == "天气好。")
    }

    @Test func noHintIsAvailableWithNoGoodSentence() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        let session = await session(.writeReading, language: try language(bank: [("今天很好。", 9, ["今天", "很", "好"])]))
        let card = try #require(session.card)
        #expect(await session.hintAvailable(for: card) == false)
    }

    @Test func aHintIsNilWithNoGoodSentence() async throws {
        try await sight([Words.weather], "序列化天气。", at: 10)
        let session = await session(.writeReading, language: try language(bank: [("今天很好。", 9, ["今天", "很", "好"])]))
        let card = try #require(session.card)
        #expect(await session.hint(for: card) == nil)
    }

    @Test func aHintIsNilWhenTheOnlySentenceIsTheOneShown() async throws {
        try await sight([Words.weather], "天气很好。", at: 10)
        let session = await session(.read, language: try language(bank: []))
        let card = try #require(session.card)
        #expect(await session.hint(for: card) == nil)
    }

    @Test func aHintedAnswerIsRecordedAndScheduledLikeAnyOther() async throws {
        let language = try await seed()
        func answered(hinted: Bool) async throws -> (GivenAnswer, Familiarity?) {
            let store = try VocabularyStore.inMemory()
            let plain = Words.occasion([Words.weather], text: "天气很好。", at: 10)
            try await store.collect([NewOccasion(id: plain.id, text: "天气很好。", translation: nil, cropJPEG: nil,
                                                 origin: .screenshot, capturedAt: plain.capturedAt, words: [Words.weather])])
            let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.chooseMeaning], order: .bestKnownFirst, newPerDay: 10),
                                          store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
            await session.start()
            let card = try #require(session.card)
            if hinted { _ = await session.hint(for: card) }
            await session.choose(card.rightChoice ?? "")
            let id = try #require(card.word.entryID)
            return (try #require(session.answers.first), try await store.word(id: id)?.familiarity)
        }
        let (plain, plainFamiliarity) = try await answered(hinted: false)
        let (hinted, hintedFamiliarity) = try await answered(hinted: true)
        #expect(hinted.correct == plain.correct && hintedFamiliarity == plainFamiliarity)
    }

    /// #71: asking whether a hint exists and then tapping it is one sentence choice, not two.
    @Test func theAvailabilityCheckAndTheTapShareOneSentenceChoice() async throws {
        let language = try await seed()
        let counted = CountBox()
        let session = await session(.writeReading, language: language, pick: { counted.set($0); return 0 })
        let card = try #require(session.card)
        #expect(await session.hintAvailable(for: card))
        // A sentence met after the check is not in the choice the check made.
        try await sight([Words.weather], "天气今天很好。", at: 40)
        _ = await session.hint(for: card)
        #expect(counted.value == 4, "the tap chose its sentences again")
    }

    /// #71: a read card fetches the crop of the one sentence it shows, and it is that sentence's own, not another
    /// sighting's, for each turn of the rotation.
    @Test func aReadCardShowsTheCropOfItsOwnSightingOnly() async throws {
        let language = try language(bank: [])
        for (text, crop, at) in [("天气很好。", Data([1]), 30.0), ("今天天气很好。", Data([2]), 20.0)] {
            let plain = Words.occasion([Words.weather], text: text, at: at)
            try await store.collect([NewOccasion(id: plain.id, text: text, translation: nil, cropJPEG: crop,
                                                 origin: .screenshot, capturedAt: plain.capturedAt, words: [Words.weather])])
        }
        let id = try #require(try store.entry(for: "天气")).persistentModelID
        let first = try #require(try await store.worker.passage(for: id, language: language))
        #expect(first.cropJPEG == (first.text == "天气很好。" ? Data([1]) : Data([2])))
        #expect(first.cropJPEG != nil)
    }

    /// Latency (Story 1's 0.3 s) on a 5,000-word list, for the slowest word: 什 sits inside longer words, none of
    /// its 60 sightings holds it as a word, so the hint reads the bank. No store job ran on the main thread.
    @Test func latencyTheHintOn5000WordsStaysWithinThreeTenthsOfASecondAndOffTheMainThread() async throws {
        let withBank = SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
            counts: ["很": 7000, "好": 5000, "大家": 6000], sentenceLines: SentenceLines(json: "[7]")),
                                         bank: try SentenceBank(url: BundledDictionary.sentencesURL!))
        try store.seed(5_000, language: "zh-Hans", native: "en")
        for i in 0..<(StoreWorker.sightingsExamined + 10) {
            try await sight([Words.token("什")], "大家很好\(String(repeating: "很好", count: i % 5))。", at: Double(i))
        }
        let session = await session(.writeReading, language: withBank)
        let card = try #require(session.card)
        #expect(card.word.text == "什")
        var hint: String?
        let elapsed = await bestTime(within: .milliseconds(300)) { hint = await session.hint(for: card) }
        #expect(hint != nil)
        #expect(await store.worker.mainThreadRuns == 0, "the hint ran store work on the main thread")
        #expect(elapsed < .milliseconds(300), "hint took \(elapsed)")
    }
}

final class CountBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = 0
    var value: Int { lock.withLock { stored } }
    func set(_ new: Int) { lock.withLock { stored = new } }
}
