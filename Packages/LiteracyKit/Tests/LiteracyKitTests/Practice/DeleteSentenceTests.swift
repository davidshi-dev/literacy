import Foundation
import Testing
@testable import LiteracyKit

/// 001 Story 12 on a practice card and its hint: the sentence of the owner's own captures can be deleted (the whole
/// sighting, the word stays), the card shows the next good sentence or the library's, grading is unchanged, and a
/// bundled library sentence cannot be deleted.
extension HintTests {
    @Test func aCardAndHintSentenceOfTheOwnersCapturesCarryTheirSighting() async throws {
        let language = try await seed()
        let session = await session(.read, language: language)
        let card = try #require(session.card)
        #expect(card.passage?.sightingID != nil)
        let hint = try #require(await session.hint(for: card))
        #expect(session.hintIsDeletable(for: card) == ["今天天气很好。", "天气很好。"].contains(hint))
    }

    @Test func deletingTheCardsSentenceRemovesItsWholeSightingAndShowsTheNextOne() async throws {
        // One sighting of two sentences, the first the better one, and a second sighting.
        try await store.sight([Words.weather], "今天天气很好。我们明天去公园玩。", at: 10)
        try await store.sight([Words.weather], "天气很好。", at: 20)
        let session = await session(.read, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        let card = try #require(session.card)
        let shown = try #require(card.passage?.text)
        #expect(shown == "今天天气很好。")
        #expect(await session.deleteSentence(of: card))
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.sightingCount == 1)          // the whole sighting went, not one sentence of it
        #expect(entry.occasions.map(\.text) == ["天气很好。"])
        let next = try #require(session.card)
        #expect(next.passage?.text == "天气很好。")
        #expect(next.word == card.word && next.kind == card.kind)
    }

    @Test func withNoOwnSentenceLeftTheCardShowsTheLibrarys() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        let session = await session(.read, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        let card = try #require(session.card)
        #expect(await session.deleteSentence(of: card))
        #expect(session.card?.passage?.text == "天气好。")
        #expect(session.card?.passage?.sightingID == nil)
        #expect(try store.entry(for: "天气")?.sightingCount == 0)   // the word stays
        // A library sentence has no delete.
        #expect(await session.deleteSentence(of: try #require(session.card)) == false)
        #expect(try store.entry(for: "天气") != nil)
    }

