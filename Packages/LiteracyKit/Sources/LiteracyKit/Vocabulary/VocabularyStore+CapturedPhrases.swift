import Foundation

/// A captured word or sentence and how it is read.
public struct CapturedPhrase: Sendable, Equatable {
    public let text: String
    public let reading: String
}

extension VocabularyStore {
    /// The newest `limit` words of the list for `language` → `native` and the sentences they were captured in (those
    /// of at most `longestSentence` characters), newest first. One limited query on the store's own context, off the
    /// main actor. Only values come back.
    public func capturedPhrases(language: any LearningLanguage, native: String, limit: Int,
                                longestSentence: Int) async throws -> [CapturedPhrase] {
        let id = language.id
        return try await offMain {
            try await $0.capturedPhrases(language: id, native: native, limit: limit, longestSentence: longestSentence)
        }
    }
}
