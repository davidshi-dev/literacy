import CoreGraphics
import Testing
@testable import LiteracyKit

/// 008-recognition-quality FR-023–FR-025 on made-up passages and readings.
struct PassageRereadTests {
    let reread = PassageReread(language: SimplifiedChinese(dictionary: FakeDictionary(words: [])))
    let box = CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.03)

    func passage(_ text: String, confidence: Float = 0.5, rejection: PassageRejection? = nil) -> Passage {
        Passage(text: text, boundingBox: box, confidence: confidence, relativeHeight: 1.4, rejection: rejection)
    }

    @Test func takesTheRereadWhenItHasChineseAndIsAsConfident() {
        let result = reread.choose(passage("鹤蜜雪冰城！三氏杰装"), reading: .init(text: "汪氏皮影", confidence: 0.5))
        #expect(result.text == "汪氏皮影")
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

    @Test func rereadsOnlyKeptPassagesThatAreNotFullyConfident() async {
        let passages = [
            passage("一二三", confidence: 0.5),
            passage("四五六", confidence: 1),
            passage("七八九", confidence: 0.5, rejection: .pictureLike),
        ]
        let asked = Asked()
        let out = await reread.apply(to: passages) { p in
            await asked.add(p.text)
            return .init(text: "改", confidence: 1)
        }
        #expect(await asked.texts == ["一二三"])
        #expect(out.passages.map(\.text) == ["改", "四五六", "七八九"])
        #expect(out.attempted == 1 && out.changed == 1)
    }

    @Test func aFailedReadKeepsTheFirstTextAndOthersStillRun() async {
        struct Boom: Error {}
        let passages = [passage("一二三"), passage("四五六")]
        let out = await reread.apply(to: passages) { p in
            if p.text == "一二三" { throw Boom() }
            return .init(text: "改", confidence: 1)
        }
        #expect(out.passages.map(\.text) == ["一二三", "改"])
        #expect(out.attempted == 2 && out.changed == 1)
    }
}

private actor Asked {
    var texts: [String] = []
    func add(_ text: String) { texts.append(text) }
}