    @Test func gradingIsUnchangedAfterADelete() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        try await store.sight([Words.weather], "天气很好。", at: 20)
        let session = await session(.read, language: try language(bank: []))
        #expect(await session.deleteSentence(of: try #require(session.card)))
        session.reveal()
        await session.grade(knew: true)
        #expect(session.result?.correct == true)
        let entry = try #require(try store.entry(for: "天气"))
        #expect(try store.lastAnswers(for: entry, limit: 5).count == 1)
    }

    @Test func aDeletedHintSentenceIsNeverOfferedAgain() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        try await store.sight([Words.weather], "天气很好。", at: 20)
        let session = await session(.writeReading, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]), pick: { _ in 0 })
        let card = try #require(session.card)
        let hint = try #require(await session.hint(for: card))
        #expect(session.hintIsDeletable(for: card))
        #expect(await session.deleteHint(for: card))
        #expect(session.hintIsDeletable(for: card) == false)
        for _ in 0..<4 { #expect(await session.hint(for: card) != hint) }
        #expect(try store.entry(for: "天气")?.sightingCount == 1)
    }

    @Test func aLibraryHintCannotBeDeleted() async throws {
        try await store.sight([Words.weather], "序列化天气。", at: 10)   // not a good sentence: only the library's is offered
        let session = await session(.writeReading, language: try language(bank: [("天气好。", 9.9, ["天气", "好"])]))
        let card = try #require(session.card)
        #expect(await session.hint(for: card) == "天气好。")
        #expect(session.hintIsDeletable(for: card) == false)
        #expect(await session.deleteHint(for: card) == false)
    }

    @Test func aWrongAnswersRepeatDoesNotShowADeletedSentence() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        try await store.sight([Words.weather], "天气很好。", at: 20)
        let session = await session(.read, language: try language(bank: []))
        let first = try #require(session.card)
        let shown = try #require(first.passage?.text)
        session.reveal()
        await session.grade(knew: false)              // the word comes back as a repeat with the same sentence
        #expect(await session.deleteSentence(of: first))
        await session.advance()
        #expect(session.card?.isRepeat == true)
        #expect(session.card?.passage?.text != shown)
    }

    @Test func theCardKeepsItsIdentityWhenItsSentenceIsDeleted() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        try await store.sight([Words.weather], "天气很好。", at: 20)
        let session = await session(.read, language: try language(bank: []))
        let card = try #require(session.card)
        #expect(await session.deleteSentence(of: card))
        let next = try #require(session.card)
        #expect(next.id == card.id && next.passage?.text != card.passage?.text)
    }

    @Test func aRepeatShowingASameTextSightingDoesNotShowTheSentenceAfterItsTwinIsDeleted() async throws {
        try await store.sight([Words.weather], "今天天气很好。", at: 10)
        // The same text, another sighting (a screenshot passage is stored once, a typed one each time).
        try await store.collect([NewOccasion(id: UUID(), text: "今天天气很好。", reading: nil, cropJPEG: nil, origin: .keyboard,
                                             capturedAt: Date(timeIntervalSince1970: 11), words: [Words.weather])])
        try await store.sight([Words.weather], "天气很好。", at: 5)
        let session = await session(.read, language: try language(bank: []))
        let first = try #require(session.card)
        let shown = try #require(first.passage)
        session.reveal()
        await session.grade(knew: false)              // the repeat shows `shown`
        let twin = try #require(try store.entry(for: "天气")?.occasions
            .first { $0.text == shown.text && $0.id != shown.sightingID })
        // Delete the twin: both sightings of that text go, so the repeat may not show it.
        let aimed = Card(id: first.id, kind: first.kind, word: first.word,
                         passage: PracticePassage(text: shown.text, translation: nil, cropJPEG: nil, sightingID: twin.id),
                         choices: first.choices, rightChoice: first.rightChoice, isRepeat: false)
        #expect(await session.deleteSentence(of: aimed))
        await session.advance()
        #expect(session.card?.isRepeat == true)
        #expect(session.card?.passage?.text == "天气很好。")
    }

    /// Issue #86: a handled error in a practice session is an error event like a capture's: the stage and a short
    /// message of the error itself, never the sentence.
    @Test func aFailedDeleteIsRecordedAsAnErrorEvent() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "delete-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "store.sqlite")
        let seeded = try VocabularyStore.local(at: url)
        let plain = Words.occasion([Words.weather], text: "今天天气很好。", at: 10)
        try await seeded.collect([NewOccasion(id: plain.id, text: plain.text, translation: nil, cropJPEG: nil,
                                              origin: .screenshot, capturedAt: plain.capturedAt, words: [Words.weather])])
        let errorLog = ErrorLog()
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], order: .bestKnownFirst, newPerDay: 10),
                                      store: try .readOnly(at: url), language: try language(bank: []), errors: errorLog.reporter,
                                      clock: clock, shuffle: { $0.sorted() })
        await session.start()
        let card = try #require(session.card)
        #expect(card.passage?.sightingID != nil)
        #expect(await session.deleteSentence(of: card) == false)
        let entries = try await errorLog.recorded()
        #expect(entries.map(\.stage) == ["deleteSentence"])
        #expect(entries.first?.message.contains("今天天气很好") == false)
    }

    /// A write that fails in a practice session is an error event, and practice carries on: a failed answer save,
    /// and "I know this" each name their stage.
    @Test func failedWritesOfAnAnswerAndKnowThisAreRecorded() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "writes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "store.sqlite")
        let seeded = try VocabularyStore.local(at: url)
        for (i, text) in ["今天天气很好。", "天气很好。"].enumerated() {
            try await seeded.collect([Words.occasion([Words.weather], text: text, at: 10 + Double(i))])
        }
        let errorLog = ErrorLog()
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], order: .bestKnownFirst, newPerDay: 10),
                                      store: try .readOnly(at: url), language: try language(bank: []), errors: errorLog.reporter,
                                      clock: clock, shuffle: { $0.sorted() })
        await session.start()
        await session.knowThis()
        session.reveal()
        await session.grade(knew: true)
        #expect(session.result?.correct == true)
        let stages = try await errorLog.recorded().compactMap(\.stage).sorted()
        #expect(stages == ["markKnown", "recordAnswer"])
    }
}
