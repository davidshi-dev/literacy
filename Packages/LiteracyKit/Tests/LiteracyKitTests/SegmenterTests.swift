import Foundation
import Testing
@testable import LiteracyKit

/// Dictionary containing exactly the given words, each with one reading "p-<word>".
struct FakeDictionary: DictionaryLookup {
    let words: Set<String>
    func readings(for simplified: String) -> [Reading] {
        words.contains(simplified) ? [Reading(pinyin: "p-\(simplified)", pinyinPlain: "p", definitions: ["d-\(simplified)"])] : []
    }
    func contains(_ simplified: String) -> Bool { words.contains(simplified) }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
}

struct SegmenterTests {
    @Test func splitsSentenceIntoDictionaryWords() throws {
        let segmenter = Segmenter(dictionary: try CEDICTDictionary.bundled())
        let words = segmenter.words(in: "他们正在讨论人工智能的发展")
        #expect(words.map(\.text) == ["他们", "正在", "讨论", "人工智能", "的", "发展"])
        #expect(words.first?.readings.first?.pinyin == "tā men")
    }

    @Test func dropsPunctuationDigitsAndLatin() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: ["我", "有", "个"]))
        #expect(segmenter.words(in: "我有3个iPhone!").map(\.text) == ["我", "有", "个"])
    }

    @Test func resplitsUnknownTokenByLongestDictionaryMatch() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: ["天气", "很好"]))
        #expect(segmenter.resplit("天气很好").map(\.text) == ["天气", "很好"])
    }

    @Test func resplitFallsBackToSingleCharacters() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: ["天气"]))
        #expect(segmenter.resplit("天气很好").map(\.text) == ["天气", "很", "好"])
    }

    @Test func keepsKnownTokenWhole() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: ["天气", "天", "气"]))
        #expect(segmenter.resplit("天气").map(\.text) == ["天气"])
    }

    @Test func mergeJoinsTokenWithNextAndLooksItUp() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: ["小笼包"]))
        let tokens = segmenter.tokens(["小笼", "包", "好"])
        let merged = segmenter.merge(tokens, at: 0)
        #expect(merged.map(\.text) == ["小笼包", "好"])
        #expect(merged[0].readings.first?.pinyin == "p-小笼包")
    }

    @Test func mergeAtLastIndexIsNoOp() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: []))
        let tokens = segmenter.tokens(["一", "二"])
        #expect(segmenter.merge(tokens, at: 1) == tokens)
    }

    @Test func splitBreaksTokenIntoCharacters() {
        let segmenter = Segmenter(dictionary: FakeDictionary(words: ["咖"]))
        let split = segmenter.split(segmenter.tokens(["我", "咖啡"]), at: 1)
        #expect(split.map(\.text) == ["我", "咖", "啡"])
        #expect(split[1].readings.count == 1)
        #expect(split[2].readings.isEmpty)
    }
}

/// Counts every dictionary call per text (001-screenshot-translate-and-capture FR-066).
final class CountingDictionary: DictionaryLookup, @unchecked Sendable {
    private let inner = FakeDictionary(words: ["天气", "很好", "今天", "咖啡"])
    private let lock = NSLock()
    private var readingCalls: [String: Int] = [:]
    private var containsCalls: [String: Int] = [:]

    /// The most times any one text was looked up, by either call.
    var maxCallsPerText: Int { lock.withLock { max(readingCalls.values.max() ?? 0, containsCalls.values.max() ?? 0) } }

    func readings(for simplified: String) -> [Reading] {
        lock.withLock { readingCalls[simplified, default: 0] += 1 }
        return inner.readings(for: simplified)
    }

    func contains(_ simplified: String) -> Bool {
        lock.withLock { containsCalls[simplified, default: 0] += 1 }
        return inner.contains(simplified)
    }

    func words(meaning: String, limit: Int) -> [WordToken] { inner.words(meaning: meaning, limit: limit) }
}

struct SegmenterLookupTests {
    @Test func aSeventyPassageCaptureLooksEachTextUpOnce() {
        let dictionary = CountingDictionary()
        let segmenter = Segmenter(dictionary: dictionary)
        let passages = (0..<70).map { _ in "今天天气很好咖啡" }
        let results = passages.map { segmenter.words(in: $0).map(\.text) }
        let first = results[0]
        #expect(!first.isEmpty)
        #expect(results.allSatisfy { $0 == first })
        #expect(dictionary.maxCallsPerText == 1)
    }
}
