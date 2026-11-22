import Foundation

extension VocabularyStore {
    /// The list's weekly growth up to `clock.now`. Ended weeks that were not written yet are written first, once.
    /// Runs on the store worker, off the main actor.
    public func progress(language: String, native: String, clock: any WallClock) async throws -> ProgressReport {
        let (now, calendar) = (clock.now, clock.calendar)
        return try await offMain { try await $0.progress(language: language, native: native, now: now, calendar: calendar) }
    }
}
