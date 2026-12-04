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

/// A recognizer whose re-read corrects the first passage's text, after `delay`, and never finishes
/// when `hang` is set. `cancelled` is set when the re-read is cancelled.
struct RereadingRecognizer: TextRecognizing {
    let result: [Passage]
    let corrected: String
    var delay: Duration = .zero
    /// When set, the re-read waits for this to open before it answers.
    var gate: Latch?
    var hang = false
    let cancelled = Flag()
    func passages(in image: CGImage) async throws -> [Passage] { result }
    func reread(_ passages: [Passage], in image: CGImage, each: (RereadResult) async -> Void) async {
        do {
            if hang { try await Task.sleep(for: .seconds(60)) }
            await gate?.wait()
            try await Task.sleep(for: delay)
        } catch {
            cancelled.set()
            return
        }
        for (i, passage) in passages.enumerated() {
            if i == 0 {
                let fixed = Passage(id: passage.id, text: corrected, boundingBox: passage.boundingBox)
                await each(RereadResult(id: passage.id, record: RereadRecord(
                    outcome: .changed, reason: nil, confidenceBefore: 1, charactersBefore: 2,
                    confidenceAfter: 1, charactersAfter: 2), changed: fixed))
            } else {
                await each(RereadResult(id: passage.id, record: .notAttempted(reason: "confident", confidence: 1, characters: 2), changed: nil))
            }
        }
    }
}

struct TranslatorFailure: Error {}

/// How many more times a fake may fail.
final class Budget: Sendable {
    private let lock: OSAllocatedUnfairLock<Int>
    init(_ count: Int) { lock = OSAllocatedUnfairLock(initialState: count) }
    func arm(_ count: Int) { lock.withLock { $0 = count } }
    func take() -> Bool {
        lock.withLock { count in
            guard count > 0 else { return false }
            count -= 1
            return true
        }
    }
}

