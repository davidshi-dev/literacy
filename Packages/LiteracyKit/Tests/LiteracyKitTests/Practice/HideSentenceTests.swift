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
            let other = await self.session(.writeReading, language: language, pick: { _ in index }, hidden: hidden)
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
}
