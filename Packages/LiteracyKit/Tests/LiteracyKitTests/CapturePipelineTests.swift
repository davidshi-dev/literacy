import CoreGraphics
import Foundation
import os
import Testing
@testable import LiteracyKit

struct FailingRecognizer: TextRecognizing {
    struct Failure: Error {}
    func passages(in image: CGImage) async throws -> [Passage] { throw Failure() }
}

struct FakeRecognizer: TextRecognizing {
    let result: [Passage]
    func passages(in image: CGImage) async throws -> [Passage] { result }
}

/// A recognizer whose re-read corrects one passage's text.
struct RereadingRecognizer: TextRecognizing {
    let result: [Passage]
    let corrected: String
    func passages(in image: CGImage) async throws -> [Passage] { result }
    func reread(_ passages: [Passage], in image: CGImage) async -> RereadOutcome {
        var fixed = passages
        fixed[0] = Passage(id: fixed[0].id, text: corrected, boundingBox: fixed[0].boundingBox)
        return RereadOutcome(passages: fixed, attempted: passages.count, changed: 1)
    }
}

struct FakeTranslator: PassageTranslating {
    /// What the availability check reports.
    let status: TranslationAvailability
    /// Whether the pack is really there; differs from `status` when the check is wrong.
    var installed: Bool
    /// Stop after this many translations and wait until cancelled.
    var hangAfter: Int?
    /// Wait this long before each translation.
    var delay: Duration?

    init(status: TranslationAvailability, installed: Bool? = nil, hangAfter: Int? = nil, delay: Duration? = nil) {
        self.status = status
        self.installed = installed ?? (status == .installed)
        self.hangAfter = hangAfter
        self.delay = delay
    }

    func availability() async -> TranslationAvailability { status }
    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                guard installed else { return continuation.finish(throwing: TranslationNotInstalled()) }
                for (i, p) in passages.enumerated() {
                    if let hangAfter, i >= hangAfter {
                        try? await Task.sleep(for: .seconds(60))
                        return continuation.finish(throwing: CancellationError())
                    }
                    if let delay { try? await Task.sleep(for: delay) }
                    continuation.yield((p.id, "EN:" + p.text))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
    func warmUp() async {}
}

/// Collects what a pipeline reports, from any thread.
final class Recorder: Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: (steps: [TelemetryStep](), errors: [String]()))
    var steps: [TelemetryStep] { lock.withLock { $0.steps } }
    var errors: [String] { lock.withLock { $0.errors } }
    var names: [TelemetryStep.Name] { steps.map(\.name) }
    func step(_ name: TelemetryStep.Name) -> TelemetryStep? { steps.last { $0.name == name } }
    func add(_ step: TelemetryStep) { lock.withLock { $0.steps.append(step) } }
    func add(_ stage: CapturePipeline.Stage?, _ error: Error) {
        lock.withLock { $0.errors.append("\(stage?.rawValue ?? "?"): \(error)") }
    }
}

struct CapturePipelineTests {
    let image = TextImage.render([], size: CGSize(width: 10, height: 10))
    let a = Passage(text: "你好", boundingBox: .zero)
    let b = Passage(text: "谢谢", boundingBox: .zero)

    func collect(_ pipeline: CapturePipeline, _ recorder: Recorder = Recorder()) async throws -> [CapturePipeline.Result] {
        var states: [CapturePipeline.Result] = []
        for try await state in pipeline.updates(on: image, onStep: recorder.add, onError: recorder.add) {
            states.append(state)
        }
        return states
    }

    func translated(_ p: Passage) -> Passage {
        Passage(id: p.id, text: p.text, boundingBox: p.boundingBox, translation: "EN:" + p.text)
    }

