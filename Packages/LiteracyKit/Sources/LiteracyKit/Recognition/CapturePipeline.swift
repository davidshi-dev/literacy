import CoreGraphics
import Foundation

/// Screenshot → recognized passages → native language, streamed so the view can show each line's
/// translation as it arrives.
public struct CapturePipeline: Sendable {
    public enum Result: Equatable, Sendable {
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
    }

    /// Where an unexpected error happened, for `onError`.
    public enum Stage: String, Sendable { case recognize, translate }

    private let recognizer: TextRecognizing
    private let translator: PassageTranslating

    public init(recognizer: TextRecognizing, translator: PassageTranslating) {
        self.recognizer = recognizer
        self.translator = translator
    }

    /// Vision + Apple Translation for a language pair.
    public init(language: any LearningLanguage, native: Locale.Language) {
        self.init(recognizer: VisionTextRecognizer(language: language, native: native),
                  translator: AppleTranslator(source: language.locale, target: native, sampleText: language.sampleText))
    }

    public func warmUp() async {
        await translator.warmUp()
    }

    /// Yields `.noLearnableText`, or `.ready` with untranslated passages followed by one `.ready`
    /// per translation received. `onStep` receives each step as it ends (007-telemetry-logging FR-001);
    /// `onError` receives the stage and error of an unexpected failure, once, right before it is
    /// re-thrown (FR-002). Closing the view cancels the stream: that is reported as a cancelled
    /// step, never as an error.
    ///
    /// Translation is attempted even when the availability check says the pack is downloadable:
    /// on device that check sometimes reports an installed pack as missing. Only a translator
    /// that throws `TranslationNotInstalled` makes the result `.downloadable`.
    public func updates(on image: CGImage,
                        onStep: @escaping @Sendable (TelemetryStep) -> Void = { _ in },
                        onFirstTranslation: @escaping @Sendable (Duration) -> Void = { _ in },
                        onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let run = Run(continuation: continuation, onStep: onStep,
                              onFirstTranslation: onFirstTranslation, onError: onError)
                // The availability check (~200 ms on device) runs alongside recognition.
                async let availabilityCheck = translator.availability()
                var passages: [Passage]
                do {
                    passages = try await recognizer.passages(in: image)
                } catch {
                    return run.fail(.recognize, .recognize, error)
                }
                onStep(TelemetryStep(.recognize, .succeeded, at: run.elapsed, done: passages.count))
                let reread = await recognizer.reread(passages, in: image)
                if reread.attempted > 0 {
                    onStep(TelemetryStep(.reread, .succeeded, at: run.elapsed, done: reread.changed, total: reread.attempted))
                }
                passages = reread.passages
                let reported = await availabilityCheck
                onStep(TelemetryStep(.availability, .succeeded, at: run.elapsed, note: reported.rawValue))
                guard !passages.isEmpty else {
                    onStep(TelemetryStep(.translate, .skipped))
                    continuation.yield(.noLearnableText)
                    continuation.finish()
                    return
                }
                guard reported != .unsupported else {
                    onStep(TelemetryStep(.translate, .failed, done: 0, total: passages.count { $0.isKept }, note: "unsupported"))
                    continuation.yield(.ready(passages, translationAvailability: .unsupported))
                    continuation.finish()
                    return
                }
                await translate(passages, run)
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Translates passages already on screen, e.g. again after the language pack is downloaded.
    /// Same results and callbacks as the translate part of `updates`.
    public func retranslate(_ passages: [Passage],
                            onStep: @escaping @Sendable (TelemetryStep) -> Void = { _ in },
                            onFirstTranslation: @escaping @Sendable (Duration) -> Void = { _ in },
                            onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await translate(passages.map { var passage = $0; passage.translation = nil; return passage },
                                Run(continuation: continuation, onStep: onStep,
                                    onFirstTranslation: onFirstTranslation, onError: onError))
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One stream's callbacks and clock.
    private struct Run {
        let continuation: AsyncThrowingStream<Result, Error>.Continuation
        let onStep: @Sendable (TelemetryStep) -> Void
        let onFirstTranslation: @Sendable (Duration) -> Void
        let onError: @Sendable (Stage?, Error) -> Void
        let clock = ContinuousClock()
        let start = ContinuousClock.now

        var elapsed: Duration { clock.now - start }

        /// Reports a step that threw — as cancelled if the view went away — and ends the stream.
        func fail(_ stage: Stage, _ name: TelemetryStep.Name, _ error: Error, done: Int? = nil, total: Int? = nil) {
            if Task.isCancelled || error is CancellationError {
                onStep(TelemetryStep(name, .cancelled, at: elapsed, done: done, total: total))
            } else {
                onStep(TelemetryStep(name, .failed, at: elapsed, done: done, total: total,
                                     note: String(describing: type(of: error))))
                onError(stage, error)
            }
            continuation.finish(throwing: error)
        }
    }

    /// Translates the kept passages; ones rejected as pictures are shown untranslated (008-recognition-quality
    /// FR-004).
    private func translate(_ passages: [Passage], _ run: Run) async {
        let continuation = run.continuation
        continuation.yield(.ready(passages, translationAvailability: .installed))
        let kept = passages.filter(\.isKept)
        guard !kept.isEmpty else {
            run.onStep(TelemetryStep(.translate, .skipped))
            return continuation.finish()
        }
        var translated = passages
        var done = 0
        let index = Dictionary(uniqueKeysWithValues: passages.enumerated().map { ($1.id, $0) })
        do {
            for try await (id, translation) in translator.translations(for: kept) {
                guard let i = index[id] else { continue }
                if translated[i].translation == nil { done += 1 }
                translated[i].translation = translation
                if done == 1 { run.onFirstTranslation(run.elapsed) }
                continuation.yield(.ready(translated, translationAvailability: .installed))
            }
            let outcome: TelemetryStep.Outcome =
                Task.isCancelled ? .cancelled : done == kept.count ? .succeeded : .partial
            run.onStep(TelemetryStep(.translate, outcome, at: run.elapsed, done: done, total: kept.count))
            continuation.finish()
        } catch is TranslationNotInstalled {
            run.onStep(TelemetryStep(.translate, .failed, at: run.elapsed, done: done, total: kept.count,
                                     note: "notInstalled"))
            continuation.yield(.ready(translated, translationAvailability: .downloadable))
            continuation.finish()
        } catch {
            run.fail(.translate, .translate, error, done: done, total: kept.count)
        }
    }
}
