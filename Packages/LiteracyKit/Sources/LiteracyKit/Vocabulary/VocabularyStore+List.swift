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

    /// Sets several entries' familiarity in one save. Returns each entry's whole state before (level, run, schedule), so the change can be undone.
    @discardableResult
    public func setFamiliarity(_ level: Familiarity, for entries: [VocabEntry]) throws -> [MemorySnapshot] {
        let previous = entries.map(MemorySnapshot.init)
        let now = Date()
        entries.forEach { $0.apply(level, at: now) }
        try context.save()
        return previous
    }

    /// Restores levels returned by `setFamiliarity(_:for:)`.
    public func restore(_ previous: [MemorySnapshot]) throws {
        for snapshot in previous { (context.model(for: snapshot.entryID) as? VocabEntry).map(snapshot.restore(to:)) }
        try context.save()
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
