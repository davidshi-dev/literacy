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

    /// The translated view as it was when this sheet opened.
    private let translatedView: ReportImage?

    init(passage: Passage, capture: CaptureSession, services: AppServices, translatedView: ReportImage?) {
        self.passage = passage
        self.capture = capture
        self.services = services
        self.translatedView = translatedView
        tokens = capture.tokens[passage.id] ?? capture.language.segmenter.words(in: passage.text)
        refresh()
    }

    /// Corrections and deleting the passage move stored sightings, so they wait until the screen has been collected.
    var canCorrect: Bool { capture.summary != nil }

    func remove() { capture.removePassage(passage.id) }

    func merge(at index: Int) {
        services.events.record(UsageEvents.passageMerged.name)
        apply(capture.language.segmenter.merge(tokens, at: index))
    }

    func split(at index: Int) {
        services.events.record(UsageEvents.passageSplit.name)
        apply(capture.language.segmenter.split(tokens, at: index))
    }

    /// Moves this passage's sightings from words that disappeared to words that appeared, sentence by sentence.
    private func apply(_ corrected: [WordToken]) {
        do {
            try capture.correct(passage, to: corrected)
            tokens = corrected
            refresh()
        } catch CaptureSession.CorrectionError.acrossSentences {
            self.error = "Words from two sentences can't be merged."
        } catch {
            self.error = "Couldn't update: \(error.localizedDescription)"
        }
    }

    var reporter: WordReporter {
        WordReporter(store: services.store, feedback: .group, language: capture.language, native: capture.native)
    }

    /// A word report on `token`, with the capture's original screen: what the
    /// recognizer saw, not the translated overlay (008-recognition-quality research R6). The report is about the
    /// word's sentence. Before collection finishes there is no stored sighting yet, so only
    /// reading/meaning can be reported.
    func reportDraft(for token: WordToken) -> WordReportDraft {
        let sentence = capture.sentence(containing: token.text, in: passage.id)
        let text = sentence?.text ?? passage.text
        let split = (sentence?.words ?? tokens).map(\.text)
        return WordReportDraft(opening: token.text, passageText: text, split: split,
                        occasion: canCorrect ? sentence?.id ?? passage.id : nil, image: capture.image.map(ReportImage.pixels),
                        numbers: capture.record(for: passage.id), source: .capture,
                        languagePairID: capture.telemetry.languagePairID)
    }

    /// Files the report, then shows the passage's words as they now are in To Learn.
    func file(_ report: WordReport, occasion: UUID?, image: ReportImage?) async {
        do {
            try await reporter.file(report, occasion: occasion, image: image, appVersion: AppVersion.current,
                                    telemetry: await TelemetryWriter.app.recent(10),
                              passages: capture.reportContent().passages, translatedView: translatedView)
            AppServices.shared.reportChanged()
            if let occasion {
                capture.update(occasion, in: passage.id, text: report.correctedText, words: reporter.words(in: report))
            }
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
