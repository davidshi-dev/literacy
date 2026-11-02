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
    /// Words whose definitions match `meaning`, best first, at most `limit`: a whole definition
    /// first, then one that starts with it, then one that contains it as whole words (stemmed, so
    /// "eating" finds "eat"); within each, common words before rare ones.
    func words(meaning: String, limit: Int) -> [WordToken]
    /// The most frequent words, commonest first, at most `limit`, never one of `excluding`; `[]` when the
    /// dictionary has no frequencies.
    func commonWords(limit: Int, excluding: Set<String>) -> [WordToken]
    /// The words of the build's learning order (lowest level first, then most common; tools/build_dict.py,
    /// `word_order`) with their ranks (from 1), the `limit` after rank `rank`; none past the end. `[]` when the
    /// dictionary has no order.
    func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)]
    /// The level of each of `words` that has one on the dictionary's level list; a word beyond the list
    /// is absent. `[:]` when the dictionary has no list.
    func levels(for words: [String]) -> [String: Int]
    /// The frequency of each of `words` that has one; a word the dictionary lacks, or has no frequency for,
    /// is absent. `[:]` when the dictionary has no frequencies.
    func frequencies(for words: [String]) -> [String: Int]
    /// The pass line per sentence length: the build's 5th percentile of the corpus's sentence scores
    /// (tools/build_dict.py, `SentenceLines`). nil when the build recorded none.
    var sentenceLines: SentenceLines? { get }
}

extension DictionaryLookup {
    public func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] { [] }
    public func orderedWords(after rank: Int, limit: Int) -> [(rank: Int, word: String)] { [] }
    public func levels(for words: [String]) -> [String: Int] { [:] }
    public func frequencies(for words: [String]) -> [String: Int] { [:] }
    public var sentenceLines: SentenceLines? { nil }
}
