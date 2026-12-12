import Foundation
import LiteracyDictionary
@testable import LiteracyKit

/// A store with the word 天气 at familiarity 2, the Chinese language with a small sentence bank, and sessions on it
/// (011 Story 10).
@MainActor
struct SentenceFixture {
    let store: VocabularyStore
    let clock = FakeWallClock()
    static let counts = ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000, "序列化": 3]

    init() throws { store = try VocabularyStore.inMemory() }

    func language(bank rows: [(String, Double, [String])] = []) throws -> any LearningLanguage {
        SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(counts: Self.counts, sentenceLines: SentenceLines(json: "[7]")),
                          bank: try SentenceBank(url: SentenceBankTests.makeBank(rows)))
    }

    /// The word is met in `text`; its familiarity is set to `level`.
    func sight(_ text: String, translation: String? = nil, at t: TimeInterval = 10, level: Familiarity = .recognize) async throws {
        try await store.sight([Words.weather], text, at: t, translation: translation, crop: nil, level: level)
    }

    func session(_ kinds: [CardKind], language: any LearningLanguage, commenter: any SentenceCommenting = FakeSentenceCommenter(),
                 translator: (any TextTranslating)? = nil, pick: @escaping @Sendable (Int) -> Int = { _ in 0 },
                 events: EventRecorder? = nil, hidden: HiddenSentences? = nil) async -> PracticeSession {
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: kinds, order: .bestKnownFirst, newPerDay: 10),
                                      store: store, language: language, errors: .test, clock: clock, translator: translator, commenter: commenter,
                                      shuffle: { $0.sorted() }, pick: pick, hidden: hidden, events: events)
        await session.start()
        return session
    }
}

extension VocabularyStore {
    /// `words` are met in `text`; each is set to `level` when there is one.
    @MainActor
    func sight(_ words: [WordToken], _ text: String, at t: TimeInterval, translation: String? = nil, crop: Data? = Data([0xFF, 0xD8]),
               origin: CaptureOrigin = .screenshot, level: Familiarity? = nil) async throws {
        try await collect([Words.occasion(words, text: text, at: t, translation: translation, crop: crop, origin: origin)])
        guard let level else { return }
        for word in words { if let entry = try entry(for: word.text) { try setFamiliarity(level, for: entry) } }
    }
}

/// Answers "EN: <text>" once released (at once unless `held`); throws `TranslationNotInstalled` when `missing`.
final class HeldTranslator: TextTranslating, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [String] = []
    private var answered = 0
    private let latch = Latch()
    let missing: Bool
    init(held: Bool = false, missing: Bool = false) {
        self.missing = missing
        if !held { latch.open() }
    }
    var requests: [String] { lock.withLock { asked } }
    var finished: Int { lock.withLock { answered } }
    func release() { latch.open() }
    func translate(_ text: String) async throws -> String {
        lock.withLock { asked.append(text) }
        await latch.wait()
        if missing { throw TranslationNotInstalled() }
        lock.withLock { answered += 1 }
        return "EN: \(text)"
    }
}
