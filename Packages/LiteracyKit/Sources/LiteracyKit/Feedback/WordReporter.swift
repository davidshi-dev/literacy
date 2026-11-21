import Foundation

/// Files a word report. It applies the fix to To Learn at once, then saves a report of kind `word` with its image.
/// The word sheet and To Learn both use it. Neither changes the store itself.
@MainActor
public struct WordReporter {
    public enum Error: Swift.Error, Equatable {
        /// Misread needs the corrected characters, split the corrected words.
        case missingCorrection
        /// A corrected split must use exactly the characters that were split.
        case splitChangesCharacters
        /// Only reading or meaning can be reported without a screen sighting (for example, from the keyboard).
        case needsScreenSighting
        /// A report names at least one picked word.
        case noWordPicked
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

    /// `occasion`: the sighting being reported. Nil for one without a screen image. `image`: the
    /// capture's original screen or the sighting's crop, saved as PNG (encoded here, off the main actor).
    /// Throws before it changes anything if the report is incomplete. From a capture, `passages` and `translatedView` are the
    /// rest of what every report carries.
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
                                   screen: Self.screen(report.source),
                                   appVersion: appVersion, telemetry: telemetry)
        saved.word = report
        saved.passages = passages
        try await feedback.add(saved, attachment: image, translatedView: translatedView)
    }

    /// The report as it will be filed, or why it cannot be. A screen uses it to catch a mistake before it
    /// closes, because filing can delete the word the screen shows. A misread correction with nothing
    /// learnable in it becomes not text.
    public func check(_ report: WordReport, occasion: UUID?) throws -> WordReport {
        var report = report
        if report.words.isEmpty { throw Error.noWordPicked }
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

    private static func screen(_ source: WordReport.Source) -> String {
        switch source {
        case .capture: "Word sheet"
        case .toLearn: "To Learn"
        case .practice: "Practice"
        }
    }

    /// For example "Misread: 今天大气 → 今天天气". The report's one-line description.
    static func describe(_ report: WordReport) -> String {
        switch report.mistake {
        case .notText: "Not text: \(report.words.joined(separator: ", "))"
        case .misread: "Misread: \(report.passageText) → \(report.correctedText ?? "")"
        case .split: "Wrong split: \(report.split.joined(separator: " ")) → \((report.correctedSplit ?? []).joined(separator: " "))"
        case .meaning: "Reading/meaning: \(report.words.joined(separator: ", "))" + (report.note.map { " — \($0)" } ?? "")
        }
    }
}
