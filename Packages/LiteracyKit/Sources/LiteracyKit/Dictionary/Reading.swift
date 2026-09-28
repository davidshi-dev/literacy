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
}
