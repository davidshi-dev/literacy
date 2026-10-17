import CoreGraphics
import Testing
@testable import LiteracyKit

/// The picture filter on made-up boxes (research R2): body lines 0.02 tall, logos 0.1.
struct PictureFilterTests {
    let filter = PictureFilter(minimumConfidence: 0.3)

    /// Five body-text lines down the left of the screen, 0.02 tall.
    let body = (0..<5).map { CGRect(x: 0.05, y: 0.1 + Double($0) * 0.05, width: 0.6, height: 0.02) }
    let logoBox = CGRect(x: 0.1, y: 0.6, width: 0.2, height: 0.1)

    func passage(_ text: String, _ box: CGRect, confidence: Float = 0.5) -> Passage {
        Passage(text: text, boundingBox: box, confidence: confidence)
    }

    @Test func setsRelativeHeightFromTheMedianLine() {
        let result = filter.apply(to: [passage("今天天气很好", body[0])], lines: body + [logoBox])
        #expect(abs(result[0].relativeHeight - 1) < 0.001)
        let logo = filter.apply(to: [passage("淘", logoBox)], lines: body + [logoBox])
        #expect(abs(logo[0].relativeHeight - 5) < 0.001)
    }

    @Test func rejectsBelowTheConfidenceThreshold() {
        let strict = PictureFilter(minimumConfidence: 0.5)
        let result = strict.apply(to: [passage("今天天气很好", body[0], confidence: 0.3)], lines: body)
        #expect(result[0].rejection == .lowConfidence)
    }

    @Test func rejectsAShortOversizedIsolatedGlyph() {
        let result = filter.apply(to: [passage("淘", logoBox), passage("淘文", logoBox)], lines: body + [logoBox])
        #expect(result.map(\.rejection) == [.pictureLike, .pictureLike])
    }

    @Test func keepsABigGlyphReadWithFullConfidence() {
        let result = filter.apply(to: [passage("淘", logoBox, confidence: 1)], lines: body + [logoBox])
        #expect(result[0].isKept)
    }

    @Test func keepsABigGlyphNextToOtherBigText() {
        let beside = CGRect(x: 0.35, y: 0.6, width: 0.5, height: 0.09)
        let result = filter.apply(to: [passage("淘", logoBox)], lines: body + [logoBox, beside])
        #expect(result[0].isKept)
    }

    @Test func aSmallLabelUnderTheIconDoesNotCountAsANeighbour() {
        let label = CGRect(x: 0.1, y: 0.71, width: 0.2, height: 0.02)
        let result = filter.apply(to: [passage("淘", logoBox)], lines: body + [logoBox, label])
        #expect(result[0].rejection == .pictureLike)
    }

    @Test func keepsLongPassagesAndOnesWithANeighbour() {
        let next = CGRect(x: 0.66, y: body[1].minY, width: 0.1, height: 0.02)
        let result = filter.apply(to: [passage("限时抢购", logoBox), passage("元", body[1])],
                                  lines: body + [logoBox, next])
        #expect(result.allSatisfy { $0.isKept })
    }

    @Test func ignoresWhitespaceWhenCountingCharacters() {
        let result = filter.apply(to: [passage(" 淘 文 ", logoBox)], lines: body + [logoBox])
        #expect(result[0].rejection == .pictureLike)
    }

    /// A clock-sized glyph at the very top of the screen, nothing near it (issue #3).
    let clockBox = CGRect(x: 0.45, y: 0.005, width: 0.05, height: 0.02)

    @Test func rejectsAnIsolatedShortLowConfidencePassageAnywhere() {
        let result = filter.apply(to: [passage("日", clockBox), passage("日", logoBox, confidence: 0.3)],
                                  lines: body + [clockBox, logoBox])
        #expect(result.map(\.rejection) == [.pictureLike, .pictureLike])
        #expect(result[0].relativeHeight < 2.5)
    }

    @Test func keepsAnIsolatedTwoCharacterLabelAtNormalSize() {
        let result = filter.apply(to: [passage("设置", clockBox), passage("Ri", clockBox, confidence: 0.3)],
                                  lines: body + [clockBox])
        #expect(result[0].isKept)
        #expect(result[1].isKept)
    }

    @Test func rejectsAnIsolatedMuchLargerTwoCharacterPassageAtLowConfidence() {
        let result = filter.apply(to: [passage("淘宝", logoBox, confidence: 0.3)], lines: body + [logoBox])
        #expect(result[0].rejection == .pictureLike)
    }

    @Test func keepsAnIsolatedShortPassageReadWithFullConfidence() {
        let result = filter.apply(to: [passage("日", clockBox, confidence: 1)], lines: body + [clockBox])
        #expect(result[0].isKept)
    }

    @Test func keepsAShortPassageNextToOtherText() {
        let beside = CGRect(x: 0.51, y: 0.005, width: 0.1, height: 0.02)
        let result = filter.apply(to: [passage("日", clockBox), passage("日历", clockBox)], lines: body + [clockBox, beside])
        #expect(result.allSatisfy { $0.isKept })
    }

    @Test func keepsAnIsolatedThreeCharacterPassage() {
        let result = filter.apply(to: [passage("今天好", clockBox)], lines: body + [clockBox])
        #expect(result[0].isKept)
    }

    @Test func keepsOrder() {
        let texts = ["今天", "淘", "天气"]
        let result = filter.apply(to: [passage(texts[0], body[0]), passage(texts[1], logoBox), passage(texts[2], body[1])],
                                  lines: body + [logoBox])
        #expect(result.map(\.text) == texts)
    }
}
