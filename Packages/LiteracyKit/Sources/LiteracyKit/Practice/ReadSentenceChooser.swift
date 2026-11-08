import Foundation

/// Where a word was met, or a sentence the user wrote and knew (no stored id: a sighting's crop and removal do not apply
/// to it), as the chooser reads it.
struct Sighting: Sendable {
    let text: String
    let translation: String?
    let capturedAt: Date
    /// The stored sighting, so the crop of the one sentence shown can be fetched alone; nil for the user's own sentence.
    let id: UUID?
}

/// A good sentence, and the sighting it is the whole of (its crop and translation belong to the sentence only then).
struct ChosenSentence: Sendable {
    let text: String
    let wholeSighting: Sighting?
    /// The sighting the sentence was cut from, whole or not: what deleting the sentence removes (001 Story 12). Nil
    /// for the user's own sentence, which is deleted from the word's detail.
    let sightingID: UUID?
}

/// Chooses the sentences a read card can show for a word (011-word-practice, Story 2, research R8 and R9). Pure:
/// the language cuts, scores and draws the line.
struct ReadSentenceChooser {
    let language: any LearningLanguage

    /// The word's good sentences, best score first and the newest first among equals. Each sighting is cut to its
    /// sentences; one holds the word only as a word the segmenter finds (not as part of another). The sighting is kept
    /// only when the sentence is the whole of it. A sentence met twice counts once.
    func goodSentences(holding word: String, in sightings: [Sighting]) -> [ChosenSentence] {
        var seen = Set<String>()
        var found: [(chosen: ChosenSentence, score: Double, at: Date)] = []
        for sighting in sightings.sorted(by: { $0.capturedAt > $1.capturedAt }) {
            let sentences = language.sentences(in: sighting.text)
            for sentence in sentences where sentence.contains(word) && !seen.contains(sentence) {
                guard language.segmenter.words(in: sentence).contains(where: { $0.text == word }),
                      let score = language.goodSentenceScore(sentence) else { continue }
                seen.insert(sentence)
                found.append((ChosenSentence(text: sentence, wholeSighting: sentences.count == 1 && sighting.id != nil ? sighting : nil,
                                             sightingID: sighting.id),
                              score, sighting.capturedAt))
            }
        }
        return found.sorted { ($0.score, $0.at) > ($1.score, $1.at) }.map(\.chosen)
    }
}
