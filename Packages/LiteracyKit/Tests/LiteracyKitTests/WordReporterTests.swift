import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LiteracyKit

/// A word report fixes To Learn at once and is saved as a report.
@MainActor
struct WordReporterTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["今天", "天气", "咖啡", "很", "好", "一个", "一", "个"]))
    let store: VocabularyStore
    let feedback = FeedbackStore(folder: FileManager.default.temporaryDirectory.appending(path: "reports-\(UUID().uuidString)"))
    var reporter: WordReporter { WordReporter(store: store, feedback: feedback, language: chinese, native: "en") }
    let pixels = TextImage.render([("好", CGPoint(x: 10, y: 10))], size: CGSize(width: 100, height: 100))

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    /// Collects `text` as one screen sighting, split as the segmenter does or as `words`; returns its id.
    func sighting(_ text: String, words split: [String]? = nil) async throws -> UUID {
        let id = UUID()
        let words = split.map(chinese.segmenter.tokens) ?? chinese.segmenter.words(in: text)
        try await store.collect([NewOccasion(id: id, text: text, reading: nil, cropJPEG: nil, origin: .screenshot,
                                       capturedAt: .now, words: words)], language: chinese, native: "en")
        return id
    }

    func report(_ mistake: WordReport.Mistake, _ passage: String, split: [String]? = nil, correctedText: String? = nil,
                correctedSplit: [String]? = nil, words: [String]? = nil, source: WordReport.Source = .toLearn) -> WordReport {
        let split = split ?? chinese.segmenter.words(in: passage).map(\.text)
        return WordReport(mistake: mistake, words: words ?? [split.first ?? passage], passageText: passage,
                   split: split, correctedText: correctedText,
                   correctedSplit: correctedSplit, languagePairID: "zh-Hans>en", source: source)
    }

    func saved() throws -> FeedbackReport { try #require(try feedback.all().first) }

    @Test func notTextRemovesTheSightingAndSavesTheReportWithItsImage() async throws {
        let id = try await sighting("咖啡")
        try await reporter.file(report(.notText, "咖啡"), occasion: id, image: .pixels(pixels), appVersion: "t", telemetry: nil)

        #expect(try store.entry(for: "咖啡", language: chinese.id) == nil)
        let r = try saved()
        #expect(r.kind == .word && r.word?.mistake == .notText)
        #expect(feedback.attachment(for: r) != nil)
        #expect(!r.description.isEmpty)
    }

    /// A word report from a capture carries the whole capture.
    @Test func aWordReportFromACaptureAlsoCarriesTheTranslatedViewAndPassages() async throws {
        let id = try await sighting("咖啡")
        let passage = CapturedPassage(text: "咖啡", translation: "coffee", rejection: nil, words: nil)
        try await reporter.file(report(.notText, "咖啡"), occasion: id, image: .pixels(pixels), appVersion: "t", telemetry: nil,
                          passages: [passage], translatedView: .pixels(pixels))

        let r = try saved()
        #expect(r.passages == [passage] && r.hasTranslatedView && r.hasAttachment)
        #expect(feedback.translatedView(for: r) == Crop.png(pixels))
    }

    @Test func misreadReplacesTheTextAndItsWords() async throws {
        let id = try await sighting("今天咖啡")
        try await reporter.file(report(.misread, "今天咖啡", correctedText: "今天天气"), occasion: id, image: nil,
                          appVersion: "t", telemetry: nil)

        #expect(try store.entry(for: "咖啡", language: chinese.id) == nil)
        #expect(try store.entry(for: "天气", language: chinese.id)?.occasions.first?.text == "今天天气")
        #expect(try saved().word?.correctedText == "今天天气")
    }

    @Test func aCorrectionWithNoLearnableTextIsSavedAsNotText() async throws {
        let id = try await sighting("咖啡")
        try await reporter.file(report(.misread, "咖啡", correctedText: "OK"), occasion: id, image: nil, appVersion: "t", telemetry: nil)

        #expect(try store.entry(for: "咖啡", language: chinese.id) == nil)
        #expect(try saved().word?.mistake == .notText)
    }

    @Test func splitMovesSightingsToTheCorrectedWords() async throws {
        let id = try await sighting("一个", words: ["一个"])
        #expect(try store.entry(for: "一个", language: chinese.id)?.sightingCount == 1)
        try await reporter.file(report(.split, "一个", split: ["一个"], correctedSplit: ["一", "个"]), occasion: id, image: nil,
                          appVersion: "t", telemetry: nil)

        #expect(try store.entry(for: "一个", language: chinese.id) == nil)
        #expect(try store.entry(for: "一", language: chinese.id)?.sightingCount == 1)
        #expect(try store.entry(for: "个", language: chinese.id)?.sightingCount == 1)
    }

    @Test func aSplitThatChangesTheCharactersIsRefused() async throws {
        let id = try await sighting("一个", words: ["一个"])
        await #expect(throws: WordReporter.Error.splitChangesCharacters) {
            try await reporter.file(report(.split, "一个", split: ["一个"], correctedSplit: ["一", "天"]), occasion: id, image: nil,
                              appVersion: "t", telemetry: nil)
        }
        #expect(try store.entry(for: "一个", language: chinese.id)?.sightingCount == 1)
        #expect(try feedback.all().isEmpty)
    }

    @Test func meaningChangesNothingInToLearn() async throws {
        let id = try await sighting("天气很好")
        var meaning = report(.meaning, "天气很好")
        meaning.note = "tiānqì, not tiānqi"
        try await reporter.file(meaning, occasion: id, image: nil, appVersion: "t", telemetry: nil)

        #expect(try store.entry(for: "天气", language: chinese.id)?.sightingCount == 1)
        #expect(try saved().word?.note == "tiānqì, not tiānqi")
    }

    @Test func aKeyboardSightingAllowsOnlyMeaning() async throws {
        await #expect(throws: WordReporter.Error.needsScreenSighting) {
            try await reporter.file(report(.notText, "咖啡"), occasion: nil, image: nil, appVersion: "t", telemetry: nil)
        }
        try await reporter.file(report(.meaning, "咖啡"), occasion: nil, image: nil, appVersion: "t", telemetry: nil)
        #expect(try feedback.all().count == 1)
    }

    @Test func notTextWithTwoPickedWordsRemovesTheSightingFromEveryWordItGave() async throws {
        let id = try await sighting("今天咖啡很好")
        let other = try await sighting("咖啡")
        let picked = report(.notText, "今天咖啡很好", words: ["今天", "咖啡"])
        try await reporter.file(picked, occasion: id, image: nil, appVersion: "t", telemetry: nil)

        // 很 and 好 were not picked but lose the sighting too; 咖啡 keeps its other one.
        #expect(try store.entry(for: "今天", language: chinese.id) == nil)
        #expect(try store.entry(for: "很", language: chinese.id) == nil)
        #expect(try store.entry(for: "咖啡", language: chinese.id)?.occasions.map(\.id) == [other])
        let r = try saved()
        #expect(r.word?.words == ["今天", "咖啡"] && r.description == "Not text: 今天, 咖啡")
    }

    @Test func aReportWithNoPickedWordIsRefusedBeforeAnythingChanges() async throws {
        let id = try await sighting("咖啡")
        await #expect(throws: WordReporter.Error.noWordPicked) {
            try await reporter.file(report(.notText, "咖啡", words: []), occasion: id, image: nil, appVersion: "t", telemetry: nil)
        }
        #expect(try store.entry(for: "咖啡", language: chinese.id) != nil)
        #expect(try feedback.all().isEmpty)
    }

    @Test func aPracticeReportIsFiledFromPracticeWithItsCrop() async throws {
        let id = try await sighting("咖啡")
        try await reporter.file(report(.notText, "咖啡", source: .practice), occasion: id, image: .pixels(pixels), appVersion: "t", telemetry: nil)
        let r = try saved()
        #expect(r.screen == "Practice" && r.word?.source == .practice && feedback.attachment(for: r) != nil)
    }

    @Test func wordsRoundTripAndAnOldWordDecodesAsOne() throws {
        let new = report(.meaning, "今天咖啡", words: ["今天", "咖啡"])
        let data = try JSONEncoder().encode(new)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["words"] as? [String] == ["今天", "咖啡"] && json["word"] == nil)
        #expect(try JSONDecoder().decode(WordReport.self, from: data) == new)

        var old = json
        old["words"] = nil
        old["word"] = "咖啡"
        let decoded = try JSONDecoder().decode(WordReport.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(decoded.words == ["咖啡"])
    }
}
