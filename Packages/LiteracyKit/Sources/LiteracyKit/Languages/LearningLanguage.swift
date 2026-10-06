import Foundation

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

/// Everything that differs between languages the app can teach. Code outside a conformer
/// must not make language-specific decisions (005-language-selection FR-005, SC-003).
public protocol LearningLanguage: Sendable {
    /// BCP-47 id, stored with each saved word.
    var id: String { get }
    var locale: Locale.Language { get }
    /// BCP-47 tag of the voice that reads this language aloud (010-speak-words FR-005, FR-009).
    var speechLanguage: String { get }
    /// English, whatever the phone's language (005-language-selection FR-010).
    var displayName: String { get }
    /// Passed to Vision, before the native language.
    var recognitionLanguages: [Locale.Language] { get }
    /// The language the dictionary's definitions are written in.
    var definitionLanguage: Locale.Language { get }
    /// Licence notice for the bundled dictionary, shown in About.
    var dictionaryAttribution: String { get }
    /// Placeholder for To Learn search, naming what `matches` searches.
    var searchPrompt: String { get }
    /// A short phrase to translate when warming up the model.
    var sampleText: String { get }
    var segmenter: any WordSegmenting { get }
    /// Passages the recognizer is less sure of than this are rejected (008-recognition-quality FR-002).
    var minimumRecognitionConfidence: Float { get }
    /// Whether a recognized line is worth showing as a passage.
    func containsLearnableText(_ text: String) -> Bool
    /// Whether a word may be saved to To Learn.
    func isLearnable(_ word: WordToken) -> Bool
    /// To Learn search: `query` against a word and its readings.
    func matches(query: String, text: String, readings: [Reading]) -> Bool
    /// A short translation of `text` from the dictionary, when it is exactly one dictionary word and
    /// the definitions are written in `native` (001-screenshot-translate-and-capture FR-042); else nil.
    func gloss(for text: String, native: Locale.Language) -> String?
    /// Words of this language whose definitions match `meaning` (written in `definitionLanguage`),
    /// best first, at most `limit` (004-keyboard-translate-and-capture FR-006, FR-007).
    func words(meaning: String, limit: Int) -> [WordToken]
    /// How a whole passage is read (pinyin for Chinese), from its segmented words; nil when the
    /// language has no separate reading system.
    func sentenceReading(of text: String, words: [WordToken]) -> String?
    /// Whether the language can be typed by its reading aid (pinyin for Chinese), so the keyboard opens
    /// in typing mode (004-keyboard-translate-and-capture FR-039).
    var typesByReading: Bool { get }
    /// The language's mark for a punctuation key on the keyboard (`，` for `,`), or nil to insert the key
    /// as it is (FR-045).
    func punctuation(for key: String) -> String?
}

extension LearningLanguage {
    public var typesByReading: Bool { false }
    public func punctuation(for key: String) -> String? { nil }
}

/// The languages the app can teach.
public enum LearningLanguages {
    public enum Error: Swift.Error { case unsupported(String) }

    public static let supported = ["zh-Hans"]
    public static let defaultID = "zh-Hans"

    /// `dictionary` is the bundled database file (`DictionaryFile`, `BundledDictionary`).
    public static func load(_ id: String, dictionary: URL) throws -> any LearningLanguage {
        switch id {
        case "zh-Hans": try SimplifiedChinese(dictionaryAt: dictionary)
        default: throw Error.unsupported(id)
        }
    }
}
