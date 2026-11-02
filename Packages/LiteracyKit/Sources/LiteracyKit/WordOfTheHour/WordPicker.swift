import Foundation

/// Makes the month's set of words of the hour (017-daily-word): the first words of the language's learning order
/// that are learnable and not in the To Learn list. Runs off the main actor.
public struct WordPicker: Sendable {
    public let language: any LearningLanguage
    public let native: String
    public let store: VocabularyStore

    public init(language: any LearningLanguage, native: String, store: VocabularyStore) {
        self.language = language
        self.native = native
        self.store = store
    }

    /// The first `count` such words, in order, fewer when the order runs out, from one walk. Words already in the
    /// list are passed over by a count per batch of the order, so a long list costs a few light queries, not a
    /// dictionary read or a loaded row per word skipped (`StoreWorker.unlisted`).
    /// `excluding` are passed over too (words the user deleted after they were collected).
    public func set(count: Int, excluding: Set<String> = []) async throws -> [RankedWord] {
        let (language, native) = (language, native)
        return try await store.offMain { try await $0.unlisted(in: language, native: native, count: count, excluding: excluding) }
    }

    /// Which of `words` are still in the list.
    public func listed(among words: Set<String>) async throws -> Set<String> {
        let (language, native) = (language.id, native)
        return try await store.offMain { try await $0.listed(among: words, language: language, native: native) }
    }
}
