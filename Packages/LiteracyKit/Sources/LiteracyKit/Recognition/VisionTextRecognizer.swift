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
        try await passages(in: image, ignoringStatusBar: false).passages
    }

    /// The strip's lines are dropped before the picture filter and the joiner, so they set no median, count as no
    /// neighbour and can't be joined to a line below that would carry their text out of the strip.
    public func passages(in image: CGImage, ignoringStatusBar: Bool) async throws -> (passages: [Passage], dropped: Int) {
        let observations = try await makeRequest().perform(on: image)
        let strip = StatusBarStrip(imageSize: CGSize(width: image.width, height: image.height))
        var dropped = 0
        var lines: [CGRect] = []
        var found: [Passage] = []
        for observation in observations {
            let box = observation.boundingBox
            let top = Geometry.topLeft(fromVision: CGRect(x: box.origin.x, y: box.origin.y, width: box.width, height: box.height))
            let text = observation.topCandidates(1).first?.string
            let learnable = text.map(language.containsLearnableText) ?? false
            if ignoringStatusBar, strip.contains(top) {
                if learnable { dropped += 1 }
                continue
            }
            // Every line, learnable or not, sets the screen's scale for the picture filter (008-recognition-quality).
            lines.append(top)
            if let text, learnable { found.append(Passage(text: text, boundingBox: top, confidence: observation.confidence)) }
        }
        found.sort { ($0.boundingBox.minY, $0.boundingBox.minX) < ($1.boundingBox.minY, $1.boundingBox.minX) }
        let filtered = PictureFilter(minimumConfidence: language.minimumRecognitionConfidence).apply(to: found, lines: lines)
        return (ParagraphJoiner(separator: language.lineSeparator).join(filtered), dropped)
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
