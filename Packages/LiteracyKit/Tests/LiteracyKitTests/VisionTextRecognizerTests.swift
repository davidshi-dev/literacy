import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

struct VisionTextRecognizerTests {
    let recognizer = VisionTextRecognizer(language: SimplifiedChinese(dictionary: FakeDictionary(words: [])),
                                          native: Locale.Language(identifier: "en"))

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

    /// 008-recognition-quality FR-003: a logo glyph comes back rejected; the text around it is kept.
    @Test func rejectsALogoGlyphAndKeepsTheText() async throws {
        let image = TextImage.render([
            ("今天天气很好，我们去公园散步吧", CGPoint(x: 40, y: 100)),
            ("限时抢购 全场五折", CGPoint(x: 40, y: 220)),
            ("商品详情", CGPoint(x: 40, y: 340)),
        ], logos: [("淘", CGRect(x: 80, y: 700, width: 300, height: 300))])
        let passages = try await recognizer.passages(in: image)

        let logo = try #require(passages.first { $0.text.contains("淘") })
        #expect(logo.rejection == .pictureLike)
        #expect(logo.relativeHeight > 2.5)
        let text = passages.filter { !$0.text.contains("淘") }
        #expect(text.count == 3)
        #expect(text.allSatisfy { $0.isKept && $0.confidence > 0 })
    }

    /// 008-recognition-quality FR-023–FR-025: a re-read never moves a passage and keeps Chinese text readable.
    @Test func rereadKeepsEveryBoxAndReadsTheTextFromItsCrop() async throws {
        let image = TextImage.render([
            ("今天天气很好，我们去公园散步吧", CGPoint(x: 40, y: 100)),
            ("限时抢购 全场五折", CGPoint(x: 40, y: 220)),
        ])
        let first = try await recognizer.passages(in: image)
        let second = await recognizer.rereading(first, in: image)

        #expect(second.map(\.id) == first.map(\.id))
        #expect(second.map(\.boundingBox) == first.map(\.boundingBox))
        #expect(second.map(\.relativeHeight) == first.map(\.relativeHeight))
        #expect(second.allSatisfy { Han.contains($0.text) })
    }

    @Test func aRecognizerWithoutARereadReportsNothing() async throws {
        struct First: TextRecognizing {
            func passages(in image: CGImage) async throws -> [Passage] { [] }
        }
        let passage = Passage(text: "你好", boundingBox: .init(x: 0, y: 0, width: 0.1, height: 0.1))
        var results: [RereadResult] = []
        await First().reread([passage], in: TextImage.render([])) { results.append($0) }
        #expect(results.isEmpty)
    }

    @Test func returnsNothingForBlankImage() async throws {
        let passages = try await recognizer.passages(in: TextImage.render([]))
        #expect(passages.isEmpty)
    }

    /// SC-004: the recognizer works for a learning language other than Chinese.
    @Test func recognizesAStandInLearningLanguage() async throws {
        let recognizer = VisionTextRecognizer(language: StandInLanguage(), native: Locale.Language(identifier: "fr"))
        let image = TextImage.render([
            ("你好", CGPoint(x: 80, y: 200)),
            ("GOOD MORNING", CGPoint(x: 80, y: 600)),
        ])
        let passages = try await recognizer.passages(in: image)
        #expect(passages.map(\.text) == ["GOOD MORNING"])
    }

    @Test func addsTheNativeLanguageOnlyWhenVisionSupportsIt() {
        let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: []))
        let english = VisionTextRecognizer(language: chinese, native: Locale.Language(identifier: "en"))
        #expect(english.recognitionLanguages.map(\.minimalIdentifier) == ["zh", "en"])
        let unknown = VisionTextRecognizer(language: chinese, native: Locale.Language(identifier: "xx"))
        #expect(unknown.recognitionLanguages.map(\.minimalIdentifier) == ["zh"])
    }
}

/// A second learning language for tests: upper-case Latin words, no dictionary.
struct StandInLanguage: LearningLanguage {
    let id = "en-x-test"
    let locale = Locale.Language(identifier: "en")
    let speechLanguage = "en-US"
    let displayName = "Stand-in"
    let recognitionLanguages = [Locale.Language(identifier: "en-US")]
    let definitionLanguage = Locale.Language(identifier: "en")
    let dictionaryAttribution = ""
    let searchPrompt = "Word"
    let sampleText = "HELLO"
    let minimumRecognitionConfidence: Float = 0.3
    let segmenter: any WordSegmenting = Segmenter(dictionary: FakeDictionary(words: []))
    func containsLearnableText(_ text: String) -> Bool { text.contains { $0.isUppercase } }
    func isLearnable(_ word: WordToken) -> Bool { true }
    func matches(query: String, text: String, readings: [Reading]) -> Bool { text.contains(query) }
    func gloss(for text: String, native: Locale.Language) -> String? { nil }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func sentenceReading(of text: String, words: [WordToken]) -> String? { nil }
}
