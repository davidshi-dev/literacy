import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 10: while a session is open the pool sentences of its words are translated ahead, bounded, so a translate
/// card can be built from any good sentence; no card waits for it.
@MainActor
struct TranslateAheadTests {
    let fixture: SentenceFixture
    init() throws { fixture = try SentenceFixture() }

    /// Answers "EN: <text>" once released; counts what it was asked and what it answered.
    final class Translator: TextTranslating, @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        private var answered = 0
        private var gate: CheckedContinuation<Void, Never>?
        private var open: Bool
        init(held: Bool = false) { open = !held }
        var requests: [String] { lock.withLock { asked } }
        var finished: Int { lock.withLock { answered } }
        func release() { lock.withLock { open = true; gate?.resume(); gate = nil } }
        func translate(_ text: String) async throws -> String {
            lock.withLock { asked.append(text) }
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                lock.lock()
                if open { lock.unlock(); continuation.resume() } else { gate = continuation; lock.unlock() }
            }
            lock.withLock { answered += 1 }
            return "EN: \(text)"
        }
    }

    func eventually(_ what: String, _ condition: () -> Bool) async -> Bool {
        for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    func sight(_ word: WordToken, _ text: String, at t: TimeInterval) async throws {
        let plain = Words.occasion([word], text: text, at: t)
        try await fixture.store.collect([NewOccasion(id: plain.id, text: text, translation: nil, cropJPEG: nil,
                                                     origin: .screenshot, capturedAt: plain.capturedAt, words: [word])])
        if let entry = try fixture.store.entry(for: word.text) { try fixture.store.setFamiliarity(.recognize, for: entry) }
    }

    func language() throws -> any LearningLanguage {
        SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
            counts: ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000, "咖啡": 6000], sentenceLines: SentenceLines(json: "[7]")))
    }

    @Test func aTranslateCardIsBuiltFromASentenceTranslatedAheadAndNoCardWaitedForIt() async throws {
        for (word, text) in [(Words.weather, "天气很好。"), (Words.today, "今天很好。"), (Words.coffee, "咖啡很好。")] {
            try await sight(word, text, at: 10)
        }
        let translator = Translator(held: true)
        let session = await fixture.session([.translate, .writeSentence], language: try language(), translator: translator)
        #expect(session.state == .asking && session.card?.kind == .writeSentence, "the first card did not wait for the translator")
        translator.release()
        #expect(await eventually("all three sentences translated") { translator.finished == 3 })
        try await Task.sleep(for: .milliseconds(50))
        // Cards built before the translations arrived are write cards; the ones after are translate cards.
        var kinds = [try #require(session.card).kind]
        while let card = session.card, card.kind != .translate, kinds.count < 3 {
            await session.submit(sentence: "天气")
            await session.grade(knew: true)
            await session.advance()
            kinds.append(try #require(session.card).kind)
        }
        let card = try #require(session.card)
        #expect(card.kind == .translate, "\(kinds)")
        guard case .translate(let translation, let original) = card.sentence else { Issue.record("no translate prompt"); return }
        #expect(translation == "EN: \(original)")
    }

    @Test func aWordIsTranslatedAheadForAFewSentencesOnlyAndOnlyWhenTranslateIsEnabled() async throws {
        try await sight(Words.weather, "序列化天气。", at: 10)
        let rows = (0..<8).map { ("天气很好\(String(repeating: "好", count: $0))。", 9.0 - Double($0) * 0.1, ["天气", "很", "好"]) }
        let language = try fixture.language(bank: rows)
        let on = Translator()
        _ = await fixture.session([.translate, .writeSentence], language: language, translator: on)
        #expect(await eventually("some requests") { on.requests.count >= 1 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(on.requests.count <= 2, "asked for \(on.requests.count)")
        let off = Translator()
        _ = await fixture.session([.writeSentence], language: language, translator: off)
        try await Task.sleep(for: .milliseconds(100))
        #expect(off.requests.isEmpty)
    }

    @Test func leavingStopsTheTranslatingAhead() async throws {
        try await sight(Words.weather, "天气很好。", at: 10)
        try await sight(Words.today, "今天很好。", at: 10)
        let translator = Translator(held: true)
        let session = await fixture.session([.translate, .writeSentence], language: try language(), translator: translator)
        #expect(await eventually("the first request") { translator.requests.count == 1 })
        session.leave()
        translator.release()
        try await Task.sleep(for: .milliseconds(100))
        #expect(translator.requests.count == 1, "no request after leaving")
    }
}
