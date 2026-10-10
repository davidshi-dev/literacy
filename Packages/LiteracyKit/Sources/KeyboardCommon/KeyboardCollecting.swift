import Foundation
import LiteracyKit

/// Where the keyboard saves the words it inserts. The session has none when the keyboard lacks
/// sharing permission (004-keyboard-translate-and-capture FR-018).
@MainActor
public protocol KeyboardCollecting {
    /// One occasion per insertion. Throws when it can't be saved.
    func collect(_ occasion: NewOccasion) async throws -> CollectionSummary
    func familiarities(for words: [String]) -> [String: Familiarity]
}

/// The To Learn list for one language pair.
@MainActor
public struct StoreKeyboardCollector: KeyboardCollecting {
    private let store: VocabularyStore
    private let language: any LearningLanguage
    private let native: String

    public init(store: VocabularyStore, language: any LearningLanguage, native: String) {
        self.store = store
        self.language = language
        self.native = native
    }

    public func collect(_ occasion: NewOccasion) async throws -> CollectionSummary {
        try await store.collect([occasion], language: language, native: native)
    }

    public func familiarities(for words: [String]) -> [String: Familiarity] {
        (try? store.familiarities(for: words, language: language.id, native: native)) ?? [:]
    }
}
