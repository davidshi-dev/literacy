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
        let observations = try await makeRequest().perform(on: image)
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
        let filtered = PictureFilter(minimumConfidence: language.minimumRecognitionConfidence).apply(to: passages, lines: lines)
        return ParagraphJoiner(separator: language.lineSeparator).join(filtered)
    }

    public func reread(_ passages: [Passage], in image: CGImage, each: (RereadResult) async -> Void) async {
        let size = CGSize(width: image.width, height: image.height)
        // The same recognition languages as the first read, so a mixed passage reads the same way.
        let separator = language.lineSeparator
        await PassageReread(language: language).run(passages, read: { [recognitionLanguages] passage in
            let region = Crop.paddedRegion(of: passage.boundingBox, in: size)
            let crop = try Crop.padded(image, box: passage.boundingBox)
            let own = Geometry.rect(passage.boundingBox, in: size)
            let inCrop = CGRect(x: (own.minX - region.minX) / region.width, y: (own.minY - region.minY) / region.height,
                                width: own.width / region.width, height: own.height / region.height)
            let lines = try await Self.makeRequest(recognitionLanguages).perform(on: crop).compactMap { observation -> PassageReread.Line? in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                let box = observation.boundingBox
                return PassageReread.Line(text: text,
                                          box: Geometry.topLeft(fromVision: CGRect(x: box.origin.x, y: box.origin.y, width: box.width, height: box.height)),
                                          confidence: observation.confidence)
            }
            return PassageReread.reading(from: lines, inside: inCrop, separator: separator)
        }, each: each)
    }

    private func makeRequest() -> RecognizeTextRequest { Self.makeRequest(recognitionLanguages) }

    private static func makeRequest(_ recognitionLanguages: [Locale.Language]) -> RecognizeTextRequest {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = recognitionLanguages
        request.usesLanguageCorrection = true
        return request
    }
}
