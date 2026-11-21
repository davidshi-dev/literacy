import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 9: a hint's sentence (or a card's own) can be hidden; it is never shown again on a card or as a hint,
/// across sessions, and the sighting is kept.
extension HintTests {
    private func hiddenStore() -> HiddenSentences {
        HiddenSentences(defaults: UserDefaults(suiteName: "hide-\(UUID().uuidString)")!)
    }

    @Test func aHiddenHintSentenceIsNeverOfferedAgainNorKeptOutOfTheStore() async throws {
        let language = try await seed()
        let hidden = hiddenStore()
        let session = await session(.writeReading, language: language, hidden: hidden)
        let card = try #require(session.card)
        let hint = try #require(await session.hint(for: card))
        #expect(session.canHide(for: card, hinted: true))
        await session.hideSentence(of: card, hinted: true)
        #expect(hidden.texts == [hint])
        for _ in 0..<6 { #expect(await session.hint(for: card) != hint) }
        // A new session on the same phone (same defaults) does not offer it either, and the sighting is still stored.
        let later = await self.session(.writeReading, language: language, hidden: hidden)
        for index in 0..<4 {
            let other = await self.session(.writeReading, language: language, pick: { min(index, $0 - 1) }, hidden: hidden)
            #expect(await other.hint(for: try #require(other.card)) != hint)
        }
        #expect(later.card != nil)
        #expect(try store.entry(for: "天气")?.sightingCount == 2)
    }

    @Test func aHiddenCardSentenceGivesWayToTheNextAndGradingIsUnchanged() async throws {
        let language = try await seed()
        let hidden = hiddenStore()
        let session = await session(.read, language: language, hidden: hidden)
        let card = try #require(session.card)
        let shown = try #require(card.passage?.text)
        await session.hideSentence(of: card, hinted: false)
        let next = try #require(session.card)
        #expect(next.passage?.text != shown && next.passage != nil)
        #expect(next.id == card.id)
        session.reveal()
        await session.grade(knew: true)
        #expect(session.result?.correct == true)
    }

    @Test func aSessionWithoutHiddenSentencesOffersNoHide() async throws {
        let session = await session(.writeReading, language: try await seed())
        let card = try #require(session.card)
        _ = await session.hint(for: card)
        #expect(session.canHide(for: card, hinted: true) == false)
    }

    @Test func aCardAlreadyBuiltForAnotherWordDropsTheSentenceJustHidden() async throws {
        let today = Words.token("今天", "jīn tiān", "jintian", ["today"])
        // One capture's sentence holds both words; the first word has a second sentence of its own.
        try await store.sight([Words.weather, today], "今天天气很好。", at: 30)
        try await store.sight([Words.weather], "天气很好。", at: 10)
        let language = try language(bank: [])
        let hidden = hiddenStore()
        let session = await session(.read, language: language, hidden: hidden)
        let card = try #require(session.card)
        let shared = "今天天气很好。"
        #expect(card.passage?.text == shared)          // best sentence of the first word, and of the second
        await session.waitForPrefetch()                 // the next card is built ahead, still showing it
        await session.hideSentence(of: card, hinted: false)
        session.reveal()
        await session.grade(knew: true)
        await session.advance()                         // the next card was built ahead, before the hide
        let next = try #require(session.card)
        #expect(next.word != card.word)
        #expect(next.passage?.text != shared)
    }

    @Test func theAlarmsSessionSkipsHiddenSentences() async throws {
        try await store.sight([Words.weather], "序列化天气。", at: 10)
        let language = try language(bank: [("天气好。", 9.9, ["天气", "好"]), ("今天天气好。", 9.5, ["今天", "天气", "好"])])
        let hidden = hiddenStore()
        hidden.hide("天气好。")
        let challenge = AlarmChallenge(store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() },
                                       hidden: hidden)
        await challenge.start()
        let session = challenge.session
        var card = try #require(session.card)
        while card.word.text != "天气" || card.kind.isSentence {
            session.reveal(); await session.grade(knew: true); await session.advance()
            card = try #require(session.card)
        }
        #expect(await session.hint(for: card) == "今天天气好。")
        #expect(session.canHide(for: card, hinted: true))
    }
}
