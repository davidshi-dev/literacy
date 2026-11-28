import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LiteracyKit

struct CollectorTests {
    let image = TextImage.render([], size: CGSize(width: 1000, height: 2000))
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很", "好"]))

    @Test func makesOneOccasionPerPassageWithItsWordsAndCrop() async throws {
        let first = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let second = Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.1, height: 0.025))
        let date = Date(timeIntervalSince1970: 5)

        let occasions = await Collector.collect([first, second], in: image, language: chinese, at: date).flatMap(\.occasions)

        #expect(occasions.map(\.id) == [first.id, second.id])
        #expect(occasions.map(\.text) == ["天气很好", "好"])
        #expect(occasions[0].words.map(\.text) == ["天气", "很", "好"])
        #expect(occasions[0].reading == "p-天气 p-很 p-好")
        #expect(occasions.allSatisfy { $0.origin == .screenshot && $0.capturedAt == date })
        let crop = try #require(occasions[0].cropJPEG)
        let source = try #require(CGImageSourceCreateWithData(crop as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == 200 + 2 * Crop.padding)
    }

    /// 008 Story 2: a capture's sightings keep their passage's numbers; a typed one has none.
    @Test func aCapturesSightingsKeepTheirPassagesNumbers() async throws {
        let paragraph = Passage(text: "天气很好。好！", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.4, height: 0.1), confidence: 0.4)
        let occasions = await Collector.collect([paragraph], in: image, language: chinese).flatMap(\.occasions)
        #expect(occasions.count == 2 && occasions.allSatisfy { $0.numbers == PassageRecord(paragraph) })
        #expect(Collector.occasion(inserting: "好", typed: "good", language: chinese).numbers == nil)
    }

    @Test func occasionsCarryTheGivenOrigin() async {
        let passage = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let occasions = await Collector.collect([passage], in: image, language: chinese, origin: .viewing).flatMap(\.occasions)
        #expect(occasions.allSatisfy { $0.origin == .viewing })
    }

    /// A photographed page keeps passage text, reading and crop, and its sightings show as Viewing.
    @Test func aPhotographedPageKeepsTextReadingAndCropAsViewing() async throws {
        let passage = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let occasion = try #require(await Collector.collect([passage], in: image, language: chinese, origin: .viewing)
            .flatMap(\.occasions).first)
        #expect(occasion.text == "天气很好" && occasion.reading == "p-天气 p-很 p-好")
        #expect(occasion.cropJPEG != nil)
        #expect(occasion.origin.title == "Viewing")
    }

    /// A paragraph is one sighting per sentence, each holding its sentence, its words and
    /// reading, and the paragraph's crop; a one-sentence passage keeps its own id.
    @Test func makesOneOccasionPerSentenceSharingTheParagraphCrop() async throws {
        let paragraph = Passage(text: "天气很好。好！天气好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.4, height: 0.1))
        let single = Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.1, height: 0.025))

        let collected = await Collector.collect([paragraph, single], in: image, language: chinese)

        #expect(collected.map(\.passage) == [paragraph.id, single.id])
        let sentences = collected[0].occasions
        #expect(sentences.map(\.text) == ["天气很好。", "好！", "天气好"])
        #expect(Set(sentences.map(\.id)).count == 3)
        #expect(sentences[0].words.map(\.text) == ["天气", "很", "好"])
        #expect(sentences[0].reading == "p-天气 p-很 p-好。")
        let crop = try #require(sentences[0].cropJPEG)
        #expect(sentences.allSatisfy { $0.cropJPEG == crop })
        #expect(collected[0].cropJPEG == crop)
        #expect(collected[0].words.map(\.text) == ["天气", "很", "好", "好", "天气", "好"])
        #expect(collected[1].occasions.map(\.id) == [single.id])
    }

    @Test func passageThatCannotBeCroppedKeepsItsWords() async throws {
        let outside = Passage(text: "天气", boundingBox: CGRect(x: 2, y: 2, width: 0.1, height: 0.1))
        let occasions = await Collector.collect([outside], in: image, language: chinese).flatMap(\.occasions)
        #expect(occasions.first?.cropJPEG == nil)
        #expect(occasions.first?.words.map(\.text) == ["天气"])
    }

    @Test func languageWithoutSentenceReadingsLeavesItNil() async {
        let passage = Passage(text: "HELLO", boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.02))
        #expect(await Collector.collect([passage], in: image, language: StandInLanguage()).flatMap(\.occasions).first?.reading == nil)
    }

    @Test func runsOffTheMainActor() async throws {
        let passage = Passage(text: "天气", boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.02))
        let (image, chinese) = (image, chinese)
        let occasions = await Task.detached {
            await Collector.collect([passage], in: image, language: chinese, at: .now).flatMap(\.occasions)
        }.value
        #expect(occasions.count == 1)
    }

    /// Many passages still come back one occasion each, in screen order.
    @Test func manyPassagesKeepTheirOrder() async {
        let passages = (0..<11).map { Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.05 * Double($0), width: 0.1, height: 0.02)) }
        let occasions = await Collector.collect(passages, in: image, language: chinese).flatMap(\.occasions)
        #expect(occasions.map(\.id) == passages.map(\.id))
        #expect(occasions.allSatisfy { $0.cropJPEG != nil })
        #expect(Collector.maxConcurrent == 4)
    }
}

struct KeyboardCollectorTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["火车", "站", "在", "哪里"]))

    @Test func oneOccasionWithTheInsertedTextItsWordsAndTheTypedText() {
        let date = Date(timeIntervalSince1970: 7)
        let occasion = Collector.occasion(inserting: "火车站在哪里", typed: "where is the train station",
                                          language: chinese, at: date)
        #expect(occasion.text == "火车站在哪里")
        #expect(occasion.translation == "where is the train station")
        #expect(occasion.words.map(\.text) == ["火车", "站", "在", "哪里"])
        #expect(occasion.reading == "p-火车 p-站 p-在 p-哪里")
        #expect(occasion.origin == .keyboard)
        #expect(occasion.cropJPEG == nil)
        #expect(occasion.capturedAt == date)
    }
}
