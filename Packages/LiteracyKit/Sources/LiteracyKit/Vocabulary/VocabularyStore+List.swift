import Foundation
import SwiftData

/// Operations of the To Learn list and entry screens.
extension VocabularyStore {
    /// Entries in `list` for `language` → `native`, before any filter.
    public func count(language: String, native: String, list: WordList = .toLearn) throws -> Int {
        let lowest = list.levels.lowerBound, highest = list.levels.upperBound
        return try context.fetchCount(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.familiarityRaw >= lowest && $0.familiarityRaw <= highest
        }))
    }

    /// The words of the To Learn list, in one query off the main actor.
    public func toLearnWords(language: String, native: String) async throws -> Set<String> {
        try await offMain { try await $0.toLearnTexts(language: language, native: native) }
    }

    /// Sets several entries' familiarity in one save, on the store worker off the main actor. Returns each entry's whole
    /// state before (level, run, schedule), so the change can be undone. An id deleted since is skipped.
    @discardableResult
    public func setFamiliarity(_ level: Familiarity, forIDs ids: [PersistentIdentifier]) async throws -> [MemorySnapshot] {
        let now = Date()
        let previous = try await offMain { try await $0.setFamiliarity(level, forIDs: ids, at: now) }
        // The main context does not see the worker's save. Update the entries it has loaded, by identifier, with no fetch.
        for snapshot in previous { (context.registeredModel(for: snapshot.entryID) as VocabEntry?)?.apply(level, at: now) }
        return previous
    }

    /// Restores the level, run and schedule returned by `setFamiliarity(_:forIDs:)` or `markKnown`, in one save on the store
    /// worker off the main actor. A deleted entry is skipped, or throws `PracticeError.wordGone` when `skippingDeleted` is false.
    public func restore(_ previous: [MemorySnapshot], skippingDeleted: Bool = true) async throws {
        try await offMain { try await $0.restore(previous, skippingDeleted: skippingDeleted) }
        for snapshot in previous { (context.registeredModel(for: snapshot.entryID) as VocabEntry?).map(snapshot.restore(to:)) }
    }

    /// Stores the reading of the entry's sightings that have none, so no screen derives it again. Sightings the language gives no reading for stay empty.
    public func deriveMissingReadings(of entry: VocabEntry, language: any LearningLanguage) throws {
        guard language.id == entry.language else { return }
        var changed = false
        for occasion in entry.occasions where occasion.reading == nil {
            guard let reading = Collector.prepare(occasion.text, language: language).reading else { continue }
            occasion.reading = reading
            changed = true
        }
        if changed { try context.save() }
    }
}
