import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 10: while a session is open the pool sentences of its words are translated ahead, bounded, so a translate
/// card can be built from any good sentence; no card waits for it.
@MainActor
struct TranslateAheadTests {
    let fixture: SentenceFixture
    init() throws { fixture = try SentenceFixture() }

    func language() throws -> any LearningLanguage {
        SimplifiedChinese(dictionary: SentenceScoreTests.Frequencies(
            counts: ["天气": 9000, "很": 7000, "好": 5000, "今天": 8000, "咖啡": 6000], sentenceLines: SentenceLines(json: "[7]")))
    }

    @Test func aTranslateCardIsBuiltFromASentenceTranslatedAheadAndNoCardWaitedForIt() async throws {
        for (word, text) in [(Words.weather, "天气很好。"), (Words.today, "今天很好。"), (Words.coffee, "咖啡很好。")] {
            try await fixture.store.sight([word], text, at: 10, level: .recognize)
        }
        let translator = HeldTranslator(held: true)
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
        try await fixture.store.sight([Words.weather], "序列化天气。", at: 10, level: .recognize)
        let rows = (0..<8).map { ("天气很好\(String(repeating: "好", count: $0))。", 9.0 - Double($0) * 0.1, ["天气", "很", "好"]) }
        let language = try fixture.language(bank: rows)
        let on = HeldTranslator()
        _ = await fixture.session([.translate, .writeSentence], language: language, translator: on)
        #expect(await eventually("some requests") { on.requests.count >= 1 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(on.requests.count <= 2, "asked for \(on.requests.count)")
        let off = HeldTranslator()
        _ = await fixture.session([.writeSentence], language: language, translator: off)
        try await Task.sleep(for: .milliseconds(100))
        #expect(off.requests.isEmpty)
    }

    @Test func leavingStopsTheTranslatingAhead() async throws {
        try await fixture.store.sight([Words.weather], "天气很好。", at: 10, level: .recognize)
        try await fixture.store.sight([Words.today], "今天很好。", at: 10, level: .recognize)
        let translator = HeldTranslator(held: true)
        let session = await fixture.session([.translate, .writeSentence], language: try language(), translator: translator)
        #expect(await eventually("the first request") { translator.requests.count == 1 })
        session.leave()
        translator.release()
        try await Task.sleep(for: .milliseconds(100))
        #expect(translator.requests.count == 1, "no request after leaving")
    }
}
