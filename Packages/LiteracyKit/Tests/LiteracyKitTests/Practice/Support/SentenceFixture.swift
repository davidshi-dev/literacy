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
        let plain = Words.occasion([Words.weather], text: text, at: t)
        try await store.collect([NewOccasion(id: plain.id, text: text, translation: translation, cropJPEG: nil,
                                             origin: .screenshot, capturedAt: plain.capturedAt, words: [Words.weather])])
        if let entry = try store.entry(for: "天气") { try store.setFamiliarity(level, for: entry) }
    }

    func session(_ kinds: [CardKind], language: any LearningLanguage, commenter: any SentenceCommenting = FakeSentenceCommenter(),
                 translator: (any TextTranslating)? = nil, pick: @escaping @Sendable (Int) -> Int = { _ in 0 }) async -> PracticeSession {
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: kinds, order: .bestKnownFirst, newPerDay: 10),
                                      store: store, language: language, errors: .test, clock: clock, translator: translator, commenter: commenter,
                                      shuffle: { $0.sorted() }, pick: pick)
        await session.start()
        return session
    }
}