    @Test func showsPassagesFirstThenEachTranslationAsItArrives() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a, b]),
                                       translator: FakeTranslator(status: .installed))
        let states = try await collect(pipeline)
        #expect(states == [
            .ready([a, b], translationAvailability: .installed),
            .ready([translated(a), b], translationAvailability: .installed),
            .ready([translated(a), translated(b)], translationAvailability: .installed),
        ])
    }

    /// 008-recognition-quality FR-026, FR-027: the corrected text is what gets translated, and the step is recorded.
    @Test func translatesTheRereadTextAndRecordsTheRereadStep() async throws {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [a, b], corrected: "改了"),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        let states = try await collect(pipeline, recorder)

        let fixed = Passage(id: a.id, text: "改了", boundingBox: a.boundingBox)
        #expect(states.last == .ready([translated(fixed), translated(b)], translationAvailability: .installed))
        let reread = try #require(recorder.step(.reread))
        #expect(reread.outcome == .succeeded && reread.done == 1 && reread.total == 2 && reread.atMs != nil)
        let names = recorder.names
        #expect(try #require(names.firstIndex(of: .recognize)) < #require(names.firstIndex(of: .reread)))
    }

    @Test func noRereadStepWhenNothingWasReread() async throws {
        let recorder = Recorder()
        _ = try await collect(CapturePipeline(recognizer: FakeRecognizer(result: [a]),
                                              translator: FakeTranslator(status: .installed)), recorder)
        #expect(recorder.step(.reread) == nil)
    }

    @Test func showsUntranslatedPassagesWhenPackMissing() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a]),
                                       translator: FakeTranslator(status: .downloadable))
        let recorder = Recorder()
        #expect(try await collect(pipeline, recorder) == [
            .ready([a], translationAvailability: .installed),
            .ready([a], translationAvailability: .downloadable),
        ])
        let translate = try #require(recorder.step(.translate))
        #expect(translate.outcome == .failed && translate.note == "notInstalled")
        #expect(translate.done == 0 && translate.total == 1)
        #expect(recorder.errors.isEmpty)
    }

    /// On device the availability check sometimes says an installed pack is downloadable.
    @Test func translatesWhenTheCheckWronglySaysDownloadable() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a]),
                                       translator: FakeTranslator(status: .downloadable, installed: true))
        let recorder = Recorder()
        #expect(try await collect(pipeline, recorder).last == .ready([translated(a)], translationAvailability: .installed))
        #expect(recorder.step(.availability)?.note == "downloadable")
        #expect(recorder.step(.translate)?.outcome == .succeeded)
    }

    @Test func unsupportedPairSkipsTranslation() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a]),
                                       translator: FakeTranslator(status: .unsupported))
        let recorder = Recorder()
        #expect(try await collect(pipeline, recorder) == [.ready([a], translationAvailability: .unsupported)])
        #expect(recorder.step(.translate)?.note == "unsupported")
    }

    @Test func reportsEachStepWithCounts() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a, b]),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        _ = try await collect(pipeline, recorder)
        #expect(Set(recorder.names) == [.recognize, .availability, .engine, .translate])
        #expect(recorder.names.last == .translate)
        #expect(recorder.step(.recognize)?.done == 2)
        #expect(recorder.step(.availability)?.note == "installed")
        let translate = try #require(recorder.step(.translate))
        #expect(translate.outcome == .succeeded)
        #expect(translate.done == 2 && translate.total == 2)
    }

    @Test func reportsNoLearnableText() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        #expect(try await collect(pipeline, recorder) == [.noLearnableText])
        #expect(recorder.step(.recognize)?.done == 0)
        #expect(recorder.step(.translate)?.outcome == .skipped)
    }

    @Test func closingMidTranslationIsCancelledNotAnError() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a, b]),
                                       translator: FakeTranslator(status: .installed, hangAfter: 1))
        let recorder = Recorder()
        for try await state in pipeline.updates(on: image, onStep: recorder.add, onError: recorder.add) {
            if case .ready(let passages, _) = state, passages.contains(where: { $0.translation != nil }) { break }
        }
        // Leaving the loop cancels the stream; the step is reported from the pipeline's task.
        for _ in 0..<100 where recorder.step(.translate) == nil { try await Task.sleep(for: .milliseconds(10)) }
        let translate = try #require(recorder.step(.translate))
        #expect(translate.outcome == .cancelled)
        #expect(translate.done == 1 && translate.total == 2)
        #expect(recorder.errors.isEmpty)
    }

    @Test func retranslateTranslatesPassagesAlreadyShown() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        var states: [CapturePipeline.Result] = []
        for try await state in pipeline.retranslate([a], onStep: recorder.add) { states.append(state) }
        #expect(states.last == .ready([translated(a)], translationAvailability: .installed))
        #expect(recorder.names == [.translate])
    }

    // 008-recognition-quality FR-004: passages rejected as pictures are shown but never translated.
    var logo: Passage { Passage(text: "淘", boundingBox: .zero, confidence: 0.5, relativeHeight: 5, rejection: .pictureLike) }

    @Test func translatesOnlyKeptPassages() async throws {
        let logo = logo
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a, logo]),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        let states = try await collect(pipeline, recorder)
        #expect(states.first == .ready([a, logo], translationAvailability: .installed))
        #expect(states.last == .ready([translated(a), logo], translationAvailability: .installed))
        #expect(recorder.step(.recognize)?.done == 2)
        let translate = try #require(recorder.step(.translate))
        #expect(translate.outcome == .succeeded && translate.done == 1 && translate.total == 1)
    }

    @Test func allRejectedIsShownWithTranslationSkipped() async throws {
        let logo = logo
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [logo]),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        #expect(try await collect(pipeline, recorder) == [.ready([logo], translationAvailability: .installed)])
        #expect(recorder.step(.translate)?.outcome == .skipped)
    }

    @Test func retranslateSendsOnlyKeptPassagesAndKeepsTheirFields() async throws {
        let logo = logo
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        var states: [CapturePipeline.Result] = []
        for try await state in pipeline.retranslate([a, logo], onStep: recorder.add) { states.append(state) }
        #expect(states.last == .ready([translated(a), logo], translationAvailability: .installed))
        #expect(recorder.step(.translate)?.total == 1)
    }

    @Test func onErrorReportsTheStageInProgressBeforeRethrowing() async throws {
        let pipeline = CapturePipeline(recognizer: FailingRecognizer(),
                                       translator: FakeTranslator(status: .installed))
        let reported = OSAllocatedUnfairLock<(CapturePipeline.Stage?, Error)?>(initialState: nil)
        do {
            for try await _ in pipeline.updates(on: image, onError: { stage, error in
                reported.withLock { $0 = (stage, error) }
            }) {}
            Issue.record("expected the stream to throw")
        } catch {
            #expect(error is FailingRecognizer.Failure)
        }
        let (stage, error) = try #require(reported.withLock { $0 })
        #expect(stage == .recognize)
        #expect(error is FailingRecognizer.Failure)
    }

    @Test func failedRecognitionIsAFailedStep() async throws {
        let pipeline = CapturePipeline(recognizer: FailingRecognizer(),
                                       translator: FakeTranslator(status: .installed))
        let recorder = Recorder()
        _ = try? await collect(pipeline, recorder)
        #expect(recorder.step(.recognize)?.outcome == .failed)
        #expect(recorder.step(.recognize)?.note == "Failure")
        #expect(recorder.errors.count == 1)
    }
}
