import Foundation

/// The word of the hour (017-daily-word): the schedule file, the To Learn list and one language pair, behind one
/// small API. U3 holds collection only; planning comes later.
public struct WordOfTheHourService: Sendable {
    public let file: WordScheduleFile
    public let store: VocabularyStore
    public let language: any LearningLanguage
    public let native: String
    public let clock: any WallClock

    public init(file: WordScheduleFile, store: VocabularyStore, language: any LearningLanguage, native: String,
                clock: any WallClock = SystemWallClock()) {
        self.file = file
        self.store = store
        self.language = language
        self.native = native
        self.clock = clock
    }

    private var key: String { WordSchedule.key(language: language.id, native: native) }

    /// Makes every shown word (dated at or before now, not yet collected) a To Learn entry with one word-of-the-hour
    /// sighting, then marks it collected. Safe to run again after a crash between the two steps: the sighting's id is
    /// the schedule entry's, so the store adds nothing twice. A word the user deletes later stays deleted, because
    /// it is marked collected. Nothing due reads one small file and writes none. Throws when a write failed, and
    /// then marks nothing collected, so the next run tries again. Runs off the main actor.
    public func collectDue() async throws {
        let (file, key, now) = (file, key, clock.now)
        let due = await Task.detached { file.read().pairs[key]?.entries.filter { $0.date <= now && !$0.collected } ?? [] }.value
        guard !due.isEmpty else { return }
        let segmenter = language.segmenter
        let occasions = due.compactMap { entry -> NewOccasion? in
            guard let token = segmenter.tokens([entry.word]).first else { return nil }
            return NewOccasion(id: entry.id, text: entry.sentence ?? entry.word,
                               reading: entry.sentence == nil ? entry.reading : nil, cropJPEG: nil,
                               origin: .wordOfTheHour, capturedAt: entry.date, words: [token])
        }
        try await store.collect(occasions, language: language, native: native)
        let done = Set(due.map(\.id))
        try await Task.detached {
            try file.update { schedule in
                guard var pair = schedule.pairs[key] else { return }
                pair.markCollected(done)
                schedule.pairs[key] = pair
            }
        }.value
    }
}
