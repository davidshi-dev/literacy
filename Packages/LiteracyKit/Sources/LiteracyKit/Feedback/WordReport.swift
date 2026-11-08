import Foundation

/// A word the user says was read or split wrongly. Kept with the
/// report so the backtest can replay it; `word`, `passageText` and `split` are as captured.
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

    /// Where the report was filed: a capture carries its full screen, To Learn and practice only a crop.
    public enum Source: String, Codable, Sendable { case capture, toLearn, practice }

    public var mistake: Mistake
    /// The words the user picked, in passage order; never empty. Older reports hold one `word`.
    public let words: [String]
    public let passageText: String
    public let split: [String]
    public var correctedText: String?
    public var correctedSplit: [String]?
    public var note: String?
    /// The passage's picture-filter numbers, known only from a capture.
    public let numbers: PassageRecord?
    public let languagePairID: String
    public let source: Source

    public init(mistake: Mistake, words: [String], passageText: String, split: [String], correctedText: String? = nil,
                correctedSplit: [String]? = nil, note: String? = nil, numbers: PassageRecord? = nil,
                languagePairID: String, source: Source) {
        self.mistake = mistake
        self.words = words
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

extension WordReport {
    private enum CodingKeys: String, CodingKey {
        case mistake, word, words, passageText, split, correctedText, correctedSplit, note, numbers, languagePairID, source
    }

    /// A report filed before several words could be picked has one `word` and no `words`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let words = try c.decodeIfPresent([String].self, forKey: .words)
        let oldWord = try c.decodeIfPresent(String.self, forKey: .word)
        self.init(mistake: try c.decode(Mistake.self, forKey: .mistake), words: words ?? oldWord.map { [$0] } ?? [],
                  passageText: try c.decode(String.self, forKey: .passageText), split: try c.decode([String].self, forKey: .split),
                  correctedText: try c.decodeIfPresent(String.self, forKey: .correctedText),
                  correctedSplit: try c.decodeIfPresent([String].self, forKey: .correctedSplit),
                  note: try c.decodeIfPresent(String.self, forKey: .note),
                  numbers: try c.decodeIfPresent(PassageRecord.self, forKey: .numbers),
                  languagePairID: try c.decode(String.self, forKey: .languagePairID), source: try c.decode(Source.self, forKey: .source))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mistake, forKey: .mistake)
        try c.encode(words, forKey: .words)
        try c.encode(passageText, forKey: .passageText)
        try c.encode(split, forKey: .split)
        try c.encodeIfPresent(correctedText, forKey: .correctedText)
        try c.encodeIfPresent(correctedSplit, forKey: .correctedSplit)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(numbers, forKey: .numbers)
        try c.encode(languagePairID, forKey: .languagePairID)
        try c.encode(source, forKey: .source)
    }
}

extension WordReport {
    /// What the server takes for the picked words (`server/src/reportLimits.ts`: `pickedItems`, `pickedUnits`, `word`),
    /// counted in UTF-16 units.
    public static let maxPickedWords = 100
    public static let maxPickedUnits = 1000
    public static let maxWordUnits = 100

    /// Whether `word` may join the picked words without the report going over what the server takes.
    public static func canPick(_ word: String, among picked: [String]) -> Bool {
        word.utf16.count <= maxWordUnits && picked.count < maxPickedWords
            && picked.reduce(word.utf16.count) { $0 + $1.utf16.count } <= maxPickedUnits
    }
}
