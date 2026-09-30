import Foundation
import LiteracyKit
import Observation

@MainActor @Observable
final class WordSheetModel {
    let passage: Passage
    private(set) var tokens: [WordToken]
    /// Sighting count per collected word; absent = not collected (no dictionary entry).
    private(set) var counts: [String: Int] = [:]
    private(set) var error: String?

    private let capture: CaptureSession
    private let services: AppServices

    /// The translated view as it was when this sheet opened (006-error-and-feature-reports FR-005).
    private let translatedView: Data?

    init(passage: Passage, capture: CaptureSession, services: AppServices, translatedView: Data?) {
        self.passage = passage
        self.capture = capture
        self.services = services
        self.translatedView = translatedView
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
    /// (001-screenshot-translate-and-capture FR-029). Set difference, so a word still elsewhere in the passage keeps its sighting.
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

    var reporter: WordReporter {
        WordReporter(store: services.store, feedback: .app, language: capture.language, native: capture.native)
    }

    /// A word report on `token` (008-recognition-quality US3), with the capture's original screen: what the
    /// recognizer saw, not the translated overlay (008-recognition-quality research R6). Before collection finishes there
    /// is no stored sighting yet, so only reading/meaning can be reported.
    func reportDraft(for token: WordToken) -> WordReportDraft {
        WordReportDraft(word: token.text, passageText: passage.text, split: tokens.map(\.text),
                        occasion: canCorrect ? passage.id : nil, image: capture.image.flatMap(Crop.png),
                        numbers: capture.record(for: passage.id), source: .capture,
                        languagePairID: capture.telemetry.languagePairID)
    }

    /// Files the report, then shows the passage's words as they now are in To Learn.
    func file(_ report: WordReport, occasion: UUID?, image: Data?) {
        TelemetryWriter.app.flush()
        do {
            try reporter.file(report, occasion: occasion, image: image, appVersion: AppVersion.current,
                              telemetry: try? TelemetryStore.app.recent(10),
                              passages: capture.reportContent().passages, translatedView: translatedView)
            let words = reporter.words(in: report)
            tokens = words
            capture.tokens[passage.id] = words
            refresh()
        } catch {
            self.error = "Couldn't report: \(error.localizedDescription)"
        }
    }

    /// Re-reads tokens and counts, e.g. when collection finishes while the sheet is open.
    func refresh() {
        if let collected = capture.tokens[passage.id] { tokens = collected }
        counts = (try? services.store.sightingCounts(for: tokens.map(\.text), language: capture.language.id,
                                                             native: capture.native)) ?? [:]
    }
}
