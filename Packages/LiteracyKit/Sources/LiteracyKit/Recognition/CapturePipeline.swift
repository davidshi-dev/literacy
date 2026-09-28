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

    public func run(on image: CGImage) async throws -> Result {
        let passages = try await recognizer.passages(in: image)
        guard !passages.isEmpty else { return .noChinese }
        let availability = await translator.availability()
        guard availability == .installed else { return .ready(passages, translationAvailability: availability) }
        return .ready(try await translator.translate(passages), translationAvailability: availability)
    }
}
