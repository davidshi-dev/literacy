import Foundation

/// Files a word report (008-recognition-quality US3): applies its fix to To Learn at once (FR-014–FR-017), then
/// saves it as a report of kind `word` with its image (FR-012, FR-013). The word sheet and To Learn
/// both use this; neither changes the store itself.
@MainActor
public struct WordReporter {
    public enum Error: Swift.Error, Equatable {
        /// Misread needs the corrected characters, split the corrected words (FR-011).
        case missingCorrection
        /// A corrected split must use exactly the characters that were split.
        case splitChangesCharacters
        /// Only reading/meaning can be reported without a screen sighting (e.g. a keyboard one).
        case needsScreenSighting
    }

    private let store: VocabularyStore
    private let feedback: FeedbackStore
    private let language: any LearningLanguage
    private let native: String

    public init(store: VocabularyStore, feedback: FeedbackStore, language: any LearningLanguage, native: String) {
        self.store = store
        self.feedback = feedback
        self.language = language
        self.native = native
    }

    /// `occasion`: the sighting being reported, nil for one without a screen image. `image`: the
    /// capture's original screen or the sighting's crop, saved as PNG (encoded here, off the main actor). Throws before changing
    /// anything if the report is incomplete. From a capture, `passages` and `translatedView` are the
    /// rest of what every report carries then (006-error-and-feature-reports FR-005).
    public func file(_ report: WordReport, occasion: UUID?, image: ReportImage?, appVersion: String,
                     telemetry: [TelemetrySnapshotEntry]?, passages: [CapturedPassage]? = nil,
                     translatedView: ReportImage? = nil) async throws {
        let report = try check(report, occasion: occasion)
        let corrected = words(in: report)

        if let occasion {
            switch report.mistake {
            case .notText:
                try store.removeOccasion(occasion)
            case .misread:
                let text = report.correctedText ?? ""
                try store.replaceText(occasion: occasion, with: text, words: corrected,
                                      reading: language.sentenceReading(of: text, words: corrected),
                                      language: language.id, native: native)
            case .split:
                let split = report.correctedSplit ?? []
                let tokens = language.segmenter.tokens(split)
                try store.correct(occasion: occasion, removing: report.split.filter { !split.contains($0) },
                                  adding: tokens.filter { !report.split.contains($0.text) },
                                  reading: language.sentenceReading(of: report.passageText, words: tokens),
                                  language: language.id, native: native)
            case .meaning:
                break
            }
        }

        var saved = FeedbackReport(kind: .word, description: Self.describe(report), expected: nil,
                                   screen: report.source == .capture ? "Word sheet" : "To Learn",
                                   appVersion: appVersion, telemetry: telemetry)
        saved.word = report
        saved.passages = passages
        try await feedback.add(saved, attachment: image, translatedView: translatedView)
    }

    /// The report as it will be filed, or why it can't be: lets a screen catch a mistake before it
    /// closes, since filing may delete the word it shows. A misread correction with nothing
    /// learnable in it becomes not text.
    public func check(_ report: WordReport, occasion: UUID?) throws -> WordReport {
        var report = report
        if report.mistake != .meaning && occasion == nil { throw Error.needsScreenSighting }
        switch report.mistake {
        case .misread:
            guard let text = report.correctedText, !text.isEmpty else { throw Error.missingCorrection }
            if words(in: report).isEmpty { report.mistake = .notText }
        case .split:
            guard let split = report.correctedSplit, !split.isEmpty else { throw Error.missingCorrection }
            guard split.joined() == report.split.joined() else { throw Error.splitChangesCharacters }
        case .notText, .meaning:
            break
        }
        return report
    }

    /// The words a report leaves the passage with, as collection would find them.
    public func words(in report: WordReport) -> [WordToken] {
        switch report.mistake {
        case .notText: []
        case .misread: language.segmenter.words(in: report.correctedText ?? "").filter(language.isLearnable)
        case .split: language.segmenter.tokens(report.correctedSplit ?? [])
        case .meaning: language.segmenter.tokens(report.split)
        }
    }

    /// e.g. "Misread: 今天大气 → 今天天气"; the report's one-line description.
    static func describe(_ report: WordReport) -> String {
        switch report.mistake {
        case .notText: "Not text: \(report.word)"
        case .misread: "Misread: \(report.passageText) → \(report.correctedText ?? "")"
        case .split: "Wrong split: \(report.split.joined(separator: " ")) → \((report.correctedSplit ?? []).joined(separator: " "))"
        case .meaning: "Reading/meaning: \(report.word)" + (report.note.map { " — \($0)" } ?? "")
        }
    }
}
