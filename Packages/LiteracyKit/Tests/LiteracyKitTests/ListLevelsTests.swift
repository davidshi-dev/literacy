import Foundation
import Testing
@testable import LiteracyKit

/// Counts the level lookups it is asked and the threads they ran on.
private final class CountingLevels: DictionaryLookup, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var batches: [[String]] = []
    private(set) var onMain = 0
    let levels: [String: Int]
    init(_ levels: [String: Int]) { self.levels = levels }
    func readings(for simplified: String) -> [Reading] { [] }
    func contains(_ simplified: String) -> Bool { false }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func levels(for words: [String]) -> [String: Int] {
        lock.withLock {
            batches.append(words)
            if pthread_main_np() != 0 { onMain += 1 }
        }
        return Dictionary(uniqueKeysWithValues: words.compactMap { w in levels[w].map { (w, $0) } })
    }
}

/// The level on a To Learn row (024-word-levels, Story 1).
@MainActor
struct ListLevelsTests {
    @Test func rowsCarryLevelsLookedUpOncePerLoadOffTheMainThread() async throws {
        let store = try VocabularyStore.inMemory()
        // Words collected before levels existed: collected with no language involved.
        try await store.collect([Words.occasion([Words.weather, Words.today, Words.coffee], at: 1)])
        let dictionary = CountingLevels(["天气": 2, "今天": 1])
        let rows = try await store.listItems(in: SimplifiedChinese(dictionary: dictionary), native: "en")
        let level = Dictionary(uniqueKeysWithValues: rows.map { ($0.text, $0.level) })
        #expect(level["天气"] == 2 && level["今天"] == 1)
        #expect(level["咖啡"] == .some(nil), "a word beyond the list has no level")
        #expect(dictionary.batches.count == 1 && Set(dictionary.batches[0]) == ["天气", "今天", "咖啡"])
        #expect(dictionary.onMain == 0)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aWordBeyondTheListIsLabelled() {
        #expect(SimplifiedChinese(dictionary: CountingLevels([:])).levelLabel(nil) == "Beyond HSK")
    }

    @Test func everyStartLevelHasALabelAndALanguageWithoutAListHasNone() {
        let chinese = SimplifiedChinese(dictionary: CountingLevels([:]))
        #expect(chinese.startLevels == Array(1...7))
        #expect(chinese.startLevels.allSatisfy { chinese.levelLabel($0) != nil })
        #expect(StandInLanguage().startLevels.isEmpty)
    }
}
