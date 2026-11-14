import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 2: a cut sentence is translated on-device after the card is shown; a whole sighting keeps its stored
/// translation; a missing language pack leaves the translation out.
@MainActor
struct SentenceTranslationTests {
    /// Answers "EN: <text>" once `release()` is called (at once when it starts open); throws `TranslationNotInstalled` when missing.
    final class Translator: TextTranslating, @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        private var gate: CheckedContinuation<Void, Never>?
        private var open: Bool
        let missing: Bool
        init(held: Bool = false, missing: Bool = false) { open = !held; self.missing = missing }
        var requests: [String] { lock.withLock { asked } }
        func release() { lock.withLock { open = true; gate?.resume(); gate = nil } }
        func translate(_ text: String) async throws -> String {
            lock.withLock { asked.append(text) }
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                lock.lock()
                if open { lock.unlock(); continuation.resume() } else { gate = continuation; lock.unlock() }
            }
            if missing { throw TranslationNotInstalled() }
            return "EN: \(text)"
        }
    }

    let store: VocabularyStore
    let language: any LearningLanguage = SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
        counts: ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000], sentenceLines: SentenceLines(json: "[7]")))

    init() throws { store = try VocabularyStore.inMemory() }

    func sight(_ text: String, translation: String? = nil) async throws {
        let plain = Words.occasion([Words.weather], text: text, at: 10)
        try await store.collect([NewOccasion(id: plain.id, text: text, translation: translation, cropJPEG: nil,
                                             origin: .screenshot, capturedAt: plain.capturedAt, words: [Words.weather])])
    }

    func session(_ translator: Translator) -> PracticeSession {
        PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], order: .bestKnownFirst, newPerDay: 10),
                        store: store, language: language, errors: .test, translator: translator)
    }

    func waitForTranslation(_ session: PracticeSession) async -> String? {
        for _ in 0..<200 where session.sentenceTranslation == nil { try? await Task.sleep(for: .milliseconds(10)) }
        return session.sentenceTranslation
    }

    @Test func aCutSentenceIsTranslatedAfterTheCardIsShownAndDoesNotDelayIt() async throws {
        try await sight("天气好。我喜欢序列化。")
        let translator = Translator(held: true)
        let session = session(translator)
        await session.start()   // returns although the translator is still held
        #expect(session.state == .asking && session.card?.passage?.text == "天气好。")
        #expect(session.sentenceTranslation == nil)
        translator.release()
        #expect(await waitForTranslation(session) == "EN: 天气好。")
        #expect(translator.requests == ["天气好。"])
    }

    @Test func aWholeSightingKeepsItsStoredTranslation() async throws {
        try await sight("今天天气很好。", translation: "stored")
        let translator = Translator()
        let session = session(translator)
        await session.start()
        #expect(session.sentenceTranslation == "stored")
        try? await Task.sleep(for: .milliseconds(50))
        #expect(translator.requests.isEmpty && session.sentenceTranslation == "stored")
    }

    @Test func aMissingPackLeavesTheTranslationOutAndTheRevealStillWorks() async throws {
        try await sight("天气好。我喜欢序列化。")
        let translator = Translator(missing: true)
        let session = session(translator)
        await session.start()
        for _ in 0..<200 where translator.requests.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        try? await Task.sleep(for: .milliseconds(50))
        session.reveal()
        #expect(session.isRevealed && session.sentenceTranslation == nil)
        #expect(session.card?.readings.isEmpty == false)
    }

    /// The simulator's seed (`-uitest-seed-sentence`) must give a read card its one cut sentence under the shipped line.
    @Test func theSeededSightingGivesTheBundledLanguageOneSentenceToShow() async throws {
        try store.seedSentence(language: "zh-Hans", native: "en")
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], order: .bestKnownFirst, newPerDay: 10),
                                      store: store, language: try SimplifiedChinese.bundled(), errors: .test, native: "en")
        await session.start()
        #expect(session.card?.passage?.text == VocabularyStore.seededSentence)
    }

    /// The simulator's level-2 seed (`-uitest-seed-level 2`) must let each sentence kind be built on the first card,
    /// with no translator: the translate card needs a stored translation, the fill-gap card a good sentence.
    @Test(arguments: [CardKind.writeSentence, .writeSentenceReading, .translate, .fillGap])
    func theLevelTwoSeedAsksEverySentenceKindAtOnce(kind: CardKind) async throws {
        try store.seedSentence(language: "zh-Hans", native: "en", familiarity: .recognize)
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [kind], order: .bestKnownFirst, newPerDay: 10),
                                      store: store, language: try SimplifiedChinese.bundled(), errors: .test, native: "en")
        await session.start()
        #expect(session.card?.kind == kind)
        if kind == .translate {
            #expect(session.card?.sentence == .translate(translation: VocabularyStore.seededTranslation, original: VocabularyStore.seededSentence))
        }
    }
}
