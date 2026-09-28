import CoreGraphics

/// Screenshot → recognized passages → English, when the language pack allows.
public struct CapturePipeline: Sendable {
    public enum Result: Equatable, Sendable {
        case noChinese
        case ready([Passage], translationAvailability: TranslationAvailability)
    }

    private let recognizer: TextRecognizing
    private let translator: PassageTranslating

    public init(recognizer: TextRecognizing = VisionTextRecognizer(),
                translator: PassageTranslating = AppleTranslator()) {
        self.recognizer = recognizer
        self.translator = translator
    }

    public enum Stage: String, Sendable { case recognize, availability, translate }

    /// `report` receives each stage's duration, for diagnosing latency (SC-001).
    public func run(on image: CGImage,
                    report: @Sendable (Stage, Duration) -> Void = { _, _ in }) async throws -> Result {
        let clock = ContinuousClock()
        var start = clock.now
        func lap(_ stage: Stage) {
            let now = clock.now
            report(stage, now - start)
            start = now
        }

        let passages = try await recognizer.passages(in: image)
        lap(.recognize)
        guard !passages.isEmpty else { return .noChinese }
        let availability = await translator.availability()
        lap(.availability)
        guard availability == .installed else { return .ready(passages, translationAvailability: availability) }
        let translated = try await translator.translate(passages)
        lap(.translate)
        return .ready(translated, translationAvailability: availability)
    }
}