final class Flag: Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: false)
    var isSet: Bool { lock.withLock { $0 } }
    func set() { lock.withLock { $0 = true } }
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
    /// Throw `TranslatorFailure` after this many translations, in as many calls as `failures` allows.
    var failAfter: Int?
    var failures = Budget(0)
    /// Never answer the availability check, or the stored-translation lookup.
    var hangAvailability = false
    var hangLookup = false
    /// The first this many `translations` calls wait until cancelled, answering nothing.
    var hangingCalls = Budget(0)
    /// Hold every translation from this index on until the latch opens.
    var gate: (after: Int, latch: Latch)?

    init(status: TranslationAvailability, installed: Bool? = nil, hangAfter: Int? = nil, delay: Duration? = nil,
         hangAvailability: Bool = false, hangLookup: Bool = false, failAfter: Int? = nil, failures: Int = 0,
         hangingCalls: Int = 0, gate: (after: Int, latch: Latch)? = nil) {
        self.hangingCalls = Budget(hangingCalls)
        self.gate = gate
        self.failAfter = failAfter
        self.failures = Budget(failures)
        self.hangAvailability = hangAvailability
        self.hangLookup = hangLookup
        self.status = status
        self.installed = installed ?? (status == .installed)
        self.hangAfter = hangAfter
        self.delay = delay
    }

    func availability() async -> TranslationAvailability {
        if hangAvailability { try? await Task.sleep(for: .seconds(60)) }
        return status
    }
    func localTranslations(for passages: [Passage]) async -> [UUID: String] {
        if hangLookup { try? await Task.sleep(for: .seconds(60)) }
        return [:]
    }
    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                guard installed else { return continuation.finish(throwing: TranslationNotInstalled()) }
                if hangingCalls.take() {
                    try? await Task.sleep(for: .seconds(60))
                    return continuation.finish(throwing: CancellationError())
                }
                for (i, p) in passages.enumerated() {
                    if let hangAfter, i >= hangAfter {
                        try? await Task.sleep(for: .seconds(60))
                        return continuation.finish(throwing: CancellationError())
                    }
                    if let failAfter, i >= failAfter, failures.take() {
                        return continuation.finish(throwing: TranslatorFailure())
                    }
                    if let gate, i >= gate.after { await gate.latch.wait() }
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

/// Runs `body`, failing the test if it takes longer than `limit` (a hung stream). The limit only ends a
/// wrongly gated stream, so the default is far above any load-induced delay.
func withTimeout<T: Sendable>(_ limit: Duration = .seconds(30), _ body: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await body() }
        group.addTask {
            try await Task.sleep(for: limit)
            throw TimeoutError()
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}

struct TimeoutError: Error {}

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

    /// 008 Story 1: the status-bar strip of a capture-trigger screenshot is not read; the rest is, in whole-image coordinates.
    @Test func skippedTopStripIsNotRecognized() async throws {
        let picture = TextImage.render([("今天天气很好", CGPoint(x: 100, y: 20)), ("我想喝咖啡", CGPoint(x: 100, y: 600))])
        let recognizer = VisionTextRecognizer(language: SimplifiedChinese(dictionary: FakeDictionary(words: [])),
                                              native: Locale.Language(identifier: "en"))
        let pipeline = CapturePipeline(recognizer: recognizer, translator: FakeTranslator(status: .installed))
        func read(skipping: CGFloat) async throws -> [Passage] {
            for try await case .ready(let passages, _) in pipeline.updates(on: picture, skippingTop: skipping) { return passages }
            return []
        }
        #expect(try await read(skipping: 0).map(\.text) == ["今天天气很好", "我想喝咖啡"])
        let cut = try await read(skipping: 100.0 / 1400)
        #expect(cut.map(\.text) == ["我想喝咖啡"])
        #expect(abs(cut[0].boundingBox.minY - 600.0 / 1400) < 0.03, "box stays relative to the whole image")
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

    /// The corrected text is what gets translated, and the step is recorded.
    @Test func translatesTheRereadTextAndRecordsTheRereadStep() async throws {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [a, b], corrected: "改了", delay: .milliseconds(30)),
                                       translator: FakeTranslator(status: .installed, delay: .milliseconds(20)))
        let recorder = Recorder()
        let states = try await collect(pipeline, recorder)

        let fixed = Passage(id: a.id, text: "改了", boundingBox: a.boundingBox)
        #expect(states.last == .ready([translated(fixed), translated(b)], translationAvailability: .installed))
        let reread = try #require(recorder.step(.reread))
        #expect(reread.outcome == .succeeded && reread.done == 1 && reread.total == 1 && reread.atMs != nil)
        #expect(reread.durationMs != nil)
    }

    /// A changed passage arrives as a later update, its old translation cleared, then translated again.
    @Test func aChangedPassageIsClearedThenTranslatedAgain() async throws {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [a, b], corrected: "改了", delay: .milliseconds(100)),
                                       translator: FakeTranslator(status: .installed))
        let states = try await collect(pipeline)
        let texts = states.compactMap { state -> (String, String?)? in
            guard case .ready(let passages, _) = state else { return nil }
            return (passages[0].text, passages[0].translation)
        }
        #expect(texts.first?.0 == "你好")
        #expect(texts.contains { $0.0 == "改了" && $0.1 == nil })
        #expect(texts.last?.0 == "改了" && texts.last?.1 == "EN:改了")
    }

    /// A translation started for the old text is discarded.
    @Test func aTranslationOfTheOldTextIsDiscarded() async throws {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [a, b], corrected: "改了"),
                                       translator: FakeTranslator(status: .installed, delay: .milliseconds(150)))
        let states = try await collect(pipeline)
        let shown = states.compactMap { state -> String? in
            guard case .ready(let passages, _) = state else { return nil }
            return passages[0].translation
        }
        #expect(!shown.contains("EN:你好"))
        #expect(shown.last == "EN:改了")
    }

    /// Nothing gates the first render.
    @Test func theFirstReadyWaitsForNoLaterStep() async throws {
        let pipeline = CapturePipeline(
            recognizer: RereadingRecognizer(result: [a, b], corrected: "改了", hang: true),
            translator: FakeTranslator(status: .installed, hangAvailability: true, hangLookup: true))
        let recorder = Recorder()
        let first: CapturePipeline.Result? = try await withTimeout {
            for try await state in pipeline.updates(on: image, onStep: recorder.add) { return state }
            return nil
        }
        #expect(first == .ready([a, b], translationAvailability: .installed))
        #expect(recorder.step(.recognize) != nil && recorder.step(.availability) == nil && recorder.step(.reread) == nil)
    }

    @Test func translationStartsWhileTheRereadIsStillRunning() async throws {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [a, b], corrected: "改了", hang: true),
                                       translator: FakeTranslator(status: .installed))
        // The re-read sleeps 60 s, so a translation can only show up if the pipeline did not wait for it.
        let state: CapturePipeline.Result? = try await withTimeout {
            for try await state in pipeline.updates(on: image) {
                if case .ready(let passages, _) = state, passages.contains(where: { $0.translation != nil }) { return state }
            }
            return nil
        }
        #expect(state != nil)
    }

    @Test func closingTheStreamCancelsTheReread() async throws {
        let recognizer = RereadingRecognizer(result: [a, b], corrected: "改了", hang: true)
        let pipeline = CapturePipeline(recognizer: recognizer, translator: FakeTranslator(status: .installed))
        for try await state in pipeline.updates(on: image) {
            if case .ready(let passages, _) = state, passages.allSatisfy({ $0.translation != nil }) { break }
        }
        for _ in 0..<100 where !recognizer.cancelled.isSet { try await Task.sleep(for: .milliseconds(10)) }
        #expect(recognizer.cancelled.isSet)
    }

    /// Durations, the first-shown time and one reread record per passage.
    @Test func recordsDurationsFirstShownTimeAndRereadRecords() async throws {
        let pipeline = CapturePipeline(recognizer: RereadingRecognizer(result: [a, b], corrected: "改了"),
                                       translator: FakeTranslator(status: .installed, delay: .milliseconds(10)))
        let recorder = Recorder()
        let shown = OSAllocatedUnfairLock<Duration?>(initialState: nil)
        let records = OSAllocatedUnfairLock<[RereadRecord]>(initialState: [])
        for try await _ in pipeline.updates(on: image, onStep: recorder.add,
                                            onFirstShown: { t in shown.withLock { $0 = t } },
                                            onReread: { r in records.withLock { $0 = r } }) {}
        #expect(shown.withLock { $0 } != nil)
        #expect(records.withLock { $0.map(\.outcome) } == [.changed, .notAttempted])
        for name in [TelemetryStep.Name.recognize, .availability, .engine, .reread, .translate] {
            #expect(recorder.step(name)?.durationMs != nil, "\(name)")
        }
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
        #expect(try await collect(pipeline, recorder) == [
            .ready([a], translationAvailability: .installed),
            .ready([a], translationAvailability: .unsupported),
        ])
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

    // Passages rejected as pictures are shown but never translated.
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
