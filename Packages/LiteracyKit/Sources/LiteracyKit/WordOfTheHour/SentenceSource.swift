import Foundation

/// Where a word's example sentence comes from. The default has none; the bundled sentences plug in at 017 U7.
public protocol SentenceSource: Sendable {
    /// One good example sentence holding `word` as a word, or nil.
    func sentence(containing word: String) -> String?
}

public struct NoSentences: SentenceSource {
    public init() {}
    public func sentence(containing word: String) -> String? { nil }
}
