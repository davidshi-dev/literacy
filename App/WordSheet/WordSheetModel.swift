import LiteracyKit
import Observation

@MainActor @Observable
final class WordSheetModel {
    let passage: Passage
    private(set) var tokens: [WordToken]
    /// Sighting count per collected word; absent = not collected (no dictionary entry).
    private(set) var counts: [String: Int] = [:]
    private(set) var error: String?

    private let capture: CaptureViewModel
    private let services: AppServices

    init(passage: Passage, capture: CaptureViewModel, services: AppServices) {
        self.passage = passage
        self.capture = capture
        self.services = services
        tokens = capture.tokens[passage.id] ?? capture.language.segmenter.words(in: passage.text)
        refresh()
    }

    /// Corrections move stored sightings, so they wait until the screen has been collected.
    var canCorrect: Bool { capture.summary != nil }

    func merge(at index: Int) {
        apply(capture.language.segmenter.merge(tokens, at: index))
    }

    func split(at index: Int) {
        apply(capture.language.segmenter.split(tokens, at: index))
    }

    /// Moves this passage's sightings from words that disappeared to words that appeared
    /// (spec FR-008). Set difference, so a word still elsewhere in the passage keeps its sighting.
    private func apply(_ corrected: [WordToken]) {
        let before = Set(tokens.map(\.text))
        let after = Set(corrected.map(\.text))
        var added = Set<String>()
        let adding = corrected.filter { !before.contains($0.text) && added.insert($0.text).inserted }
        do {
            try services.store.correct(occasion: passage.id, removing: Array(before.subtracting(after)), adding: adding,
                                       reading: capture.language.sentenceReading(of: passage.text, words: corrected),
                                       language: capture.language.id, native: capture.native)
            tokens = corrected
            capture.tokens[passage.id] = corrected
            refresh()
        } catch {
            self.error = "Couldn't update: \(error.localizedDescription)"
        }
    }

    /// Re-reads tokens and counts, e.g. when collection finishes while the sheet is open.
    func refresh() {
        if let collected = capture.tokens[passage.id] { tokens = collected }
        counts = (try? services.store.sightingCounts(for: tokens.map(\.text), language: capture.language.id,
                                                             native: capture.native)) ?? [:]
    }
}
