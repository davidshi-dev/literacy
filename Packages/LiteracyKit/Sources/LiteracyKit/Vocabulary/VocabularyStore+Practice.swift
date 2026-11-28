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

    /// Which of these words are in the list, in one query off the main actor.
    public func storedTexts(among texts: [String], language: String, native: String) async throws -> Set<String> {
        try await offMain { try await $0.storedTexts(among: texts, language: language, native: native) }
    }

    public func dueWords(language: String, native: String, limit: Int, now: Date) async throws -> [PracticeWord] {
        try await offMain { try await $0.dueWords(language: language, native: native, limit: limit, now: now) }
    }

    /// New words, easiest level first as `levels` reports them (none: a language without a list, so most seen first).
    public func newWords(language: String, native: String, limit: Int, startLevel: Int = 1, entered: Int = 0,
                         themes: [String] = [], themesOf: @escaping @Sendable ([String]) -> [String: [String]] = { _ in [:] },
                         levels: @escaping @Sendable ([String]) -> [String: Int] = { _ in [:] }) async throws -> [PracticeWord] {
        try await offMain { try await $0.newWords(language: language, native: native, limit: limit, startLevel: startLevel, entered: entered, themes: themes, themesOf: themesOf, levels: levels) }
    }

    public func bestKnownWords(language: String, native: String, limit: Int) async throws -> [PracticeWord] {
        try await offMain { try await $0.bestKnownWords(language: language, native: native, limit: limit) }
    }

    /// The word as stored now. Nil if it was deleted.
    public func word(id: PersistentIdentifier) async throws -> PracticeWord? {
        try await offMain { await $0.word(id: id) }
    }

    @discardableResult
    public func record(_ answer: PracticeAnswerInput) async throws -> AnswerOutcome {
        try await offMain { try await $0.record(answer) }
    }

    /// Sets the word to fully familiar (not asked again) and returns what it was, for `restore`.
    public func markKnown(_ word: PracticeWord, at now: Date) async throws -> MemorySnapshot {
        try await offMain { try await $0.markKnown(word, at: now) }
    }

    /// The sentence a read card shows for `word`, never one of the sightings in `removed` (being deleted) or a sentence in `hidden`. Nil if it
    /// has no good sentence of its own.
    public func passage(for word: PracticeWord, language: any LearningLanguage,
                        excluding removed: Set<UUID> = [], hiding hidden: Set<String> = []) async -> PracticePassage? {
        guard let id = word.entryID else { return nil }
        return try? await offMain { try await $0.passage(for: id, language: language, excluding: removed, hiding: hidden) }
    }

    /// The sighting `id` for a word report, read in one fetch off the main actor. Nil if it is not stored.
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

extension VocabularyStore {
    /// Parts of `candidates` due for a part card: overdue first, then never asked. One query off the main actor.
    public func dueParts(language: String, native: String, among candidates: [String], limit: Int, now: Date) async throws -> [(part: String, dueAt: Date?)] {
        try await offMain { try await $0.dueParts(language: language, native: native, among: candidates, limit: limit, now: now) }
    }

    /// Schedules the part like a word card after an answer.
    public func recordPart(language: String, native: String, part: String, correct: Bool, at now: Date) async throws {
        try await offMain { try await $0.recordPart(language: language, native: native, part: part, correct: correct, at: now) }
    }
}
