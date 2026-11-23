import Foundation
import LiteracyDictionary
import SQLite3
import Testing
@testable import LiteracyKit

struct CEDICTDictionaryTests {
    let dictionary: CEDICTDictionary

    init() throws {
        dictionary = try CEDICTDictionary.bundled()
    }

    @Test func orderedWordsFollowTheRankAfterAGivenRankAndStopAtTheEnd() {
        let first = dictionary.orderedWords(after: 0, limit: 5)
        #expect(first.map(\.rank) == [1, 2, 3, 4, 5])
        let next = dictionary.orderedWords(after: 3, limit: 3)
        #expect(next.map(\.rank) == [4, 5, 6])
        #expect(next.map(\.word) == first.map(\.word).dropFirst(3) + [dictionary.orderedWords(after: 5, limit: 1)[0].word])
        #expect(dictionary.orderedWords(after: 10_000_000, limit: 5).isEmpty)
        #expect(dictionary.orderedWords(after: 0, limit: 0).isEmpty)
    }

    @Test func theOrderStartsAtLevelOneMostCommonFirstAndKeepsTheLevelsAscending() {
        let ordered = dictionary.orderedWords(after: 0, limit: 5_000)
        let levels = dictionary.levels(for: ordered.map(\.word))
        #expect(levels[ordered[0].word] == 1)
        // The same level read the way practice's new-word order reads it (`levels(for:)`, none after the highest).
        let keys = ordered.map { levels[$0.word] ?? Int.max }
        #expect(keys == keys.sorted())
        let frequencies = dictionary.frequencies(for: ordered.map(\.word))
        let levelOne = ordered.prefix { levels[$0.word] == 1 }.map { frequencies[$0.word] ?? 0 }
        #expect(levelOne.count > 100 && levelOne == levelOne.sorted(by: >))
        #expect(Set(ordered.map(\.word)).count == ordered.count)
    }

    @Test func latencyAReadOfTwoHundredWordsFromTheStartIsBounded() {
        let clock = ContinuousClock()
        var words: [(rank: Int, word: String)] = []
        let elapsed = clock.measure { words = dictionary.orderedWords(after: 0, limit: 200) }
        #expect(words.count == 200)
        #expect(elapsed < .milliseconds(20))
    }

    @Test func looksUpPinyinAndDefinitions() {
        let readings = dictionary.readings(for: "天气")
        #expect(readings.first?.pinyin == "tiān qì")
        #expect(readings.first?.pinyinPlain == "tianqi")
        #expect(readings.first?.definitions == ["weather"])
    }

    @Test func returnsEmptyForUnknownWord() {
        #expect(dictionary.readings(for: "不存在的词语") == [])
        #expect(!dictionary.contains("不存在的词语"))
        #expect(dictionary.contains("今天"))
    }

    @Test func returnsAllReadingsWithMostSensesFirst() {
        let pinyins = dictionary.readings(for: "行").map(\.pinyin)
        #expect(pinyins.first == "xíng")
        #expect(Set(pinyins).isSuperset(of: ["xíng", "háng"]))
    }

    @Test func rankingPutsVariantOnlyReadingsLast() {
        let variant = Reading(pinyin: "rǔ", pinyinPlain: "ru", definitions: ["old variant of 汝[ru3]"])
        let real = Reading(pinyin: "nǚ", pinyinPlain: "nu", definitions: ["female"])
        #expect(CEDICTDictionary.ranked([variant, real]) == [real, variant])
    }

    @Test func rankingPrefersMoreSenses() {
        let few = Reading(pinyin: "a", pinyinPlain: "a", definitions: ["x"])
        let many = Reading(pinyin: "b", pinyinPlain: "b", definitions: ["x", "y", "z"])
        #expect(CEDICTDictionary.ranked([few, many]) == [many, few])
    }

    @Test func rankingPutsProperNounReadingsAfterCommonOnes() {
        let surname = Reading(pinyin: "Zhāng", pinyinPlain: "zhang", definitions: ["surname Zhang", "a", "b"])
        let common = Reading(pinyin: "zhāng", pinyinPlain: "zhang", definitions: ["to open up"])
        #expect(CEDICTDictionary.ranked([surname, common]) == [common, surname])
    }
}

extension CEDICTDictionaryTests {
    @Test func sharedStatementsAnswerConcurrentLookupsCorrectly() async {
        let dictionary = self.dictionary
        let ok = await withTaskGroup(of: Bool.self) { group in
            for i in 0..<200 {
                group.addTask {
                    i.isMultiple(of: 2)
                        ? dictionary.readings(for: "天气").first?.pinyin == "tiān qì"
                        : !dictionary.contains("不存在的词语") && dictionary.contains("今天")
                }
            }
            return await group.reduce(true) { $0 && $1 }
        }
        #expect(ok)
    }

    /// Every word the build gave a level, read straight from the file.
    private func listedLevels() -> [String: Int] {
        var handle: OpaquePointer?
        sqlite3_open_v2(BundledDictionary.url!.path, &handle, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(handle) }
        var statement: OpaquePointer?
        sqlite3_prepare_v2(handle, "SELECT simplified, MIN(hsk_level) FROM entries WHERE hsk_level IS NOT NULL GROUP BY simplified",
                           -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        var result: [String: Int] = [:]
        while sqlite3_step(statement) == SQLITE_ROW {
            result[String(cString: sqlite3_column_text(statement, 0))] = Int(sqlite3_column_int(statement, 1))
        }
        return result
    }

    @Test func themeNamesAreTheTwelveInFileOrderAndAWordKnowsItsThemes() {
        #expect(dictionary.themeNames.count == 12)
        #expect(dictionary.themeNames.first == "food and drink" && dictionary.themeNames.last == "time and dates")
        #expect(dictionary.themes(for: ["米饭", "不存在的词语"]) == ["米饭": ["food and drink"]])
        #expect(dictionary.themes(for: []) == [:])
    }

    @Test func themesOfABatchLargerThanOneChunkAreAllFound() {
        let words = dictionary.orderedWords(after: 0, limit: CEDICTDictionary.batchSize * 3).map(\.word)
        #expect(dictionary.themes(for: words + ["龘龘龘"]).keys.allSatisfy { words.contains($0) })
        #expect(dictionary.themes(for: words).count > 100)
    }

    /// The target: every list word the dictionary has gets its level, in a batch larger than one chunk;
    /// a word beyond the list gets none.
    @Test func levelsOfABatchLargerThanOneChunkCoverEveryListedWord() {
        let listed = listedLevels()
        #expect(listed.count > 10_000)
        #expect(listed.count > CEDICTDictionary.batchSize * 2)
        let batch = Array(listed.keys) + ["不存在的词语", "龘龘龘"]
        #expect(dictionary.levels(for: batch) == listed)
        #expect(Set(listed.values) == [1, 2, 3, 4, 5, 6, 7])
        #expect(dictionary.levels(for: ["爱好", "不存在的词语"]) == ["爱好": 1])
        #expect(dictionary.levels(for: []) == [:])
    }
}
