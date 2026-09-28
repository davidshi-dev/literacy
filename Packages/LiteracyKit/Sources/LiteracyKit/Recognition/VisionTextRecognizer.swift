import CoreGraphics
import Foundation
import Vision

public struct VisionTextRecognizer: TextRecognizing {
    public init() {}

    public func passages(in image: CGImage) async throws -> [Passage] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "zh-Hans"), Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: image)
        return observations
            .compactMap { observation -> Passage? in
                guard let text = observation.topCandidates(1).first?.string, Han.contains(text) else { return nil }
                let box = observation.boundingBox
                let vision = CGRect(x: box.origin.x, y: box.origin.y, width: box.width, height: box.height)
                return Passage(text: text, boundingBox: Geometry.topLeft(fromVision: vision))
            }
            .sorted { ($0.boundingBox.minY, $0.boundingBox.minX) < ($1.boundingBox.minY, $1.boundingBox.minX) }
    }
}
