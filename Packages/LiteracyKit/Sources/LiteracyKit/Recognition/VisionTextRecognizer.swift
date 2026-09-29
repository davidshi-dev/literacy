import CoreGraphics
import Foundation
import Vision

public struct VisionTextRecognizer: TextRecognizing {
    private let language: any LearningLanguage
    /// The learning language's, then the native language when Vision can read it, so screens
    /// mixing both group into lines correctly.
    let recognitionLanguages: [Locale.Language]

    public init(language: any LearningLanguage, native: Locale.Language) {
        self.language = language
        let supported = RecognizeTextRequest().supportedRecognitionLanguages
        let nativeMatch = supported.first { $0.languageCode == native.languageCode }
        recognitionLanguages = language.recognitionLanguages + (nativeMatch.map { [$0] } ?? [])
    }

    public func passages(in image: CGImage) async throws -> [Passage] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = recognitionLanguages
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: image)
        // Every line, learnable or not, sets the screen's scale for the picture filter (008-recognition-quality).
        let lines = observations.map { observation in
            let box = observation.boundingBox
            return Geometry.topLeft(fromVision: CGRect(x: box.origin.x, y: box.origin.y, width: box.width, height: box.height))
        }
        let passages = zip(observations, lines)
            .compactMap { observation, box -> Passage? in
                guard let text = observation.topCandidates(1).first?.string, language.containsLearnableText(text) else { return nil }
                return Passage(text: text, boundingBox: box, confidence: observation.confidence)
            }
            .sorted { ($0.boundingBox.minY, $0.boundingBox.minX) < ($1.boundingBox.minY, $1.boundingBox.minX) }
        return PictureFilter(minimumConfidence: language.minimumRecognitionConfidence).apply(to: passages, lines: lines)
    }
}
