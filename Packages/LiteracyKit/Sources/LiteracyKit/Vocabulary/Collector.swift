import CoreGraphics
import Foundation

/// Prepares a capture's passages for `VocabularyStore.collect`: segmentation, the passage's
/// reading, and one crop per passage. Pure, so it runs off the main actor (001-screenshot-translate-and-capture research R3). A passage whose area cannot be
/// cropped keeps its words without an image, rather than failing the whole screen.
public enum Collector {
    public static func occasions(for passages: [Passage], in image: CGImage, language: any LearningLanguage,
                                 at date: Date = .now) -> [NewOccasion] {
        passages.map { passage in
            let words = language.segmenter.words(in: passage.text)
            return NewOccasion(id: passage.id, text: passage.text,
                               reading: language.sentenceReading(of: passage.text, words: words),
                               cropJPEG: try? Crop.jpeg(from: image, box: passage.boundingBox),
                               origin: .screenshot, capturedAt: date, words: words)
        }
    }

    /// One keyboard insertion: the inserted text with its words and reading, and the native-language
    /// text typed to find it, as the example (004-keyboard-translate-and-capture FR-015, FR-016).
    public static func occasion(inserting text: String, typed: String, language: any LearningLanguage,
                                at date: Date = .now) -> NewOccasion {
        let words = language.segmenter.words(in: text)
        return NewOccasion(text: text, reading: language.sentenceReading(of: text, words: words), translation: typed,
                           cropJPEG: nil, origin: .keyboard, capturedAt: date, words: words)
    }
}
