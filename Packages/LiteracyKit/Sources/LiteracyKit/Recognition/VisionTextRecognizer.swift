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
        return observations
            .compactMap { observation -> Passage? in
                guard let text = observation.topCandidates(1).first?.string, language.containsLearnableText(text) else { return nil }
                let box = observation.boundingBox
                let vision = CGRect(x: box.origin.x, y: box.origin.y, width: box.width, height: box.height)
                return Passage(text: text, boundingBox: Geometry.topLeft(fromVision: vision))
            }
            .sorted { ($0.boundingBox.minY, $0.boundingBox.minX) < ($1.boundingBox.minY, $1.boundingBox.minX) }
    }
}
