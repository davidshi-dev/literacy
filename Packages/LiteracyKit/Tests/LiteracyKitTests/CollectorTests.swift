import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LiteracyKit

struct CollectorTests {
    let image = TextImage.render([], size: CGSize(width: 1000, height: 2000))
    let segmenter = Segmenter(dictionary: FakeDictionary(words: ["天气", "很", "好"]))

    @Test func makesOneOccasionPerPassageWithItsWordsAndCrop() throws {
        let first = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let second = Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.1, height: 0.025))
        let date = Date(timeIntervalSince1970: 5)

        let occasions = Collector.occasions(for: [first, second], in: image, segmenter: segmenter, at: date)

        #expect(occasions.map(\.id) == [first.id, second.id])
        #expect(occasions.map(\.text) == ["天气很好", "好"])
        #expect(occasions[0].words.map(\.text) == ["天气", "很", "好"])
        #expect(occasions[0].pinyin == "p-天气 p-很 p-好")
        #expect(occasions.allSatisfy { $0.origin == .screenshot && $0.capturedAt == date })
        let crop = try #require(occasions[0].cropJPEG)
        let source = try #require(CGImageSourceCreateWithData(crop as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == 200 + 2 * Crop.padding)
    }

    @Test func passageThatCannotBeCroppedKeepsItsWords() throws {
        let outside = Passage(text: "天气", boundingBox: CGRect(x: 2, y: 2, width: 0.1, height: 0.1))
        let occasions = Collector.occasions(for: [outside], in: image, segmenter: segmenter)
        #expect(occasions.first?.cropJPEG == nil)
        #expect(occasions.first?.words.map(\.text) == ["天气"])
    }

    @Test func runsOffTheMainActor() async throws {
        let passage = Passage(text: "天气", boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.02))
        let (image, segmenter) = (image, segmenter)
        let occasions = await Task.detached {
            Collector.occasions(for: [passage], in: image, segmenter: segmenter, at: .now)
        }.value
        #expect(occasions.count == 1)
    }
}
