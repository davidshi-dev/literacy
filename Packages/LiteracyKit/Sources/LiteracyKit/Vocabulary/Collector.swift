import CoreGraphics
import Foundation

/// Prepares a capture's passages for `VocabularyStore.collect`: segmentation, the passage's
/// reading, and one crop per passage, made at most `maxConcurrent` at a time (001-screenshot-translate-and-capture
/// FR-051). Runs off the main actor (research R3). A passage whose area cannot be
/// cropped keeps its words without an image, rather than failing the whole screen.
public enum Collector {
    public static let maxConcurrent = 4

    public static func occasions(for passages: [Passage], in image: CGImage, language: any LearningLanguage,
                                 at date: Date = .now) async -> [NewOccasion] {
        await BoundedConcurrency.map(passages, limit: maxConcurrent) { passage in
            let (words, reading) = prepare(passage.text, language: language)
            return NewOccasion(id: passage.id, text: passage.text,
                               reading: reading,
                               cropJPEG: try? Crop.jpeg(from: image, box: passage.boundingBox),
                               origin: .screenshot, capturedAt: date, words: words)
        }
    }

    /// A passage's words and sentence reading: what collection stores, and what a corrected passage is given.
    public static func prepare(_ text: String, language: any LearningLanguage) -> (words: [WordToken], reading: String?) {
        let words = language.segmenter.words(in: text)
        return (words, language.sentenceReading(of: text, words: words))
    }

    /// One keyboard insertion: the inserted text with its words and reading, and the native-language
    /// text typed to find it, as the example (004-keyboard-translate-and-capture FR-015, FR-016).
    public static func occasion(inserting text: String, typed: String, language: any LearningLanguage,
                                at date: Date = .now) -> NewOccasion {
        let (words, reading) = prepare(text, language: language)
        return NewOccasion(text: text, reading: reading, translation: typed,
                           cropJPEG: nil, origin: .keyboard, capturedAt: date, words: words)
    }
}
