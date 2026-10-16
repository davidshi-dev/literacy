import Foundation
import LiteracyKit

/// Words and sentences captured in the app, looked up by the letters that type them. Lookups are synchronous and in memory, so a key never waits.
public protocol CapturedPhrases: Sendable {
    /// The captured texts whose toneless letters are exactly `letters`, newest first.
    func texts(forLetters letters: String) -> [String]
}

/// The in-memory index the keyboard builds from the shared list when it appears. Nothing is copied or
/// stored: it lives as long as the keyboard does.
public struct CapturedPhraseIndex: CapturedPhrases {
    private let byLetters: [String: [String]]

    /// `pairs` are newest first: a text and how it is read (tone marks and spaces are ignored).
    public init(_ pairs: [(text: String, reading: String)]) {
        var index: [String: [String]] = [:]
        for pair in pairs {
            let letters = Pinyin.plain(pair.reading)
            guard !letters.isEmpty, !(index[letters]?.contains(pair.text) ?? false) else { continue }
            index[letters, default: []].append(pair.text)
        }
        byLetters = index
    }

    public func texts(forLetters letters: String) -> [String] { byLetters[letters] ?? [] }

    /// The newest `limit` words of the list and the sentences they were captured in (short ones only), so the
    /// index stays small however long the list grows. The read runs off the main actor.
    public init(store: VocabularyStore, language: any LearningLanguage, native: String, limit: Int = 500) async throws {
        let phrases = try await store.capturedPhrases(language: language, native: native, limit: limit,
                                                      longestSentence: 40)
        self.init(phrases.map { (text: $0.text, reading: $0.reading) })
    }
}
