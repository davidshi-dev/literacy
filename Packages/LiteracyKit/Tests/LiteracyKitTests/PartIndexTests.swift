import Foundation
import Testing
@testable import LiteracyKit

/// 022 Story 1: tapping a part lists the To Learn words that contain it.
@MainActor
struct PartIndexTests {
    let store: VocabularyStore
    let language = try! SimplifiedChinese.bundled()

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    private func index() -> PartIndex {
        PartIndex(store: store, language: language, native: VocabularyStore.defaultNative)
    }

    @Test func listsToLearnWordsWithACharacterBuiltFromThePartOffMain() async throws {
        let words = ["河", "汉语", "天气", "水", "可以"].map { Words.token($0) }
        try await store.collect([Words.occasion(words)], language: language, native: VocabularyStore.defaultNative)
        let learned = try #require(try store.entry(for: "水"))
        try store.setFamiliarity(.fullyFamiliar, for: learned)   // Learned, not To Learn
        let found = try await index().words(containing: "氵")
        #expect(found == ["汉语", "河"])
        #expect(try await index().words(containing: "氵", except: "河") == ["汉语"], "the word being viewed is dropped")
        #expect(try await index().words(containing: "可") == ["可以", "河"], "a word whose own character is the part counts")
        #expect(try await index().words(containing: "𠃌x").isEmpty)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aRadicalFormAndItsEquivalentCharacterAreOnePart() async throws {
        let words = ["笔", "等", "水"].map { Words.token($0) }
        try await store.collect([Words.occasion(words)], language: language, native: VocabularyStore.defaultNative)
        // 笔 and 等 are both drawn with ⺮, which Unicode links to 𥫗, with no meaning, so 竹 (the Kangxi radical of the same name) stands in: the breakdown keeps the shape and says who it stands for.
        let drawn = try #require(language.breakdown(of: "笔")?.first?.breakdown?.parts.first)
        #expect(drawn.part == "⺮")
        #expect(drawn.equivalent == "竹")
        #expect(try await index().words(containing: drawn, except: "笔") == ["等"])
        #expect(try await index().words(containing: CharacterBreakdown.Part(part: "竹", role: .shape)) == ["笔", "等"],
                "tapping the equivalent lists the words drawn with the radical form too")
        #expect(try await index().words(containing: "⺮").isEmpty, "the index is keyed by the equivalent, not the drawn form")
    }

    @Test func aLanguageWithoutBreakdownsFindsNothing() async throws {
        let other = PartIndex(store: store, language: StandInLanguage(), native: VocabularyStore.defaultNative)
        #expect(try await other.words(containing: "氵").isEmpty)
    }

    @Test func commonPartsAreRankedAndTheUsersPartsAreMarked() async throws {
        let parts = language.commonParts(limit: 100)
        #expect(parts.count == 100)
        #expect(parts.map(\.rank) == Array(1...100), "rank order, from 1")
        #expect(parts.allSatisfy { !$0.examples.isEmpty })
        #expect(language.commonParts(limit: 0).isEmpty)
        #expect(StandInLanguage().commonParts(limit: 100).isEmpty)
        try await store.collect([Words.occasion([Words.token("河")])], language: language, native: VocabularyStore.defaultNative)
        let used = try await index().partsInUse()
        #expect(used.isSuperset(of: ["河", "氵", "可"]))
        #expect(!used.contains("木"))
        #expect(await store.worker.mainThreadRuns == 0)
    }
}
