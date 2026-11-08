import Foundation
import SwiftData

/// The practice side of the store (011-word-practice). Reads and writes that touch many rows run on the worker.
extension VocabularyStore {
    public func practiceCounts(language: String, native: String, newPerDay: Int,
                               clock: any WallClock) async throws -> PracticeCounts {
        let now = clock.now, dayStart = clock.calendar.startOfDay(for: clock.now)
        return try await offMain {
            try await $0.practiceCounts(language: language, native: native, now: now, dayStart: dayStart, newPerDay: newPerDay)
        }
    }

    public func dueWords(language: String, native: String, limit: Int, now: Date) async throws -> [PracticeWord] {
        try await offMain { try await $0.dueWords(language: language, native: native, limit: limit, now: now) }
    }

    /// New words, easiest level first as `levels` reports them (none: a language without a list, so most seen first).
    public func newWords(language: String, native: String, limit: Int,
                         levels: @escaping @Sendable ([String]) -> [String: Int] = { _ in [:] }) async throws -> [PracticeWord] {
        try await offMain { try await $0.newWords(language: language, native: native, limit: limit, levels: levels) }
    }

    public func bestKnownWords(language: String, native: String, limit: Int) async throws -> [PracticeWord] {
        try await offMain { try await $0.bestKnownWords(language: language, native: native, limit: limit) }
    }

    /// The word as stored now; nil when it was deleted.
    public func word(id: PersistentIdentifier) async throws -> PracticeWord? {
        try await offMain { await $0.word(id: id) }
    }

    /// Writes the answer and, for a graded sentence card, the sentence in one save: neither is kept without the other.
    @discardableResult
    public func record(_ answer: PracticeAnswerInput, ownSentence: OwnSentenceInput? = nil) async throws -> AnswerOutcome {
        try await offMain { try await $0.record(answer, ownSentence: ownSentence) }
    }

    /// The word's `limit` newest kept sentences and their count, in one fetch each, off the main actor.
    public func ownSentences(of id: PersistentIdentifier, limit: Int = 20) async throws -> OwnSentenceList {
        try await offMain { try await $0.ownSentences(of: id, limit: limit) }
    }

    /// Deletes one kept sentence; the word and its answers stay.
    public func deleteOwnSentence(_ id: UUID) async throws {
        try await offMain { try await $0.deleteOwnSentence(id) }
    }

    /// Sets the word to fully familiar (not asked again) and returns what it was, for `restore`.
    public func markKnown(_ word: PracticeWord, at now: Date) async throws -> MemorySnapshot {
        try await offMain { try await $0.markKnown(word, at: now) }
    }

    public func restore(_ snapshot: MemorySnapshot) async throws {
        try await offMain { try await $0.restore(snapshot) }
    }

    /// The sentence a read card shows for `word`, never one of the sightings in `removed` (being deleted); nil when it
    /// has no good sentence of its own.
    public func passage(for word: PracticeWord, language: any LearningLanguage,
                        excluding removed: Set<UUID> = []) async -> PracticePassage? {
        guard let id = word.entryID else { return nil }
        return try? await offMain { try await $0.passage(for: id, language: language, excluding: removed) }
    }

    /// The sighting `id` for a word report, read in one fetch off the main actor; nil when it is not stored.
    public func reportSighting(_ id: UUID) async -> ReportSighting? {
        (try? await offMain { try await $0.reportSighting(id) }) ?? nil
    }

    /// The sentences a hint can show for `word`: its own good sentences and the bank's together (Story 9).
    func hintSentences(for word: PracticeWord, language: any LearningLanguage) async -> [HintSentence] {
        (try? await offMain { try await $0.hintSentences(for: word, language: language) }) ?? []
    }

    public func meaningPool(language: String, native: String, excluding: PersistentIdentifier?,
                            limit: Int) async throws -> [String] {
        try await offMain { try await $0.meaningPool(language: language, native: native, excluding: excluding, limit: limit) }
    }

    /// A word's latest answers, newest first.
    public func lastAnswers(for entry: VocabEntry, limit: Int) throws -> [PracticeAnswer] {
        let id = entry.persistentModelID
        var descriptor = FetchDescriptor<PracticeAnswer>(predicate: #Predicate { $0.entry?.persistentModelID == id },
                                                         sortBy: [SortDescriptor(\.answeredAt, order: .reverse)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }
}
