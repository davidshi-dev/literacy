import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 011 Story 10: the sentences the user wrote or translated are kept with the word and its grade.
@MainActor
struct OwnSentenceStoreTests {
    let store: VocabularyStore

    init() throws { store = try VocabularyStore.inMemory() }

    func word() async throws -> (VocabEntry, PracticeWord) {
        try await store.collect([Words.occasion([Words.token("天气")], text: "天气好", at: 1)])
        let entry = try #require(try store.entry(for: "天气"))
        return (entry, PracticeWord(entry))
    }

    func input(_ text: String, knew: Bool = true, kind: CardKind = .writeSentence, original: String? = nil, at: Double = 10)
        -> OwnSentenceInput {
        OwnSentenceInput(text: text, original: original, kind: kind, knew: knew, writtenAt: Date(timeIntervalSince1970: at))
    }

    func answer(_ word: PracticeWord, kind: CardKind = .writeSentence, correct: Bool = true) -> PracticeAnswerInput {
        PracticeAnswerInput(word: word, kind: kind, correct: correct, at: Date(timeIntervalSince1970: 10))
    }

    @Test func theAnswerAndTheSentenceAreWrittenTogetherWithKindAndGrade() async throws {
        let (entry, word) = try await word()
        try await store.record(answer(word, kind: .translate), ownSentence: input("天气很好。", kind: .translate, original: "The weather is nice."))
        let list = try await store.ownSentences(of: entry.persistentModelID)
        #expect(list.total == 1)
        let kept = try #require(list.sentences.first)
        #expect(kept.text == "天气很好。" && kept.original == "The weather is nice." && kept.kind == .translate && kept.knew)
        #expect(kept.writtenAt == Date(timeIntervalSince1970: 10))
        let context = ModelContext(store.container)
        let answers = try context.fetch(FetchDescriptor<PracticeAnswer>())
        #expect(answers.count == 1 && answers.first?.kind == .translate)
    }

    @Test func aWordThatIsGoneKeepsNeitherTheAnswerNorTheSentence() async throws {
        let (entry, word) = try await word()
        let id = entry.persistentModelID
        try store.delete(entry)
        await #expect(throws: (any Error).self) { try await store.record(answer(word), ownSentence: input("天气")) }
        let context = ModelContext(store.container)
        #expect(try context.fetchCount(FetchDescriptor<PracticeAnswer>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<OwnSentence>()) == 0)
        _ = id
    }

    @Test func anAnswerWithoutASentenceKeepsNone() async throws {
        let (entry, word) = try await word()
        try await store.record(answer(word, kind: .fillGap))
        #expect(try await store.ownSentences(of: entry.persistentModelID).total == 0)
    }

    @Test func theListIsNewestFirstCappedAndCounted() async throws {
        let (entry, word) = try await word()
        for i in 0..<25 { try await store.record(answer(word), ownSentence: input("句子\(i)", at: Double(i))) }
        let list = try await store.ownSentences(of: entry.persistentModelID, limit: 20)
        #expect(list.total == 25 && list.sentences.count == 20)
        #expect(list.sentences.first?.text == "句子24" && list.sentences.last?.text == "句子5")
    }

    @Test func deletingTheWordDeletesItsSentences() async throws {
        let (entry, word) = try await word()
        try await store.record(answer(word), ownSentence: input("天气好"))
        try store.delete(entry)
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<OwnSentence>()) == 0)
    }

    @Test func aKeptSentenceCanBeDeletedAndTheWordKeepsTheRest() async throws {
        let (entry, word) = try await word()
        try await store.record(answer(word), ownSentence: input("一", at: 1))
        try await store.record(answer(word), ownSentence: input("二", at: 2))
        let list = try await store.ownSentences(of: entry.persistentModelID)
        try await store.deleteOwnSentence(try #require(list.sentences.first).id)
        let after = try await store.ownSentences(of: entry.persistentModelID)
        #expect(after.sentences.map(\.text) == ["一"] && after.total == 1)
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<PracticeAnswer>()) == 2, "answers stay recorded")
    }

    @Test func storeWorkRunsOffTheMainThread() async throws {
        let (entry, word) = try await word()
        try await store.record(answer(word), ownSentence: input("天气"))
        _ = try await store.ownSentences(of: entry.persistentModelID)
        try await store.deleteOwnSentence(try #require(try await store.ownSentences(of: entry.persistentModelID).sentences.first).id)
        #expect(await store.worker.mainThreadRuns == 0)
    }
}
