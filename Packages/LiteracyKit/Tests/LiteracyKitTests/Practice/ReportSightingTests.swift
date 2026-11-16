import Foundation
import Testing
@testable import LiteracyKit

/// 008 Story 2 on a practice card and its hint: the sentence of the owner's own captures can be reported, a library
/// sentence cannot, and a report that removes the sighting swaps the card's sentence as a delete does.
extension HintTests {
    @Test func aSightingForAReportHoldsItsTextWordsInOrderCropAndOriginInOneFetchOffMain() async throws {
        try await store.sight([Words.token("很"), Words.weather, Words.token("好")], "天气很好。", at: 10)
        let session = await session(.read, language: try language(bank: []))
        let id = try #require(session.card?.passage?.sightingID)
        let found = try #require(await store.reportSighting(id))
        #expect(found.id == id && found.text == "天气很好。" && found.origin == .screenshot)
        #expect(found.words == ["天气", "很", "好"])
        #expect(await store.reportSighting(UUID()) == nil)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aCardAndHintSentenceOfTheOwnersCapturesGiveAReportSourceButALibraryOneDoesNot() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        let session = await session(.writeReading, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]), pick: { _ in 0 })
        let card = try #require(session.card)
        let hint = try #require(await session.hint(for: card))
        let source = try #require(await session.reportSource(forHintOf: card))
        #expect(source.text == hint)

        let library = await self.session(.read, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        let own = try #require(library.card)
        #expect(await library.reportSource(for: own)?.text == "今天天气很好。")
        _ = await library.sentenceReported(try #require(own.passage?.sightingID), on: own)
        #expect(library.card?.passage?.sightingID == nil)
        #expect(await library.reportSource(for: try #require(library.card)) == nil)
    }

    @Test func aReportThatRemovesTheSightingSwapsTheCardsSentenceKeepingItsIdentity() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        try await store.sight([Words.weather], "天气很好。", at: 20)
        let session = await session(.read, language: try language(bank: []))
        let card = try #require(session.card)
        let id = try #require(card.passage?.sightingID)
        try store.removeOccasion(id)                     // what a not-text report does
        await session.sentenceReported(id, on: card)
        let next = try #require(session.card)
        #expect(next.id == card.id && next.passage?.text == "天气很好。")
    }
}
