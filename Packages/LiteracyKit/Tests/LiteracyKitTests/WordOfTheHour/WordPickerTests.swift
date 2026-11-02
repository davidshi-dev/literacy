import Foundation
import Testing
@testable import LiteracyKit

/// A dictionary with a learning order: `order[i]` has rank i + 1; words in `unreadable` have no reading.
struct OrderedDictionary: DictionaryLookup {
    let order: [String]
    var unreadable: Set<String> = []
    func readings(for simplified: String) -> [Reading] {
        unreadable.contains(simplified) ? [] : [Reading(pinyin: "p", pinyinPlain: "p", definitions: ["d"])]
    }
    func contains(_ simplified: String) -> Bool { true }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)] {
        order.indices.dropFirst(rank).prefix(limit).map { (rank: $0 + 1, word: order[$0]) }
    }
}

@MainActor
struct WordPickerTests {
    let store: VocabularyStore
    init() throws { store = try VocabularyStore.inMemory() }

    func picker(_ order: [String], unreadable: Set<String> = []) -> WordPicker {
        WordPicker(language: SimplifiedChinese(dictionary: OrderedDictionary(order: order, unreadable: unreadable)),
                   native: "en", store: store)
    }

    @Test func theSetIsTheFirstLearnableWordsNotInTheListInOrder() async throws {
        try await store.collect([Words.occasion([Words.token("一"), Words.token("三")])])
        let set = try await picker(["一", "二", "三", "四", "五", "六"]).set(count: 3)
        #expect(set.map(\.word.text) == ["二", "四", "五"])
        #expect(set.map(\.rank) == [2, 4, 5])
    }

    @Test func aWordDeletedFromTheListIsEligibleAgain() async throws {
        let id = UUID()
        try await store.collect([Words.occasion([Words.token("一")], id: id)])
        #expect(try await picker(["一", "二"]).set(count: 1).map(\.word.text) == ["二"])
        try store.removeOccasion(id)
        #expect(try await picker(["一", "二"]).set(count: 1).map(\.word.text) == ["一"])
    }

    @Test func fewerWordsLeftThanAskedGivesWhatIsLeft() async throws {
        #expect(try await picker(["一", "二"]).set(count: 5).map(\.word.text) == ["一", "二"])
        #expect(try await picker(["一", "二"], unreadable: ["一"]).set(count: 5).map(\.word.text) == ["二"])
    }

    @Test func skippedWordsDoNotCountAgainstTheBatchAndAPairWithNoWordsIsEmpty() async throws {
        // 120 words that cannot be taught, then 60 in the list, then one good word: past several batches of 50.
        let bad = (0..<120).map { "无\($0)" }
        let listed = (0..<60).map { "列\($0)" }
        try await store.collect([Words.occasion(listed.map { Words.token($0) }, text: "listed")])
        // "无N" is not all Han, so it is skipped without a reading check.
        #expect(try await picker(bad + listed + ["好"]).set(count: 1).map(\.word.text) == ["好"])
        #expect(try await picker([]).set(count: 1).isEmpty)
        #expect(try await WordPicker(language: StandInLanguage(), native: "en", store: store).set(count: 1).isEmpty)
    }

    @Test func listedAmongNamesTheWordsStillInTheList() async throws {
        try await store.collect([Words.occasion([Words.token("一")])])
        #expect(try await picker(["一", "二"]).listed(among: ["一", "二"]) == ["一"])
    }

    @Test func aFailedBatchCheckStopsTheWalkAtOnce() throws {
        struct Failure: Error {}
        final class Reads: @unchecked Sendable { var batches = 0 }
        struct Counting: DictionaryLookup {
            let reads: Reads
            func readings(for simplified: String) -> [Reading] { [Reading(pinyin: "p", pinyinPlain: "p", definitions: ["d"])] }
            func contains(_ simplified: String) -> Bool { true }
            func words(meaning: String, limit: Int) -> [WordToken] { [] }
            func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)] {
                reads.batches += 1
                return (rank..<min(rank + limit, 500)).map { (rank: $0 + 1, word: "字\($0)") }
            }
        }
        let reads = Reads()
        let language = SimplifiedChinese(dictionary: Counting(reads: reads))
        #expect(throws: Failure.self) { try language.learnableWords(after: 0, limit: 1, skipping: { _ in throw Failure() }) }
        #expect(reads.batches == 1)
    }

    /// The worst case: the list holds the first 5,000 words of the real learning order and the set is the largest
    /// the setting allows (300), so making it walks past all 5,000 and then reads 300 more.
    @Test func latencyMakingA300WordSetOnA5000WordListIsQuickAndOffTheMainThread() async throws {
        let language = try SimplifiedChinese.bundled()
        let first = language.learnableWords(after: 0, limit: 5_300, skipping: { _ in [] })
        let words = first.prefix(5_000).map(\.word)
        for chunk in stride(from: 0, to: words.count, by: 500) {
            try await store.collect([Words.occasion(Array(words[chunk..<chunk + 500]), text: "c\(chunk)")])
        }
        let picker = WordPicker(language: language, native: "en", store: store)
        var set: [RankedWord] = []
        let best = try await bestTime(within: .milliseconds(50)) { set = try await picker.set(count: 300) }
        #expect(set.map(\.word.text) == first[5_000..<5_300].map(\.word.text))
        #expect(best < .milliseconds(50), "making the set took \(best)")
        #expect(await store.worker.mainThreadRuns == 0)
    }
}
