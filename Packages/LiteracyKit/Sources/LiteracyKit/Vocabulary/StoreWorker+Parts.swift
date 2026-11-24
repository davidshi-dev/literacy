import Foundation
import SwiftData

/// Part-card memory (022 Story 3), on the worker's own context off the main actor.
extension StoreWorker {
    /// Up to `limit` of `candidates` that are due: scheduled and past due (most overdue first), then parts never asked.
    func dueParts(language: String, native: String, among candidates: [String], limit: Int, now: Date) throws -> [(part: String, dueAt: Date?)] {
        noteThread()
        let context = ModelContext(modelContainer)
        let rows = try context.fetch(FetchDescriptor<PartProgress>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native
        }))
        let known = Dictionary(rows.map { ($0.part, $0.dueAt) }, uniquingKeysWith: { first, _ in first })
        let overdue = candidates.compactMap { part in known[part].flatMap { $0 }.flatMap { $0 <= now ? (part, $0) : nil } }
            .sorted { $0.1 < $1.1 }.map { ($0.0, Date?.some($0.1)) }
        let new = candidates.filter { known[$0] == nil }.map { ($0, Date?.none) }
        return Array((overdue + new).prefix(limit))
    }

    func recordPart(language: String, native: String, part: String, correct: Bool, at now: Date) throws {
        noteThread()
        let context = ModelContext(modelContainer)
        let rows = try context.fetch(FetchDescriptor<PartProgress>(predicate: #Predicate {
            $0.languageRaw == language && $0.nativeRaw == native && $0.part == part
        }))
        let row = rows.first ?? PartProgress(language: language, part: part, native: native)
        if rows.isEmpty { context.insert(row) }
        let next = Scheduler.answer(MemoryState(stability: row.stability, difficulty: row.difficulty, run: row.run,
                                                dueAt: row.dueAt, lastAnsweredAt: row.lastAnsweredAt), correct: correct, at: now)
        (row.stability, row.difficulty, row.run, row.dueAt, row.lastAnsweredAt) =
            (next.stability, next.difficulty, next.run, next.dueAt, next.lastAnsweredAt)
        try context.save()
    }
}
