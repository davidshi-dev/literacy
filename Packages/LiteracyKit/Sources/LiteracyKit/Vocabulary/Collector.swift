import CoreGraphics
import Foundation

/// Prepares a capture's passages for `VocabularyStore.collect`: segmentation, the passage's
/// reading, and one crop per passage. Pure, so it runs off the main actor (001-screenshot-translate-and-capture research R3). A passage whose area cannot be
/// cropped keeps its words without an image, rather than failing the whole screen.
public enum Collector {
    public static func occasions(for passages: [Passage], in image: CGImage?, language: any LearningLanguage,
                                 origin: CaptureOrigin = .screenshot, at date: Date = .now) -> [NewOccasion] {
        passages.map { passage in
            let words = language.segmenter.words(in: passage.text)
            return NewOccasion(id: passage.id, text: passage.text,
                               reading: language.sentenceReading(of: passage.text, words: words),
                               cropJPEG: image.flatMap { try? Crop.jpeg(from: $0, box: passage.boundingBox) },
                               origin: origin, capturedAt: date, words: words)
        }
    }
}
