import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// 008-recognition-quality FR-031, FR-034 on made-up boxes (research R11): body lines 0.02 tall, 0.026 apart.
struct ParagraphJoinerTests {
    let joiner = ParagraphJoiner(separator: "")

    func line(_ text: String, row: Int, x: Double = 0.05, width: Double = 0.6, height: Double = 0.02, top: Double = 0.1,
              pitch: Double = 0.026, confidence: Float = 1, rejection: PassageRejection? = nil) -> Passage {
        Passage(text: text, boundingBox: CGRect(x: x, y: top + Double(row) * pitch, width: width, height: height),
                confidence: confidence, relativeHeight: 1, rejection: rejection)
    }

    @Test func joinsTheLinesOfOneParagraphInReadingOrder() {
        let lines = [line("今天天气很好，", row: 0, confidence: 1), line("我们去公园", row: 1, confidence: 0.5),
                     line("散步吧。", row: 2, width: 0.2, confidence: 1)]
        let result = joiner.join(lines)
        #expect(result.count == 1)
        #expect(result[0].text == "今天天气很好，我们去公园散步吧。")
        #expect(result[0].boundingBox == lines[0].boundingBox.union(lines[1].boundingBox).union(lines[2].boundingBox))
        #expect(result[0].confidence == 0.5)
        #expect(result[0].id == lines[0].id)
    }

    @Test func usesTheSeparatorOfTheLanguage() {
        let spaced = ParagraphJoiner(separator: " ").join([line("Hello there", row: 0), line("my friend", row: 1)])
        #expect(spaced.map(\.text) == ["Hello there my friend"])
    }

    @Test func keepsTheTallestLinesRelativeHeight() {
        var tall = line("标题一", row: 0, height: 0.022)
        tall = Passage(id: tall.id, text: tall.text, boundingBox: tall.boundingBox, relativeHeight: 1.1)
        let result = joiner.join([tall, line("正文", row: 1, height: 0.02)])
        #expect(result.count == 1)
        #expect(result[0].relativeHeight == 1.1)
    }

    @Test func keepsTwoColumnsApartWithoutInterleavingTheirLines() {
        let left = [line("左一", row: 0, x: 0.05, width: 0.4), line("左二", row: 1, x: 0.05, width: 0.4)]
        let right = [line("右一", row: 0, x: 0.55, width: 0.4), line("右二", row: 1, x: 0.55, width: 0.4)]
        let result = joiner.join([left[0], right[0], left[1], right[1]])
        #expect(result.map(\.text) == ["左一左二", "右一右二"])
    }

    @Test func doesNotJoinAHeadingToTheBodyBelowIt() {
        let heading = line("商品详情", row: 0, height: 0.04)
        let body = line("全场五折", row: 3, height: 0.02)
        #expect(joiner.join([heading, body]).count == 2)
    }

    @Test func doesNotJoinLinesOfDifferentHeight() {
        #expect(joiner.join([line("大字", row: 0, height: 0.03), line("小字", row: 1, height: 0.015)]).count == 2)
    }

    @Test func doesNotJoinAcrossAGapLargerThanALine() {
        // A line of another language sat between these two and is not a passage.
        #expect(joiner.join([line("第一段", row: 0), line("第二段", row: 2, pitch: 0.03)]).count == 2)
    }

    @Test func doesNotJoinCentredLines() {
        let result = joiner.join([line("欢迎", row: 0, x: 0.3, width: 0.2), line("光临本店", row: 1, x: 0.1, width: 0.6)])
        #expect(result.count == 2)
    }

    @Test func joinsLinesThatShareARightEdge() {
        let result = joiner.join([line("مرحبا", row: 0, x: 0.3, width: 0.35), line("بكم", row: 1, x: 0.4, width: 0.25)])
        #expect(result.count == 1)
    }

    /// The owner's report E02DB4BF: paragraphs have no gap or indent between them; each one's last line is a sentence
    /// end that stops short of the right margin.
    @Test func aShortLineThatEndsASentenceEndsTheParagraph() {
        let result = joiner.join([
            line("各位来宾，各位亲友，大家好：", row: 0, width: 0.5),
            line("首先，我代表我全家，衷心感谢大家", row: 1, width: 0.9),
            line("婚礼现场，和我们一起见证婚礼。", row: 2, width: 0.45),
            line("回首往事，刚来新西兰时，由于语言", row: 3, width: 0.9),
            line("地爬着转圈子。", row: 4, width: 0.3),
        ])
        #expect(result.map(\.text) == ["各位来宾，各位亲友，大家好：", "首先，我代表我全家，衷心感谢大家婚礼现场，和我们一起见证婚礼。",
                                       "回首往事，刚来新西兰时，由于语言地爬着转圈子。"])
    }

    /// A line that stops short because the next one starts with a long word is still the same paragraph.
    @Test func aShortLineWithoutASentenceEndKeepsTheParagraphGoing() {
        let result = joiner.join([line("自己的大学同学，今天跟", row: 0, width: 0.6), line("Jasmine携手站在殿堂上，", row: 1, width: 0.9),
                                  line("我们很高兴。", row: 2, width: 0.3)])
        #expect(result.count == 1)
    }

    @Test func aSentenceEndNearTheMarginDoesNotEndTheParagraph() {
        let result = joiner.join([line("在今后生活，工作中，共创美好的新生活。", row: 0, width: 0.9),
                                  line("也再次感谢各位亲朋好友的光临。", row: 1, width: 0.5)])
        #expect(result.count == 1)
    }

    @Test func aClosingQuoteAfterTheSentenceEndStillEndsIt() {
        let result = joiner.join([line("他说：“我们走吧。”", row: 0, width: 0.3), line("第二段的第一行文字比较长", row: 1, width: 0.9),
                                  line("占满一整行文字的宽度了", row: 2, width: 0.9)])
        #expect(result.count == 2)
    }

    @Test func neverJoinsARejectedPassage() {
        let logo = line("淘", row: 1, rejection: .pictureLike)
        let result = joiner.join([line("今天", row: 0), logo, line("明天", row: 2)])
        #expect(result.map(\.text) == ["今天", "淘", "明天"])
        #expect(result[1].rejection == .pictureLike)
    }

    @Test func returnsPassagesInScreenOrder() {
        let result = joiner.join([line("下面", row: 20), line("上面一", row: 0), line("上面二", row: 1)])
        #expect(result.map(\.text) == ["上面一上面二", "下面"])
    }

    @Test func twoHundredLinesJoinInUnderFiftyMilliseconds() {
        let lines = (0..<200).map { line("第\($0)行的文字", row: $0 % 10, x: 0.05 + Double($0 / 10) * 0.0001, top: Double($0 / 10) * 0.28) }
        let start = ContinuousClock.now
        _ = joiner.join(lines)
        #expect(ContinuousClock.now - start < .milliseconds(50))
    }
}
