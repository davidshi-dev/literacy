import Foundation
import LiteracyKit

/// Words and sentences captured in the app, looked up by the letters that type them
/// (004-keyboard-translate-and-capture FR-051). Lookups are synchronous and in memory, so a key never waits.
public protocol CapturedPhrases: Sendable {
    /// The captured texts whose toneless letters are exactly `letters`, newest first.
    func texts(forLetters letters: String) -> [String]
}

/// The in-memory index the keyboard builds from the shared list when it appears. Nothing is copied or
/// stored (FR-052): it lives as long as the keyboard does.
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
    /// index stays small however long the list grows.
    @MainActor
    public init(store: VocabularyStore, language: any LearningLanguage, native: String, limit: Int = 500) throws {
        let entries = try store.entries(in: language, native: native, sort: .newest).prefix(limit)
        var pairs: [(text: String, reading: String)] = []
        for entry in entries {
            if let reading = entry.readings.first?.pinyin { pairs.append((entry.text, reading)) }
            for occasion in entry.occasions {
                guard let reading = occasion.reading, occasion.text.count <= Self.longestSentence else { continue }
                pairs.append((occasion.text, reading))
            }
        }
        self.init(pairs)
    }

    private static let longestSentence = 40
}
