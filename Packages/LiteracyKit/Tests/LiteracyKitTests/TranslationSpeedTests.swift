import CoreGraphics
import Foundation
import os
import Testing
@testable import LiteracyKit

/// Records the passages the engine is asked for.
final class EngineLog: Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: [[String]]())
    var calls: [[String]] { lock.withLock { $0 } }
    func add(_ texts: [String]) { lock.withLock { $0.append(texts) } }
}

struct LoggingEngine: PassageTranslating {
    let log: EngineLog
    var warmed: EngineLog?
    func availability() async -> TranslationAvailability { .installed }
    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        log.add(passages.map(\.text))
        return AsyncThrowingStream { continuation in
            for p in passages { continuation.yield((p.id, "EN:" + p.text)) }
            continuation.finish()
        }
    }
    func warmUp() async { warmed?.add(["warm"]) }
}

/// FR-041–FR-044, FR-045: translations found without the engine (in the update after the first render), and the engine getting the rest in order.
struct TranslationSpeedTests {
    let image = TextImage.render([], size: CGSize(width: 10, height: 10))
    let stored = Passage(text: "存的", boundingBox: .zero)
    let word = Passage(text: "单词", boundingBox: .zero)
    let plain1 = Passage(text: "一句话", boundingBox: .zero)
    let plain2 = Passage(text: "另一句话", boundingBox: .zero)

    func local(_ log: EngineLog, warmed: EngineLog? = nil) -> LocalTranslations {
        LocalTranslations(engine: LoggingEngine(log: log, warmed: warmed),
                          stored: { texts in texts.contains("存的") ? ["存的": "stored"] : [:] },
                          gloss: { $0 == "单词" ? "word" : nil })
    }

    func run(_ translator: LocalTranslations, _ passages: [Passage]) async throws -> [CapturePipeline.Result] {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: passages), translator: translator)
        var states: [CapturePipeline.Result] = []
        for try await state in pipeline.updates(on: image) { states.append(state) }
        return states
    }

    func translations(_ result: CapturePipeline.Result) -> [String?] {
        guard case .ready(let passages, _) = result else { return [] }
        return passages.map(\.translation)
    }

    @Test func storedAndSingleWordAreInTheFirstReadyAndTheEngineGetsTheRestInOrder() async throws {
        let log = EngineLog()
        let states = try await run(local(log), [plain1, stored, word, plain2])
        #expect(translations(states[0]) == [nil, nil, nil, nil])   // FR-045: before the stored lookup
        #expect(translations(states[1]) == [nil, "stored", "word", nil])
        #expect(log.calls == [["一句话", "另一句话"]])
        #expect(translations(try #require(states.last)) == ["EN:一句话", "stored", "word", "EN:另一句话"])
    }

    @Test func engineIsNotCalledWhenEverythingIsLocal() async throws {
        let log = EngineLog()
        let states = try await run(local(log), [stored, word])
        #expect(log.calls.isEmpty)
        #expect(translations(states[1]) == ["stored", "word"])
    }

    @Test func passagesWithNeitherBehaveAsToday() async throws {
        let log = EngineLog()
        let states = try await run(local(log), [plain1, plain2])
        #expect(translations(states[0]) == [nil, nil])
        #expect(log.calls == [["一句话", "另一句话"]])
        #expect(translations(try #require(states.last)) == ["EN:一句话", "EN:另一句话"])
    }

    @Test func retranslateUsesTheSameLayer() async throws {
        let log = EngineLog()
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []), translator: local(log))
        var states: [CapturePipeline.Result] = []
        for try await state in pipeline.retranslate([plain1, stored]) { states.append(state) }
        #expect(translations(states[1]) == [nil, "stored"])
        #expect(log.calls == [["一句话"]])
    }

    @Test func aStoredTranslationBeatsTheGloss() async throws {
        let log = EngineLog()
        let both = LocalTranslations(engine: LoggingEngine(log: log), stored: { _ in ["单词": "mine"] },
                                     gloss: { _ in "gloss" })
        let states = try await run(both, [word])
        #expect(translations(states[1]) == ["mine"])
    }

    /// 008-recognition-quality FR-035: a paragraph whose sentences are all stored is translated by joining them, with no
    /// engine call; one with a sentence missing is left to the engine. One stored lookup covers the capture.
    @Test func aParagraphWithEverySentenceStoredIsTranslatedWithoutTheEngine() async throws {
        let log = EngineLog()
        var lookups: [[String]] = []
        let box = Box()
        let translator = LocalTranslations(
            engine: LoggingEngine(log: log),
            stored: { texts in box.add(texts); return ["一。": "One.", "二。": "Two.", "三。": "Three."].filter { texts.contains($0.key) } },
            gloss: { _ in nil }, sentences: { $0.split(separator: "。").map { "\($0)。" } })
        let whole = Passage(text: "一。二。", boundingBox: .zero)
        let partial = Passage(text: "二。四。", boundingBox: .zero)
        let local = await translator.localTranslations(for: [whole, partial])
        lookups = box.lookups
        #expect(local[whole.id] == "One. Two.")
        #expect(local[partial.id] == nil)
        #expect(lookups.count == 1)
    }

    @Test func warmUpStartsWithTheCaptureAndIsRecorded() async throws {
        let warmed = EngineLog()
        let recorder = Recorder()
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [plain1]),
                                       translator: local(EngineLog(), warmed: warmed))
        for try await _ in pipeline.updates(on: image, onStep: recorder.add) {}
        #expect(warmed.calls.count == 1)
        #expect(recorder.step(.engine)?.outcome == .succeeded)
    }
}

private final class Box: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [[String]] = []
    func add(_ texts: [String]) { lock.withLock { all.append(texts) } }
    var lookups: [[String]] { lock.withLock { all } }
}
