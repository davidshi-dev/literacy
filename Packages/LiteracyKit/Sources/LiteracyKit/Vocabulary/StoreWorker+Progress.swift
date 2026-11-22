import Foundation
import SwiftData

/// The progress report's store work (020), on the worker's own context off the main actor: one fetch per model,
/// then the report is computed in memory and the ended weeks are written in one save.
extension StoreWorker {
    func progress(language: String, native: String, now: Date, calendar: Calendar) throws -> ProgressReport {
        noteThread()
        let context = ModelContext(modelContainer)
        let entries = try context.fetch(FetchDescriptor<VocabEntry>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native
        }))
        var index = [PersistentIdentifier: Int]()
        var facts = ProgressFacts()
        for (position, entry) in entries.enumerated() {
            index[entry.persistentModelID] = position
            facts.words.append(.init(text: entry.text, createdAt: entry.createdAt, level: entry.familiarity, run: entry.run))
        }
        for answer in try context.fetch(FetchDescriptor<PracticeAnswer>(predicate: #Predicate {
            $0.entry?.languageRaw == language && $0.entry?.nativeRaw == native
        })) {
            guard let word = answer.entry.flatMap({ index[$0.persistentModelID] }) else { continue }
            facts.answers.append(.init(word: word, at: answer.answeredAt, correct: answer.correct, isRepeat: answer.isRepeat,
                                      levelAfter: answer.familiarityAfter))
        }
        // Every list's occasions: a filter on the linked entries costs more than reading the rest and dropping their
        // words, which are not in `index`.
        var sightings = FetchDescriptor<Occasion>()
        sightings.relationshipKeyPathsForPrefetching = [\.entries]
        for occasion in try context.fetch(sightings) {
            let words = occasion.entries.compactMap { index[$0.persistentModelID] }
            if !words.isEmpty { facts.sightings.append(.init(at: occasion.capturedAt, words: words)) }
        }
        let closed = Dictionary(try context.fetch(FetchDescriptor<WeekSummary>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native
        })).map { ($0.weekStart, $0.report) }, uniquingKeysWith: { first, _ in first })

        let built = ProgressReport.build(facts, closed: closed, now: now, calendar: calendar)
        for week in built.toClose { context.insert(WeekSummary(language: language, native: native, week: week)) }
        if !built.toClose.isEmpty { try context.save() }
        return built.report
    }
}
