import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// 001: capturing the same screen again adds no words, even when the first capture's read correction is
/// still being stored as the second capture collects (#164).
@MainActor
struct SameScreenTwiceTests {
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很", "好"]))
    let image = TextImage.render([], size: CGSize(width: 1000, height: 2000))
    let weather = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))

    func capture(_ store: VocabularyStore, delay: Duration, hang: Bool = false) -> CaptureSession {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [weather], corrected: "天气好", delay: delay, hang: hang),
                                       translator: FakeTranslator(status: .installed))
        return CaptureSession(image: image, origin: .screenshot, pipeline: pipeline, language: chinese, native: "en", store: store,
                              telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test", writer: TelemetryWriter(store: TelemetryStore(folder: FileManager.default.temporaryDirectory
                                                              .appending(path: "SameScreenTwiceTests-\(UUID().uuidString)")))))
    }

    /// The second capture starts as soon as the first's read finishes, before its collection and correction are
    /// stored, for several offsets between the two.
    @Test(.timeLimit(.minutes(1))) func aSecondCaptureStartedDuringTheFirstAddsNothing() async throws {
        for round in 0..<60 {
            let store = try VocabularyStore.inMemory()
            let first = capture(store, delay: .milliseconds(round % 3))
            let second = capture(store, delay: .milliseconds(round % 5))
            async let a: Void = first.run(mode: "overlay", startup: .zero)
            try await Task.sleep(for: .milliseconds(round % 7))
            async let b: Void = second.run(mode: "overlay", startup: .zero)
            _ = await (a, b)
            await first.collection()
            await second.collection()
            let words = Set(try await store.listItems(in: chinese, native: "en").map(\.text))
            #expect(words == ["天气", "好"], "round \(round): \(words.sorted())")
            #expect(try store.occasionCount() == 1, "round \(round)")
        }
    }

    /// The first capture is closed before its re-read answers, so it stored the first read. The second capture's
    /// correction then replaces those words in place: still one sighting, none of the first read's words left over.
    @Test(.timeLimit(.minutes(1))) func aFirstCaptureClosedBeforeItsRereadLeavesNoStaleWords() async throws {
        let store = try VocabularyStore.inMemory()
        let first = capture(store, delay: .zero, hang: true)
        let run = Task { await first.run(mode: "overlay", startup: .zero) }
        await first.collection()
        run.cancel()
        let second = capture(store, delay: .zero)
        await second.run(mode: "overlay", startup: .zero)
        await second.collection()
        #expect(Set(try await store.listItems(in: chinese, native: "en").map(\.text)) == ["天气", "好"])
        #expect(try store.occasionCount() == 1)
    }

    /// A correction on the main context right after the worker's save sees the saved sighting and removes the word.
    @Test(.timeLimit(.minutes(1))) func aMainContextCorrectionSeesTheJustSavedOccasion() async throws {
        for round in 0..<200 {
            let store = try VocabularyStore.inMemory()
            let occasion = Words.occasion([Words.weather, Words.today], text: "今天天气")
            try await store.collect([occasion], language: Words.chinese, native: "en")
            try store.correct(occasion: occasion.id, removing: ["今天"], adding: [], language: Words.chinese.id, native: "en")
            #expect(try store.entry(for: "今天", language: Words.chinese.id, native: "en") == nil, "round \(round)")
            try await store.collect([Words.occasion([Words.coffee], text: "咖啡")], language: Words.chinese, native: "en")
            try store.removeOccasion(occasion.id)
            #expect(try store.count() == 1, "round \(round)")
        }
    }
}
