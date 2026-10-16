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

    /// A banner touching the first line below it would join it, and the joined passage's centre would lie outside the strip.
    /// The strip is dropped before lines are joined, so the banner is gone and the line below stays whole.
    @Test func aBannerInTheStripIsNotJoinedToTheLineBelow() async throws {
        let image = TextImage.render([
            ("检测到轻点背面", CGPoint(x: 40, y: 60)),
            ("今天天气很好，我们一起去公园", CGPoint(x: 40, y: 112)),
        ])
        let strip = StatusBarStrip(imageSize: CGSize(width: image.width, height: image.height))
        let (found, dropped) = try await recognizer.passages(in: image, ignoringStatusBar: true)
        let all = try await recognizer.passages(in: image)
        #expect(all.count == 1 && all[0].text.hasPrefix("检测到"), "setup: without the strip the two lines join (\(all.map(\.text)))")
        #expect(!strip.contains(all[0].boundingBox), "setup: the joined passage's centre is outside the strip")
        #expect(found.map(\.text) == ["今天天气很好，我们一起去公园"])
        #expect(dropped == 1)
    }

    @Test func dropsLinesWithoutChinese() async throws {
        let image = TextImage.render([
            ("Hello world 2026", CGPoint(x: 80, y: 200)),
            ("你好", CGPoint(x: 80, y: 600)),
        ])
        let passages = try await recognizer.passages(in: image)
        #expect(passages.map(\.text) == ["你好"])
    }

    /// A logo glyph comes back rejected; the text around it is kept.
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

    /// The lines of a wrapped paragraph come back as one passage whose box
    /// covers them all; a paragraph far below, and a logo beside the text, stay apart.
    @Test func joinsAWrappedParagraphIntoOnePassage() async throws {
        let image = TextImage.render([
            ("今天天气很好，我们一起去公园", CGPoint(x: 40, y: 100)),
            ("散步吧，然后再去超市买一些", CGPoint(x: 40, y: 162)),
            ("水果和蔬菜回家做晚饭。", CGPoint(x: 40, y: 224)),
            ("限时抢购 全场五折", CGPoint(x: 40, y: 600)),
        ], logos: [("淘", CGRect(x: 600, y: 900, width: 300, height: 300))])
        let passages = try await recognizer.passages(in: image)

        let paragraph = try #require(passages.first { $0.text.contains("公园") })
        #expect(paragraph.text.contains("散步吧") && paragraph.text.contains("晚饭"))
        #expect(!paragraph.text.contains(" ") && !paragraph.text.contains("限时"))
        #expect(paragraph.boundingBox.height > 0.1 && paragraph.boundingBox.maxY < 0.25)   // y≈100–272 of 1400
        #expect(passages.filter { $0.isKept }.count == 2)
        #expect(passages.contains { $0.text.contains("淘") && $0.rejection == .pictureLike })
    }

    /// A paragraph is re-read from its whole box and keeps its box; reading it with the
    /// language's separator does not make an unchanged paragraph look changed.
    @Test func rereadOfAJoinedParagraphKeepsItsBoxAndReadsTheSameText() async throws {
        let image = TextImage.render([
            ("今天天气很好，我们一起去公园", CGPoint(x: 40, y: 100)),
            ("散步吧，然后再去超市买一些", CGPoint(x: 40, y: 162)),
        ])
        let first = try #require(try await recognizer.passages(in: image).first)
        let second = try #require(await recognizer.rereading([first], in: image).first)
        #expect(second.boundingBox == first.boundingBox)
        #expect(!second.text.contains(" "))
    }

    @Test func keepsTwoColumnsAsTwoPassages() async throws {
        let image = TextImage.render([
            ("今天天气很好", CGPoint(x: 40, y: 100)), ("我们去公园散步", CGPoint(x: 40, y: 162)),
            ("限时抢购全场", CGPoint(x: 540, y: 100)), ("商品详情页面", CGPoint(x: 540, y: 162)),
        ])
        let passages = try await recognizer.passages(in: image)
        #expect(passages.count == 2)
        #expect(passages.contains { $0.text.contains("公园") && !$0.text.contains("限时") })
    }

    /// A re-read never moves a passage and keeps Chinese text readable.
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

    /// The recognizer works for a learning language other than Chinese.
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
