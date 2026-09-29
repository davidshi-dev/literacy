import Foundation

/// A word the user says was read or split wrongly (008-recognition-quality US3, FR-010–FR-012). Kept with the
/// report so the backtest (US4) can replay it; `word`, `passageText` and `split` are as captured.
public struct WordReport: Codable, Sendable, Hashable {
    public enum Mistake: String, Codable, CaseIterable, Sendable {
        /// A glyph in a picture was read as text.
        case notText
        /// The characters were read wrongly; `correctedText` holds the right passage text.
        case misread
        /// The characters are right but the words aren't; `correctedSplit` holds the right words.
        case split
        /// The reading or meaning is wrong; `note` says how.
        case meaning
    }

    /// Where the report was filed: a capture carries its full screen, To Learn only a crop.
    public enum Source: String, Codable, Sendable { case capture, toLearn }

    public var mistake: Mistake
    public let word: String
    public let passageText: String
    public let split: [String]
    public var correctedText: String?
    public var correctedSplit: [String]?
    public var note: String?
    /// The passage's picture-filter numbers (FR-007), known only from a capture.
    public let numbers: PassageRecord?
    public let languagePairID: String
    public let source: Source

    public init(mistake: Mistake, word: String, passageText: String, split: [String], correctedText: String? = nil,
                correctedSplit: [String]? = nil, note: String? = nil, numbers: PassageRecord? = nil,
                languagePairID: String, source: Source) {
        self.mistake = mistake
        self.word = word
        self.passageText = passageText
        self.split = split
        self.correctedText = correctedText
        self.correctedSplit = correctedSplit
        self.note = note
        self.numbers = numbers
        self.languagePairID = languagePairID
        self.source = source
    }
}
