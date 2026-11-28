import CoreGraphics
import Foundation

/// Prepares a capture's passages for `VocabularyStore.collect`: segmentation, the passage's reading,
/// and one crop per passage, at most `maxConcurrent` at a time. Runs off the main actor (research R3).
/// A passage whose area cannot be cropped keeps its words without an image. It does not fail the whole screen.
public enum Collector {
    public static let maxConcurrent = 4

    /// A passage as collected: one occasion per sentence, the words of all of them, the
    /// passage's reading, and the one crop that every sentence shares.
    public struct CollectedPassage: Sendable {
        public let passage: Passage.ID
        public let occasions: [NewOccasion]
        public let words: [WordToken]
        public let reading: String?
        public let cropJPEG: Data?
    }

    public static func collect(_ passages: [Passage], in image: CGImage?, language: any LearningLanguage,
                               origin: CaptureOrigin = .screenshot, at date: Date = .now) async -> [CollectedPassage] {
        await BoundedConcurrency.map(passages, limit: maxConcurrent) { passage in
            let crop = image.flatMap { try? Crop.jpeg(from: $0, box: passage.boundingBox) }
            let occasions = sentenceOccasions(of: passage.text, id: passage.id, crop: crop, language: language, origin: origin, at: date,
                                        numbers: PassageRecord(passage))
            return CollectedPassage(passage: passage.id, occasions: occasions, words: occasions.flatMap(\.words),
                                    reading: reading(of: passage.text, occasions, language: language), cropJPEG: crop)
        }
    }

    /// One occasion per sentence of `text`, sharing `crop`. A one-sentence passage is one sighting under the
    /// passage's own `id`. The sentences of a longer passage get ids of their own.
    public static func sentenceOccasions(of text: String, id: Passage.ID, crop: Data?, language: any LearningLanguage,
                                         origin: CaptureOrigin = .screenshot, at date: Date = .now,
                                         numbers: PassageRecord? = nil) -> [NewOccasion] {
        let sentences = language.sentences(in: text)
        return (sentences.count > 1 ? sentences : [text]).map { sentence in
            let (words, reading) = prepare(sentence, language: language)
            return NewOccasion(id: sentences.count > 1 ? UUID() : id, text: sentence, reading: reading,
                               cropJPEG: crop, origin: origin, capturedAt: date, words: words, numbers: numbers)
        }
    }

    /// The reading of the whole passage: its only sentence's, or all its words read together.
    public static func reading(of text: String, _ occasions: [NewOccasion], language: any LearningLanguage) -> String? {
        occasions.count == 1 ? occasions[0].reading : language.sentenceReading(of: text, words: occasions.flatMap(\.words))
    }

    /// A passage's words and sentence reading: what collection stores, and what a corrected passage is given.
    public static func prepare(_ text: String, language: any LearningLanguage) -> (words: [WordToken], reading: String?) {
        let words = language.segmenter.words(in: text)
        return (words, language.sentenceReading(of: text, words: words))
    }

    /// One keyboard insertion: the inserted text with its words and reading, and the native-language
    /// text typed to find it, as the example.
    public static func occasion(inserting text: String, typed: String, language: any LearningLanguage,
                                at date: Date = .now) -> NewOccasion {
        let (words, reading) = prepare(text, language: language)
        return NewOccasion(text: text, reading: reading, translation: typed,
                           cropJPEG: nil, origin: .keyboard, capturedAt: date, words: words)
    }
}
