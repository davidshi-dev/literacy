import Foundation
import SwiftData

/// The practice side of the store (011-word-practice). Reads and writes that touch many rows run on the worker.
extension VocabularyStore {
    public func practiceCounts(language: String, native: String, newPerDay: Int,
                               clock: any WallClock) async throws -> PracticeCounts {
        try await worker.practiceCounts(language: language, native: native, now: clock.now,
                                        dayStart: clock.calendar.startOfDay(for: clock.now), newPerDay: newPerDay)
    }

    public func dueWords(language: String, native: String, limit: Int, now: Date) async throws -> [PracticeWord] {
        try await worker.dueWords(language: language, native: native, limit: limit, now: now)
    }

    public func newWords(language: String, native: String, limit: Int) async throws -> [PracticeWord] {
        try await worker.newWords(language: language, native: native, limit: limit)
    }

    public func bestKnownWords(language: String, native: String, limit: Int) async throws -> [PracticeWord] {
        try await worker.bestKnownWords(language: language, native: native, limit: limit)
    }

    /// The word as stored now; nil when it was deleted.
    public func word(id: PersistentIdentifier) async throws -> PracticeWord? {
        await worker.word(id: id)
    }

    @discardableResult
    public func record(_ answer: PracticeAnswerInput) async throws -> AnswerOutcome {
        try await worker.record(answer)
    }

    /// Sets the word to fully familiar (not asked again) and returns what it was, for `restore`.
    public func markKnown(_ word: PracticeWord, at now: Date) async throws -> MemorySnapshot {
        try await worker.markKnown(word, at: now)
    }

    public func restore(_ snapshot: MemorySnapshot) async throws {
        try await worker.restore(snapshot)
    }

    public func passage(for word: PracticeWord) async -> PracticePassage? {
        guard let id = word.entryID else { return nil }
        return await worker.passage(for: id)
    }

    public func meaningPool(language: String, native: String, excluding: PersistentIdentifier?,
                            limit: Int) async throws -> [String] {
        try await worker.meaningPool(language: language, native: native, excluding: excluding, limit: limit)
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
