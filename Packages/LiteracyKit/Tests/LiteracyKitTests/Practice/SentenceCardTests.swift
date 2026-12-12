import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 10: building the fill-gap and translate cards, and the rule that picks them.
@MainActor
struct SentenceCardTests {
    let fixture: SentenceFixture
    init() throws { fixture = try SentenceFixture() }

    /// Two sentences of its own and two of the bank's.
    func seed() async throws -> any LearningLanguage {
        try await fixture.sight("今天天气很好。", translation: "The weather is nice today.", at: 10)
        try await fixture.sight("天气很好。", translation: "The weather is nice.", at: 20)
        return try fixture.language(bank: [("天气好。", 9.9, ["天气", "好"]), ("今天天气好。", 9.5, ["今天", "天气", "好"])])
    }

    @Test func fillGapBlanksEveryOccurrenceOfTheWordInAGoodSentence() async throws {
        try await fixture.sight("天气好，天气很好。", translation: "Nice weather, very nice weather.")
        let card = try #require(await fixture.session([.fillGap], language: try fixture.language()).card)
        #expect(card.kind == .fillGap)
        #expect(card.sentence == .gap(pieces: ["", "好，", "很好。"], translation: "Nice weather, very nice weather."))
        #expect(card.sentence?.joined(blank: "＿") == "＿好，＿很好。")
        #expect(card.passage == nil && card.choices.isEmpty)
    }

    @Test func fillGapSentenceCanBeDeletedAndHiddenLikeAHint() async throws {
        try await fixture.sight("今天天气很好。", translation: "The weather is nice today.", at: 10)
        try await fixture.sight("天气很好。", translation: "The weather is nice.", at: 20)
        let hidden = HiddenSentences(defaults: UserDefaults(suiteName: "gap-\(UUID().uuidString)")!)
        let session = await fixture.session([.fillGap], language: try fixture.language(), hidden: hidden)
        let card = try #require(session.card)
        let first = try #require(card.sentenceText)
        #expect(card.shownSightingID != nil && session.canHide(for: card, hinted: false))
        #expect(await session.hideSentence(of: card, hinted: false) == ())
        let second = try #require(session.card)
        #expect(second.id == card.id && second.kind == .fillGap && second.sentenceText != first)
        #expect(hidden.texts == [first])
        #expect(await session.deleteSentence(of: second))
        #expect(try fixture.store.entry(for: "天气")?.sightingCount == 1)
        #expect(session.card?.id == card.id && session.card?.shownSightingID != second.shownSightingID)
    }

    @Test func fillGapSentenceLeavesTheCardBeforeTheWriteReturns() async throws {
        try await fixture.sight("今天天气很好。", translation: "The weather is nice today.", at: 10)
        try await fixture.sight("天气很好。", translation: "The weather is nice.", at: 20)
        let session = await fixture.session([.fillGap], language: try fixture.language())
        let card = try #require(session.card)
        let first = try #require(card.sentenceText)
        nonisolated(unsafe) var countWhenCardChanged: Int?
        let store = fixture.store
        withObservationTracking { _ = session.card } onChange: {
            MainActor.assumeIsolated { countWhenCardChanged = try? store.entry(for: "天气")?.sightingCount }
        }
        #expect(await session.deleteSentence(of: card))
        #expect(countWhenCardChanged == 2)   // the sentence changed while both sightings were still stored
        #expect(session.card?.sentenceText != first)
    }

    @Test func translateHoldsTheTranslationAndTheOriginal() async throws {
        try await fixture.sight("天气很好。", translation: "The weather is nice.")
        let card = try #require(await fixture.session([.translate], language: try fixture.language()).card)
        #expect(card.kind == .translate)
        #expect(card.sentence == .translate(translation: "The weather is nice.", original: "天气很好。"))
    }

    @Test func fillGapIsNotBuiltBeforeATranslationExists() async throws {
        try await fixture.sight("天气很好。")
        let card = try #require(await fixture.session([.fillGap, .writeSentence], language: try fixture.language()).card)
        #expect(card.kind == .writeSentence)
    }

    @Test func translateIsNotBuiltBeforeATranslationExists() async throws {
        try await fixture.sight("天气很好。")
        let card = try #require(await fixture.session([.translate, .writeSentence], language: try fixture.language()).card)
        #expect(card.kind == .writeSentence, "skipped to the next enabled kind, and the card did not wait on a translator")
    }

    @Test func fillGapIsSkippedForAWordWithNoGoodSentence() async throws {
        try await fixture.sight("序列化天气。")
        let card = try #require(await fixture.session([.fillGap, .writeSentence],
                                                     language: try fixture.language(bank: [("今天很好。", 9, ["今天", "很", "好"])])).card)
        #expect(card.kind == .writeSentence)
    }

    @Test func sentenceKindsAreSkippedBelowFamiliarityTwo() async throws {
        try await fixture.sight("天气很好。", level: .unfamiliar)
        let card = try #require(await fixture.session([.fillGap, .writeSentence, .read], language: try fixture.language()).card)
        #expect(card.kind == .read)
    }

    @Test func theSentenceComesFromTheHintsPoolAndNothingElse() async throws {
        let language = try await seed()
        var hinted = Set<String>()
        var gapped = Set<String>()
        for index in 0..<4 {
            let reading = await fixture.session([.writeReading], language: language, pick: { _ in index })
            let readingCard = try #require(reading.card)
            hinted.insert(try #require(await reading.hint(for: readingCard)))
            let gap = try #require(await fixture.session([.fillGap], language: language, pick: { min(index, $0 - 1) }).card)
            gapped.insert(try #require(gap.sentence?.joined(blank: "天气")))
        }
        #expect(hinted.count == 4)
        #expect(!gapped.isEmpty && gapped.isSubset(of: hinted), "only sentences that have a translation, from the same pool")
    }

    @Test func sentenceKindsOfferNoHint() async throws {
        let language = try await seed()
        for kind in [CardKind.writeSentence, .writeSentenceReading, .fillGap] {
            let session = await fixture.session([kind], language: language)
            let card = try #require(session.card)
            #expect(card.kind == kind)
            #expect(await session.hintAvailable(for: card) == false)
            #expect(await session.hint(for: card) == nil)
        }
    }
}
