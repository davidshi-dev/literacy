import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// The re-read on made-up passages and readings.
struct PassageRereadTests {
    let reread = PassageReread(language: SimplifiedChinese(dictionary: FakeDictionary(words: [])))
    let box = CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.03)

    func passage(_ text: String, confidence: Float = 0.5, rejection: PassageRejection? = nil) -> Passage {
        Passage(text: text, boundingBox: box, confidence: confidence, relativeHeight: 1.4, rejection: rejection)
    }

    @Test func takesTheRereadWhenItHasChineseAndIsMoreConfident() {
        let result = reread.choose(passage("鹤蜜雪冰城！三氏杰装"), reading: .init(text: "汪氏皮影", confidence: 0.6))
        #expect(result.text == "汪氏皮影")
    }

    @Test func keepsTheFirstTextWhenTheRereadIsExactlyAsConfident() {
        let result = reread.choose(passage("鹤蜜雪冰城！三氏杰装"), reading: .init(text: "汪氏皮影", confidence: 0.5))
        #expect(result.text == "鹤蜜雪冰城！三氏杰装")
    }

    @Test func keepsTheFirstTextWhenTheRereadIsLessConfident() {
        let result = reread.choose(passage("今天天气", confidence: 0.5), reading: .init(text: "今天大气", confidence: 0.3))
        #expect(result.text == "今天天气")
    }

    @Test func keepsTheFirstTextWhenTheRereadHasNoChinese() {
        #expect(reread.choose(passage("今天天气"), reading: .init(text: "volvcllclcc", confidence: 1)).text == "今天天气")
        #expect(reread.choose(passage("今天天气"), reading: nil).text == "今天天气")
    }

    /// A crop that takes in a neighbouring line reads more than the passage holds.
    @Test func keepsTheFirstTextWhenTheRereadIsLonger() {
        let first = passage("蜜雪冰城 | 汪氏皮影", confidence: 0.3)
        let leaked = PassageReread.Reading(text: "汪氏皮影 室雪冰城 WANG'S SHADOW", confidence: 0.5)
        #expect(reread.choose(first, reading: leaked).text == "蜜雪冰城 | 汪氏皮影")
        let same = PassageReread.Reading(text: "蜜雪冰城汪氏皮影", confidence: 0.5)
        #expect(reread.choose(first, reading: same).text == "蜜雪冰城汪氏皮影")
    }

    @Test func aRereadNeverMovesOrResizesThePassage() {
        let first = passage("鹤蜜雪冰城", confidence: 0.3)
        let result = reread.choose(first, reading: .init(text: "蜜雪冰城", confidence: 1))
        #expect(result.id == first.id)
        #expect(result.boundingBox == box && result.relativeHeight == 1.4)
        #expect(result.confidence == 1)
    }

    /// A crop holds neighbouring lines in its padding; only lines centred in the passage's own box count.
    @Test func readingJoinsLinesInsideTheBoxAndIgnoresNeighbours() throws {
        let region = CGRect(x: 0.2, y: 0.3, width: 0.6, height: 0.4)
        let lines: [PassageReread.Line] = [
            .init(text: "汪氏皮影", box: CGRect(x: 0.5, y: 0.4, width: 0.2, height: 0.2), confidence: 0.5),
            .init(text: "蜜雪冰城", box: CGRect(x: 0.25, y: 0.4, width: 0.2, height: 0.2), confidence: 1),
            .init(text: "上一行", box: CGRect(x: 0.2, y: 0.02, width: 0.5, height: 0.2), confidence: 1),
        ]
        let reading = try #require(PassageReread.reading(from: lines, inside: region))
        #expect(reading.text == "蜜雪冰城 汪氏皮影")
        #expect(reading.confidence == 0.5)
        #expect(PassageReread.reading(from: [lines[2]], inside: region) == nil)
    }

    /// Two lines side by side read left to right even when the right one stands a little higher and is shorter
    /// (backtest case 0CED819E): a row is decided by the lines overlapping vertically, not by their top edges.
    @Test func readingKeepsSideBySideLinesInRowOrder() throws {
        let region = CGRect(x: 0, y: 0, width: 1, height: 1)
        let lines: [PassageReread.Line] = [
            .init(text: "右边", box: CGRect(x: 0.6, y: 0.22, width: 0.35, height: 0.38), confidence: 0.5),
            .init(text: "左边", box: CGRect(x: 0.0, y: 0.24, width: 0.53, height: 0.58), confidence: 0.3),
        ]
        let reading = try #require(PassageReread.reading(from: lines, inside: region, separator: ""))
        #expect(reading.text == "左边右边")
    }

    /// The re-read of a paragraph joins its lines as the first read did, so an
    /// unchanged paragraph reads the same text.
    @Test func readingJoinsLinesWithTheLanguagesSeparator() throws {
        let region = CGRect(x: 0, y: 0, width: 1, height: 1)
        let lines: [PassageReread.Line] = [
            .init(text: "今天天气很好，", box: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.1), confidence: 1),
            .init(text: "我们去公园。", box: CGRect(x: 0.1, y: 0.22, width: 0.8, height: 0.1), confidence: 1),
        ]
        let chinese = try #require(PassageReread.reading(from: lines, inside: region, separator: ""))
        #expect(chinese.text == "今天天气很好，我们去公园。")
    }

    func run(_ passages: [Passage], limit: Int = 4,
             read: @escaping @Sendable (Passage) async throws -> PassageReread.Reading?) async -> [RereadResult] {
        var results: [RereadResult] = []
        await reread.run(passages, limit: limit, read: read) { results.append($0) }
        return results
    }

    /// Only kept passages with learning-language text that are not fully confident are read.
    @Test func rereadsOnlyKeptPassagesThatAreNotFullyConfident() async {
        let passages = [
            passage("一二三", confidence: 0.5),
            passage("四五六", confidence: 1),
            passage("七八九", confidence: 0.5, rejection: .pictureLike),
            passage("hello world", confidence: 0.5),
        ]
        let asked = Asked()
        let results = await run(passages) { p in
            await asked.add(p.text)
            return .init(text: "改", confidence: 1)
        }
        #expect(await asked.texts == ["一二三"])
        let byID = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })
        #expect(byID[passages[0].id]?.changed?.text == "改")
        #expect(byID[passages[0].id]?.record.outcome == .changed)
        #expect(byID[passages[1].id]?.record.reason == "confident")
        #expect(byID[passages[2].id]?.record.reason == "rejected")
        #expect(byID[passages[3].id]?.record.reason == "noLearnableText")
        #expect(results.count == 4)
    }

    /// A passage mixing the learning language with another is read again.
    @Test func aMixedPassageIsReread() async {
        let asked = Asked()
        _ = await run([passage("今天 weather 很好")]) { p in await asked.add(p.text); return nil }
        #expect(await asked.texts == ["今天 weather 很好"])
    }

    @Test func aFailedReadKeepsTheFirstTextAndOthersStillRun() async {
        struct Boom: Error {}
        let passages = [passage("一二三"), passage("四五六")]
        let results = await run(passages) { p in
            if p.text == "一二三" { throw Boom() }
            return .init(text: "改", confidence: 1)
        }
        let byID = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })
        #expect(byID[passages[0].id]?.changed == nil && byID[passages[0].id]?.record.outcome == .unchanged)
        #expect(byID[passages[1].id]?.changed?.text == "改")
    }

    /// At most 4 reads at a time.
    @Test func atMostFourReadsRunAtOnce() async {
        let gauge = BoundedConcurrencyTests.Gauge()
        let passages = (0..<10).map { passage("一二三\($0)") }
        let results = await run(passages) { _ in await gauge.work(); return nil }
        #expect(gauge.peak == 4 && results.count == 10)
    }

    /// Numbers only, and each guard's refusal is told apart from an unchanged read.
    @Test func recordsOutcomesAndCountsWithoutText() {
        let first = passage("蜜雪冰城 | 汪氏皮影", confidence: 0.3)
        let leaked = reread.result(for: first, reading: .init(text: "汪氏皮影 室雪冰城 WANG'S SHADOW", confidence: 0.5))
        #expect(leaked.record.outcome == .keptFirst && leaked.changed == nil)
        #expect(leaked.record.confidenceBefore == 0.3 && leaked.record.confidenceAfter == 0.5)
        #expect(leaked.record.charactersBefore == 9 && leaked.record.charactersAfter == 20)
        let same = reread.result(for: first, reading: .init(text: "蜜雪冰城 | 汪氏皮影", confidence: 0.5))
        #expect(same.record.outcome == .unchanged)
        let json = String(decoding: (try? JSONEncoder().encode(leaked.record)) ?? Data(), as: UTF8.self)
        #expect(!json.contains("蜜") && !json.contains("WANG"))
    }
}

private actor Asked {
    var texts: [String] = []
    func add(_ text: String) { texts.append(text) }
}
