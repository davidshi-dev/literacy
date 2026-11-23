public struct Reading: Codable, Hashable, Sendable {
    /// Tone-marked pinyin, e.g. "tiān qì".
    public let pinyin: String
    /// Toneless search form, e.g. "tianqi".
    public let pinyinPlain: String
    /// Senses in CC-CEDICT order.
    public let definitions: [String]

    public init(pinyin: String, pinyinPlain: String, definitions: [String]) {
        self.pinyin = pinyin
        self.pinyinPlain = pinyinPlain
        self.definitions = definitions
    }
}

public protocol DictionaryLookup: Sendable {
    /// All readings for a simplified form, best first; `[]` when absent.
    func readings(for simplified: String) -> [Reading]
    func contains(_ simplified: String) -> Bool
    /// Words whose definitions match `meaning`, best first, at most `limit`. Order: a whole definition,
    /// then one that starts with it, then one that contains it as whole words (stemmed, so
    /// "eating" finds "eat"). Inside each group, common words first.
    func words(meaning: String, limit: Int) -> [WordToken]
    /// The most frequent words, commonest first, at most `limit`, never one of `excluding`. `[]` if the
    /// dictionary has no frequencies.
    func commonWords(limit: Int, excluding: Set<String>) -> [WordToken]
    /// The words of the build's learning order (lowest level first, then most common; tools/build_dict.py,
    /// `word_order`) with their ranks (from 1): the `limit` words after rank `rank`. None past the end.
    /// `[]` if the dictionary has no order.
    func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)]
    /// The level of each of `words` that has one on the dictionary's level list. A word beyond the list
    /// is absent. `[:]` if the dictionary has no list.
    func levels(for words: [String]) -> [String: Int]
    /// The dictionary's theme names, in the build's order. `[]` if it has no theme list.
    var themeNames: [String] { get }
    /// The themes (names) of each of `words` that is in one, in one batch. A word in no theme is absent.
    func themes(for words: [String]) -> [String: [String]]
    /// The frequency of each of `words` that has one. A word the dictionary lacks, or that has no frequency,
    /// is absent. `[:]` if the dictionary has no frequencies.
    func frequencies(for words: [String]) -> [String: Int]
    /// The pass line per sentence length: the build's 5th percentile of the corpus's sentence scores
    /// (tools/build_dict.py, `SentenceLines`). Nil if the build recorded none.
    var sentenceLines: SentenceLines? { get }
    /// How a single character is built from parts. Nil if it has none known (strokes only, a part that is not a
    /// character) or the dictionary has no breakdowns.
    func breakdown(ofCharacter character: String) -> CharacterBreakdown?
    /// The `limit` most common parts, rank 1 first. `[]` if the dictionary has none.
    func commonParts(limit: Int) -> [CommonPart]
}

extension DictionaryLookup {
    public func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] { [] }
    public func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)] { [] }
    public func levels(for words: [String]) -> [String: Int] { [:] }
    public var themeNames: [String] { [] }
    public func themes(for words: [String]) -> [String: [String]] { [:] }
    public func frequencies(for words: [String]) -> [String: Int] { [:] }
    public var sentenceLines: SentenceLines? { nil }
    public func breakdown(ofCharacter character: String) -> CharacterBreakdown? { nil }
    public func commonParts(limit: Int) -> [CommonPart] { [] }
}
