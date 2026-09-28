import CoreGraphics
import Foundation

/// Screenshot → recognized passages → native language, streamed so the view can show each line's
/// translation as it arrives.
public struct CapturePipeline: Sendable {
    public enum Result: Equatable, Sendable {
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
    }

    public enum Stage: String, Sendable { case recognize, availability, firstTranslation, translate }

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
    /// per translation received. `report` receives stage durations (SC-001 diagnostics).
    /// `onError` receives the stage in progress (if known) and the error, once, right before it
    /// is re-thrown — for telemetry (spec 006 FR-002), independent of the stream's own error.
    public func updates(on image: CGImage,
                        report: @escaping @Sendable (Stage, Duration) -> Void = { _, _ in },
                        onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var currentStage: Stage?
                do {
                    let clock = ContinuousClock()
                    let start = clock.now
                    // The availability check (~200 ms on device) runs alongside recognition.
                    async let availabilityCheck = translator.availability()
                    currentStage = .recognize
                    var passages = try await recognizer.passages(in: image)
                    report(.recognize, clock.now - start)
                    currentStage = .availability
                    let availability = await availabilityCheck
                    report(.availability, clock.now - start)
                    guard !passages.isEmpty else {
                        continuation.yield(.noLearnableText)
                        continuation.finish()
                        return
                    }
                    continuation.yield(.ready(passages, translationAvailability: availability))
                    guard availability == .installed else {
                        continuation.finish()
                        return
                    }
                    let index = Dictionary(uniqueKeysWithValues: passages.enumerated().map { ($1.id, $0) })
                    var first = true
                    currentStage = .translate
                    for try await (id, translation) in translator.translations(for: passages) {
                        guard let i = index[id] else { continue }
                        passages[i].translation = translation
                        if first { report(.firstTranslation, clock.now - start); first = false }
                        continuation.yield(.ready(passages, translationAvailability: availability))
                    }
                    report(.translate, clock.now - start)
                    continuation.finish()
                } catch {
                    onError(currentStage, error)
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
