import Foundation

/// Chooses the next word of the hour (017-daily-word): the first word of the language's learning order that is
/// learnable, not in the To Learn list and not shown before. Runs off the main actor.
public struct WordPicker: Sendable {
    public let language: any LearningLanguage
    public let native: String
    public let store: VocabularyStore

    public init(language: any LearningLanguage, native: String, store: VocabularyStore) {
        self.language = language
        self.native = native
        self.store = store
    }

    /// nil when the order holds no such word (or the language has none). Words already in the list are passed over
    /// by a count per batch of the order, so a long list costs a few light queries, not a dictionary read or a
    /// loaded row per word skipped (`StoreWorker.unlisted`).
    public func pick(shown: Set<String>) async throws -> RankedWord? {
        try await pick(shown: shown, count: 1).first
    }

    /// The first `count` such words, in order, from one walk: a timeline of a day's words costs one walk, not one each.
    public func pick(shown: Set<String>, count: Int) async throws -> [RankedWord] {
        let (language, native) = (language, native)
        return try await store.offMain { try await $0.unlisted(in: language, native: native, shown: shown, count: count) }
    }
}
