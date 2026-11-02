import Foundation

/// Where a word was met, as the chooser reads it.
struct Sighting: Sendable {
    let text: String
    let translation: String?
    let cropJPEG: Data?
    let capturedAt: Date
}

/// Chooses the sentences a read card can show for a word (011-word-practice, Story 2, research R8 and R9). Pure:
/// the language cuts, scores and draws the line.
struct ReadSentenceChooser {
    let language: any LearningLanguage

    /// The word's good sentences, best score first and the newest first among equals. Each sighting is cut to its
    /// sentences; one holds the word only as a word the segmenter finds (not as part of another). The translation
    /// and crop are kept only when the sentence is the whole sighting. A sentence met twice counts once.
    func goodSentences(holding word: String, in sightings: [Sighting]) -> [PracticePassage] {
        var seen = Set<String>()
        var found: [(passage: PracticePassage, score: Double, at: Date)] = []
        for sighting in sightings.sorted(by: { $0.capturedAt > $1.capturedAt }) {
            let sentences = language.sentences(in: sighting.text)
            for sentence in sentences where sentence.contains(word) && !seen.contains(sentence) {
                guard language.segmenter.words(in: sentence).contains(where: { $0.text == word }),
                      let score = language.goodSentenceScore(sentence) else { continue }
                seen.insert(sentence)
                let whole = sentences.count == 1
                found.append((PracticePassage(text: sentence, translation: whole ? sighting.translation : nil,
                                              cropJPEG: whole ? sighting.cropJPEG : nil), score, sighting.capturedAt))
            }
        }
        return found.sorted { ($0.score, $0.at) > ($1.score, $1.at) }.map(\.passage)
    }
}
