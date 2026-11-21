import Foundation

/// Where a word was met, as the chooser reads it.
struct Sighting: Sendable {
    let text: String
    let translation: String?
    let capturedAt: Date
    /// The stored sighting, so the crop of the one sentence on screen can be fetched alone.
    let id: UUID
}

/// A good sentence, and the sighting that it is all of (its crop and translation belong to the sentence only then).
struct ChosenSentence: Sendable {
    let text: String
    let wholeSighting: Sighting?
    /// The sighting that the sentence was cut from, whole or not. Deleting the sentence removes this sighting.
    let sightingID: UUID
}

/// Chooses the sentences that a read card can show for a word (research R8 and R9). It has no side effects.
/// The language cuts, scores and draws the line.
struct ReadSentenceChooser {
    let language: any LearningLanguage

    /// The word's good sentences, best score first, and the newest first for equal scores. Each sighting is cut into
    /// sentences. A sentence has the word only as a word that the segmenter finds (not as part of another word). The sighting is kept
    /// only if the sentence is all of it. A sentence that was met twice counts once.
    func goodSentences(holding word: String, in sightings: [Sighting]) -> [ChosenSentence] {
        var seen = Set<String>()
        var found: [(chosen: ChosenSentence, score: Double, at: Date)] = []
        for sighting in sightings.sorted(by: { $0.capturedAt > $1.capturedAt }) {
            let sentences = language.sentences(in: sighting.text)
            for sentence in sentences where sentence.contains(word) && !seen.contains(sentence) {
                guard language.segmenter.words(in: sentence).contains(where: { $0.text == word }),
                      let score = language.goodSentenceScore(sentence) else { continue }
                seen.insert(sentence)
                found.append((ChosenSentence(text: sentence, wholeSighting: sentences.count == 1 ? sighting : nil,
                                             sightingID: sighting.id),
                              score, sighting.capturedAt))
            }
        }
        return found.sorted { ($0.score, $0.at) > ($1.score, $1.at) }.map(\.chosen)
    }
}
