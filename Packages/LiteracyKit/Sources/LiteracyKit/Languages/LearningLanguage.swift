import Foundation
import NaturalLanguage

/// Splits text into dictionary words and applies the user's merge/split corrections.
public protocol WordSegmenting: Sendable {
    /// Learnable words only, in order.
    func words(in text: String) -> [WordToken]
    /// Tokens for the given words with dictionary readings attached.
    func tokens(_ words: [String]) -> [WordToken]
    /// Joins the token at `index` with the next one. No-op at the last index.
    func merge(_ tokens: [WordToken], at index: Int) -> [WordToken]
    /// Breaks the token at `index` into single characters.
    func split(_ tokens: [WordToken], at index: Int) -> [WordToken]
}

extension Segmenter: WordSegmenting {}

/// A word of a language's learning order and its place in it (from 1).
public struct RankedWord: Sendable {
    public let rank: Int
    public let word: WordToken

    public init(rank: Int, word: WordToken) {
        self.rank = rank
        self.word = word
    }
}

/// Everything that differs between languages the app can teach. Code outside a conformer
/// must not make language-specific decisions.
public protocol LearningLanguage: Sendable {
    /// BCP-47 id, stored with each saved word.
    var id: String { get }
    var locale: Locale.Language { get }
    /// BCP-47 tag of the voice that reads this language aloud.
    var speechLanguage: String { get }
    /// English, whatever the phone's language.
    var displayName: String { get }
    /// Passed to Vision, before the native language.
    var recognitionLanguages: [Locale.Language] { get }
    /// The language the dictionary's definitions are written in.
    var definitionLanguage: Locale.Language { get }
    /// The licence notices of the data bundled for this language, shown in About, one section each.
    var credits: [LicenceCredit] { get }
    /// Placeholder for To Learn search, naming what `matches` searches.
    var searchPrompt: String { get }
    /// A short phrase to translate when warming up the model.
    var sampleText: String { get }
    var segmenter: any WordSegmenting { get }
    /// Passages the recognizer is less sure of than this are rejected.
    var minimumRecognitionConfidence: Float { get }
    /// Whether a recognized line is worth showing as a passage.
    func containsLearnableText(_ text: String) -> Bool
    /// Whether a word may be saved to To Learn.
    func isLearnable(_ word: WordToken) -> Bool
    /// To Learn search: `query` against a word and its readings.
    func matches(query: String, text: String, readings: [Reading]) -> Bool
    /// A short translation of `text` from the dictionary, when it is exactly one dictionary word and
    /// the definitions are written in `native`; else nil.
    func gloss(for text: String, native: Locale.Language) -> String?
    /// Words of this language whose definitions match `meaning` (written in `definitionLanguage`),
    /// best first, at most `limit`.
    func words(meaning: String, limit: Int) -> [WordToken]
    /// The language's most common learnable words, commonest first, at most `limit`, none of `excluding`.
    func commonWords(limit: Int, excluding: Set<String>) -> [WordToken]
    /// Up to `limit` learnable words of the language's learning order (lowest level first, then most common) after
    /// rank `rank`, with their ranks. Words it cannot teach, and words `skipping` names, are skipped and do not count.
    /// `skipping` is asked of each batch of words, before any reading is looked up.
    /// An error from `skipping` stops the walk and is rethrown. Empty past the end, or if the language has no order.
    func learnableWords(after rank: Int, limit: Int,
                        skipping: ([String]) throws -> Set<String>) rethrows -> [RankedWord]
    /// Checks a typed reading (pinyin for Chinese) against a word's readings. Nil if the language has no
    /// reading aid, so reading cards are not offered.
    func checkReading(_ typed: String, readings: [Reading]) -> ReadingCheck?
    /// How a whole passage is read (pinyin for Chinese), from its segmented words. Nil if the
    /// language has no separate reading system.
    func sentenceReading(of text: String, words: [WordToken]) -> String?
    /// Whether the language can be typed by its reading aid (pinyin for Chinese), so the keyboard opens in typing mode.
    var typesByReading: Bool { get }
    /// What the language calls its reading aid, for a card that asks for a sentence in it ("pinyin"). Nil if it has none.
    var readingAidName: String? { get }
    /// The language's mark for a punctuation key on the keyboard (`，` for `,`), or nil to insert the key
    /// as it is.
    func punctuation(for key: String) -> String?
    /// Between the text of two lines of one paragraph: empty for a language written without spaces.
    var lineSeparator: String { get }
    /// `text` split into its sentences, in order, each with its closing punctuation.
    func sentences(in text: String) -> [String]
    /// The level of each of `words` that is on the language's level list (HSK for Chinese), in one batch.
    /// A word beyond the list is absent. Empty if the language has no list.
    func levels(of words: [String]) -> [String: Int]
    /// The themes of the language's own theme list, in list order. Empty if it has none.
    var themeNames: [String] { get }
    /// The themes of each of `words` that is in one, in one batch (a word may be in several). A word in none is
    /// absent. Empty if the language has no theme list. Like `levels(of:)`, call it off the main actor.
    func themes(of words: [String]) -> [String: [String]]
    /// What to show for a level (`nil` is beyond the list). Nil if the language has no list.
    func levelLabel(_ level: Int?) -> String?
    /// The levels the owner can start from, lowest first (their labels are `levelLabel`). Empty if the language has no list.
    var startLevels: [Int] { get }
    /// How common a sentence's words are (higher is more common) and how many it has. Nil if it has no words
    /// or the language has no frequencies.
    func sentenceScore(_ text: String) -> SentenceScore?
    /// The score an ordinary sentence with as many words reaches in 95% of cases (the build's 5th percentile of
    /// its corpus, per word count). Nil if none was recorded. Then no sentence is good.
    var goodSentenceLines: SentenceLines? { get }
    /// Up to `limit` good sentences of the language's bundled corpus that hold `word` as a word, best score first.
    /// Empty when it has none or the language has no corpus.
    func exampleSentences(containing word: String, limit: Int) -> [String]
    /// Each character of `word` with how it is built from parts, nil for one with no breakdown known. Nil if the
    /// language has no breakdowns, so screens show nothing.
    func breakdown(of word: String) -> [(character: String, breakdown: CharacterBreakdown?)]?
    /// What the language's script is called in a prompt about learning it ("Chinese characters").
    var writingSystemName: String { get }
    /// Whether `scalar` belongs to the language's script.
    func isWritten(_ scalar: Unicode.Scalar) -> Bool
    /// The line from a character's parts to its meaning and sound, nil when it has no breakdown.
    func breakdownLine(of character: String) -> String?
}

