import CoreGraphics
import Testing
@testable import LiteracyKit

struct PassageOverlayLayoutTests {
    private func passage(_ text: String, x: CGFloat, y: CGFloat, h: CGFloat = 0.05) -> Passage {
        Passage(text: text, boundingBox: CGRect(x: x, y: y, width: 0.2, height: h))
    }

    @Test func readsTopToBottomThenLeftToRight() {
        let a = passage("a", x: 0.6, y: 0.10)
        let b = passage("b", x: 0.1, y: 0.11)   // same row as a, slightly lower
        let c = passage("c", x: 0.1, y: 0.40)
        let d = passage("d", x: 0.1, y: 0.05)
        let order = PassageOverlayLayout.readingOrder([c, a, d, b], box: \.boundingBox).map(\.text)
        #expect(order == ["d", "b", "a", "c"])
    }

    /// 008-recognition-quality FR-033: a paragraph's box is tall, so its translation gets as many lines as fit; a line
    /// keeps two.
    @Test func linesFollowTheBoxHeight() {
        #expect(PassageOverlayLayout.lineLimit(forHeight: 20, fontSize: 17) == 2)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 0, fontSize: 17) == 2)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 170, fontSize: 17) == 8)   // 170 ÷ (17 × 1.25)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 170, fontSize: 0) == 2)
    }

    @Test func emptyAndSingle() {
        #expect(PassageOverlayLayout.readingOrder([Passage](), box: \.boundingBox).isEmpty)
        #expect(PassageOverlayLayout.readingOrder([passage("a", x: 0, y: 0)], box: \.boundingBox).count == 1)
    }

    @Test func minimumScaleKeepsElevenPoints() {
        #expect(PassageOverlayLayout.minimumScale(forFontSize: 17) * 17 >= 11 - 1e-9)
        #expect(PassageOverlayLayout.minimumScale(forFontSize: 28) * 28 >= 11 - 1e-9)
        #expect(PassageOverlayLayout.minimumScale(forFontSize: 10) == 1)   // already below: never scale up
        #expect(PassageOverlayLayout.minimumScale(forFontSize: 0) == 1)
    }
}
