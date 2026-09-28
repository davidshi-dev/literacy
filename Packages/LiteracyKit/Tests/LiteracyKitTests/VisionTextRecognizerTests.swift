import CoreGraphics
import Testing
@testable import LiteracyKit

struct VisionTextRecognizerTests {
    let recognizer = VisionTextRecognizer()

    @Test func recognizesChineseLinesTopToBottomWithBoxes() async throws {
        let image = TextImage.render([
            ("我想喝咖啡", CGPoint(x: 80, y: 1000)),
            ("今天天气很好", CGPoint(x: 80, y: 200)),
        ])
        let passages = try await recognizer.passages(in: image)

        #expect(passages.map(\.text) == ["今天天气很好", "我想喝咖啡"])
        let top = try #require(passages.first).boundingBox
        #expect(top.minY > 0.1 && top.maxY < 0.25)       // drawn at y≈200–250 of 1400
        #expect(passages.allSatisfy { $0.translation == nil })
    }

    @Test func dropsLinesWithoutChinese() async throws {
        let image = TextImage.render([
            ("Hello world 2026", CGPoint(x: 80, y: 200)),
            ("你好", CGPoint(x: 80, y: 600)),
        ])
        let passages = try await recognizer.passages(in: image)
        #expect(passages.map(\.text) == ["你好"])
    }

    @Test func returnsNothingForBlankImage() async throws {
        let passages = try await recognizer.passages(in: TextImage.render([]))
        #expect(passages.isEmpty)
    }
}