extension LearningLanguage {
    public func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] { [] }
    public func learnableWords(after rank: Int, limit: Int,
                                      skipping: ([String]) throws -> Set<String>) rethrows -> [RankedWord] { [] }
    public func checkReading(_ typed: String, readings: [Reading]) -> ReadingCheck? { nil }
    public var typesByReading: Bool { false }
    public var readingAidName: String? { nil }
    public func levels(of words: [String]) -> [String: Int] { [:] }
    public var themeNames: [String] { [] }
    public func themes(of words: [String]) -> [String: [String]] { [:] }
    public func levelLabel(_ level: Int?) -> String? { nil }
    public var startLevels: [Int] { [] }
    public func sentenceScore(_ text: String) -> SentenceScore? { nil }
    public var goodSentenceLines: SentenceLines? { nil }
    public func exampleSentences(containing word: String, limit: Int) -> [String] { [] }
    public func breakdown(of word: String) -> [(character: String, breakdown: CharacterBreakdown?)]? { nil }
    public func breakdownLine(of character: String) -> String? { nil }
    public var writingSystemName: String { displayName }
    public func isWritten(_ scalar: Unicode.Scalar) -> Bool { false }

    /// The score of `text` if it is as common as an ordinary sentence of its length: at or above the line for its
    /// word count. Nil if it has no score or no line is recorded, so never without lines.
    public func goodSentenceScore(_ text: String) -> Double? {
        guard let lines = goodSentenceLines, let score = sentenceScore(text),
              score.value >= lines.line(forWords: score.words) else { return nil }
        return score.value
    }

    public func punctuation(for key: String) -> String? { nil }

    public var lineSeparator: String { " " }

    public func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        tokenizer.setLanguage(NLLanguage(locale.languageCode?.identifier ?? "und"))
        return tokenizer.tokens(for: text.startIndex..<text.endIndex)
            .map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

