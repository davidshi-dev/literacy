import Foundation
import SwiftData

/// The practice reads and writes (011-word-practice), run on the worker's own context off the main actor. Every
/// query is limited and, for due and new words, uses an index.
extension StoreWorker {
    func practiceCounts(language: String, native: String, now: Date, dayStart: Date, newPerDay: Int) throws -> PracticeCounts {
        let (farFuture, farPast) = (Date.distantFuture, Date.distantPast)
        let due = try modelContext.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5 && ($0.dueAt ?? farFuture) <= now
        }))
        let newAvailable = try modelContext.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.introducedAt == nil && $0.familiarityRaw != 5
        }))
        let introducedToday = try modelContext.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && ($0.introducedAt ?? farPast) >= dayStart
        }))
        let practisedToday = try modelContext.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && ($0.lastAnsweredAt ?? farPast) >= dayStart
        }))
        var next = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && ($0.dueAt ?? farPast) > now
        }, sortBy: [SortDescriptor(\.dueAt)])
        next.fetchLimit = 1
        return PracticeCounts(dueNow: due, newLeftToday: max(0, newPerDay - introducedToday), newAvailable: newAvailable,
                              practisedToday: practisedToday, nextDueAt: try modelContext.fetch(next).first?.dueAt)
    }

    func dueWords(language: String, native: String, limit: Int, now: Date) throws -> [PracticeWord] {
        let farFuture = Date.distantFuture
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5 && ($0.dueAt ?? farFuture) <= now
        }, sortBy: [SortDescriptor(\.dueAt), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor).map(PracticeWord.init)
    }

    func newWords(language: String, native: String, limit: Int) throws -> [PracticeWord] {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.introducedAt == nil && $0.familiarityRaw != 5
        }, sortBy: [SortDescriptor(\.sightingCount, order: .reverse), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor).map(PracticeWord.init)
    }

    /// Words in practice, the best known (highest familiarity below 5) first.
    func bestKnownWords(language: String, native: String, limit: Int) throws -> [PracticeWord] {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw != 5
        }, sortBy: [SortDescriptor(\.familiarityRaw, order: .reverse), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor).map(PracticeWord.init)
    }

    func word(id: PersistentIdentifier) -> PracticeWord? {
        (modelContext.model(for: id) as? VocabEntry).map(PracticeWord.init)
    }

    func record(_ input: PracticeAnswerInput) throws -> AnswerOutcome {
        guard let id = input.word.entryID, let entry = modelContext.model(for: id) as? VocabEntry else {
            throw PracticeError.wordGone
        }
        let before = entry.familiarity
        modelContext.insert(PracticeAnswer(entry: entry, answeredAt: input.at, kind: input.kind, correct: input.correct))
        if input.updatesMemory {
            var state = entry.memory
            // A word from before practice has no schedule yet: its run starts from the level it was given.
            if state.stability == nil { state.run = Scheduler.startingRun(of: entry.familiarity) }
            state = Scheduler.answer(state, correct: input.correct, at: input.at)
            entry.memory = state
            entry.familiarity = Scheduler.familiarity(forRun: state.run)
            entry.learningStatus = .learning
            if entry.introducedAt == nil { entry.introducedAt = input.at }
        } else {
            entry.lastAnsweredAt = input.at
        }
        try modelContext.save()
        return AnswerOutcome(before: before, after: entry.familiarity, memory: entry.memory)
    }

    func markKnown(_ word: PracticeWord, at now: Date) throws -> MemorySnapshot {
        guard let id = word.entryID, let entry = modelContext.model(for: id) as? VocabEntry else { throw PracticeError.wordGone }
        let snapshot = MemorySnapshot(entry)
        entry.apply(.fullyFamiliar, at: now)
        try modelContext.save()
        return snapshot
    }

    func restore(_ snapshot: MemorySnapshot) throws {
        guard let entry = modelContext.model(for: snapshot.entryID) as? VocabEntry else { throw PracticeError.wordGone }
        entry.memory = snapshot.memory
        entry.familiarity = snapshot.familiarity
        entry.learningStatus = snapshot.status
        entry.introducedAt = snapshot.introducedAt
        try modelContext.save()
    }

    /// The passage for a read card: the newest sighting with a translation, else the newest.
    func passage(for id: PersistentIdentifier) -> PracticePassage? {
        guard let entry = modelContext.model(for: id) as? VocabEntry else { return nil }
        let sightings = entry.occasions.sorted { $0.capturedAt > $1.capturedAt }
        guard let chosen = sightings.first(where: { $0.translation != nil }) ?? sightings.first else { return nil }
        return PracticePassage(text: chosen.text, translation: chosen.translation, reading: chosen.reading,
                               cropJPEG: chosen.cropJPEG, capturedAt: chosen.capturedAt)
    }

    /// First definitions of the list's most seen words other than `excluding`, for wrong choices.
    func meaningPool(language: String, native: String, excluding: PersistentIdentifier?, limit: Int) throws -> [String] {
        var descriptor = FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native
        }, sortBy: [SortDescriptor(\.sightingCount, order: .reverse), SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = limit + 1
        var meanings: [String] = []
        for entry in try modelContext.fetch(descriptor) where entry.persistentModelID != excluding {
            if let meaning = entry.readings.first?.definitions.first, !meanings.contains(meaning) { meanings.append(meaning) }
        }
        return Array(meanings.prefix(limit))
    }
}

public enum PracticeError: Error, Equatable {
    /// The word was deleted while the session was running.
    case wordGone
}

extension VocabEntry {
    /// Sets familiarity by hand or by "I know this": the run and the schedule restart from the level (research R2).
    func apply(_ level: Familiarity, at now: Date) {
        memory = Scheduler.settingFamiliarity(level, from: memory, at: now)
        familiarity = level
    }
}
