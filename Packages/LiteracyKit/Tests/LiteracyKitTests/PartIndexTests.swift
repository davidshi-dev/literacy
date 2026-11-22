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

    @Test func aLanguageWithoutBreakdownsFindsNothing() async throws {
        let other = PartIndex(store: store, language: StandInLanguage(), native: VocabularyStore.defaultNative)
        #expect(try await other.words(containing: "氵").isEmpty)
    }
}
