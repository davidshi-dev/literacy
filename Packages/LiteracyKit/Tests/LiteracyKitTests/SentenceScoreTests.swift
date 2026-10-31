import Foundation
import Testing
@testable import LiteracyKit

/// 011 Story 2: a sentence is a good example when its words are as common as an ordinary sentence's.
struct SentenceScoreTests {
    /// Words with set frequencies and an optional pass line; every word it knows is a dictionary word.
    private struct Frequencies: DictionaryLookup {
        let counts: [String: Int]
        var sentenceLine: Double?
        func readings(for simplified: String) -> [Reading] {
            counts[simplified] == nil ? [] : [Reading(pinyin: "x", pinyinPlain: "x", definitions: ["d"])]
        }
        func contains(_ simplified: String) -> Bool { counts[simplified] != nil }
        func words(meaning: String, limit: Int) -> [WordToken] { [] }
        func frequencies(for words: [String]) -> [String: Int] { counts.filter { words.contains($0.key) } }
    }

    private func language(line: Double?) -> SimplifiedChinese {
        SimplifiedChinese(dictionary: Frequencies(counts: ["天气": 9000, "很": 7000, "好": 5000, "协议": 200, "序列化": 3],
                                                  sentenceLine: line))
    }

    @Test func aSentenceScoresTheMedianFrequencyOfItsWords() {
        let language = language(line: nil)
        #expect(language.sentenceScore("天气") == 9000)
        // Three words: the middle one.
        #expect(language.sentenceScore("天气很好") == 7000)
        // Two words: the mean of both.
        #expect(language.sentenceScore("协议序列化") == 101.5)
    }

    @Test func aWordTheDictionaryLacksCountsAsFrequencyZero() {
        // 天气 (9000), 很 (7000), then the single characters 不 and 存 that the dictionary has no entry for.
        #expect(language(line: nil).sentenceScore("天气很不存") == 3500)
    }

    @Test func aSentenceWithNoWordsHasNoScore() {
        #expect(language(line: nil).sentenceScore("123, abc!") == nil)
    }

    @Test func commonWordsScoreAboveTechnicalOnesInTheBundledDictionary() throws {
        let language = try SimplifiedChinese.bundled()
        let ordinary = try #require(language.sentenceScore("今天天气很好，我想去公园玩。"))
        let technical = try #require(language.sentenceScore("该协议规定了异步序列化的拓扑约束。"))
        #expect(ordinary > technical)
    }

    @Test func aSentenceIsGoodAtOrAboveTheLineFromTheDictionary() {
        let language = language(line: 7000)
        #expect(language.goodSentenceLine == 7000)
        #expect(language.isGoodSentence("天气很好"))      // 7000: at the line
        #expect(language.isGoodSentence("天气"))          // 9000
        #expect(!language.isGoodSentence("协议序列化"))   // 101.5
        #expect(!language.isGoodSentence("123"))         // no words, no score
    }

    @Test func aDictionaryWithNoLineMakesNothingGood() {
        let language = language(line: nil)
        #expect(language.goodSentenceLine == nil)
        #expect(!language.isGoodSentence("天气"))
    }

    @Test func theLinePassesTheGivenShareOfTheScoresAndTheRestFail() {
        let scores = (1...200).map(Double.init)
        let line = SentenceScore.line(of: scores)
        #expect(scores.filter { $0 >= line }.count == 190)   // 95%
        #expect(SentenceScore.line(of: [3, 3, 3, 3]) == 3)    // ties pass
    }

    // The shipped line, from the build over the corpus (tools/build_dict.py), on sentences the build never saw:
    // the keyboard's held-out typing sentences (tools/rime_corpus.py leaves them out of the corpus).
    @Test func theShippedLinePassesOrdinarySentencesItNeverSawAndFailsTechnicalOnes() throws {
        let language = try SimplifiedChinese.bundled()
        #expect(language.goodSentenceLine != nil, "cedict.sqlite has no meta.sentence_line: run tools/build_dict.py")
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "RimeEngineTests/Fixtures/sentences.tsv")
        let held = try String(contentsOf: fixture, encoding: .utf8).split(separator: "\n")
            .map { String($0.split(separator: "\t")[1]) }
        let passed = held.filter(language.isGoodSentence).count
        #expect(Double(passed) / Double(held.count) >= 0.85, "passed \(passed) of \(held.count)")

        let technical = ["该协议规定了异步序列化的拓扑约束。", "线粒体通过氧化磷酸化合成三磷酸腺苷。",
                         "编译器在中间表示上执行常量折叠和死代码消除。", "该算法的渐近时间复杂度为对数线性。",
                         "离心泵的汽蚀余量取决于叶轮入口的压力。"]
        // The median is dominated by function words (的, 了, 在), so a technical sentence with enough of them still
        // passes (research R8 measured 16 of 23 flagged); the line only has to refuse the clearly rare ones.
        let refused = technical.filter { !language.isGoodSentence($0) }
        #expect(refused.count >= 2, "refused \(refused.count) of \(technical.count)")
        #expect(refused.contains("线粒体通过氧化磷酸化合成三磷酸腺苷。"))
    }
}
