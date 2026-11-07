import Foundation

/// Where a word's example sentence comes from.
public protocol SentenceSource: Sendable {
    /// One good example sentence holding `word` as a word, or nil.
    func sentence(containing word: String) -> String?
}

/// The language's bundled sentences: the best-scored one that holds the word as a word. The bank is opened read-only
/// with the language (the app and the widget load it beside the dictionary), so this reads nothing more.
public struct LanguageSentences: SentenceSource {
    public let language: any LearningLanguage
    public init(_ language: any LearningLanguage) { self.language = language }
    public func sentence(containing word: String) -> String? {
        language.exampleSentences(containing: word, limit: 1).first
    }
}