/// How common a sentence's words are, and how many it has (research R8).
public struct SentenceScore: Equatable, Sendable {
    public let words: Int
    /// The mean of log(frequency + 1) over its words; a word with no frequency counts 0.
    public let value: Double
    public init(words: Int, value: Double) { self.words = words; self.value = value }
}

/// The pass lines for good example sentences (research R8), drawn from a corpus of ordinary sentences, not set by hand.
/// Sentences of different length score differently, so each word count has its own line: the 5th percentile of the
/// corpus sentences with that many words.
public struct SentenceLines: Equatable, Sendable {
    /// The share of ordinary sentences that pass.
    static let passing = 0.95
    /// A word count has a line only if the corpus has this many sentences of it.
    public static let bucketSize = 100

    /// `lines[n - 1]` is the line for sentences of `n` words. The last one serves every longer sentence.
    public let lines: [Double]

    /// From the corpus's scores: one line per word count 1, 2, ... while the corpus has at least `bucketSize`
    /// sentences of that count. Nil if it lacks that many even for one word.
    public init?(of scores: [SentenceScore]) {
        let byWords = Dictionary(grouping: scores, by: \.words)
        var lines: [Double] = []
        while let bucket = byWords[lines.count + 1], bucket.count >= Self.bucketSize {
            let sorted = bucket.map(\.value).sorted()
            lines.append(sorted[Int(Double(sorted.count) * (1 - Self.passing))])
        }
        guard !lines.isEmpty else { return nil }
        self.lines = lines
    }

    /// From the stored form (a JSON array of numbers). Nil if it is not one or is empty.
    public init?(json: String) {
        guard let lines = try? JSONDecoder().decode([Double].self, from: Data(json.utf8)), !lines.isEmpty else { return nil }
        self.lines = lines
    }

    public var json: String { "[" + lines.map { "\($0)" }.joined(separator: ",") + "]" }

    /// The line for a sentence of `words` words (at least one).
    public func line(forWords words: Int) -> Double { lines[min(max(words, 1), lines.count) - 1] }
}

/// The languages the app can teach.
public enum LearningLanguages {
    public enum Error: Swift.Error { case unsupported(String) }

    public static let supported = ["zh-Hans"]
    public static let defaultID = "zh-Hans"

    /// `dictionary` is the bundled database file. `sentences` is the bundled sentence bank, if any
    /// (`DictionaryFile`, `BundledDictionary`).
    public static func load(_ id: String, dictionary: URL, sentences: URL? = nil) throws -> any LearningLanguage {
        switch id {
        case "zh-Hans": try SimplifiedChinese(dictionaryAt: dictionary, sentencesAt: sentences)
        default: throw Error.unsupported(id)
        }
    }
}

extension LearningLanguage {
    /// The reading aid (pinyin for Chinese) over every word of `text`. The word `except` (a hint's highlighted word) stays as its characters.
    /// Segmenting and lookups are synchronous: call it off the main actor.
    public func readingAid(of text: String, except word: String? = nil) -> String? {
        let tokens = segmenter.words(in: text).map { $0.text == word ? WordToken(text: word!, readings: []) : $0 }
        return sentenceReading(of: text, words: tokens)
    }
}
