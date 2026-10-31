import Foundation

/// One word on the widget's timeline: `word` is drawn from `date` on.
public struct WordTimelineEntry: Sendable, Equatable {
    public let date: Date
    public let word: ScheduledWord
}

/// The word of the hour (017-daily-word): the schedule file, the To Learn list and one language pair, behind one
/// small API. The widget's timeline and its next control plan words; the app only collects them (research R4).
/// Nothing here runs on the main actor.
public struct WordOfTheHourService: Sendable {
    public let file: WordScheduleFile
    public let store: VocabularyStore
    public let language: any LearningLanguage
    public let native: String
    public let clock: any WallClock
    public let hours: WordOfTheHourSettings
    public let sentences: any SentenceSource

    public init(file: WordScheduleFile, store: VocabularyStore, language: any LearningLanguage, native: String,
                clock: any WallClock = SystemWallClock(),
                hours: WordOfTheHourSettings = WordOfTheHourSettings(defaults: AppGroup.defaults),
                sentences: any SentenceSource = NoSentences()) {
        self.file = file
        self.store = store
        self.language = language
        self.native = native
        self.clock = clock
        self.hours = hours
        self.sentences = sentences
    }

    private var key: String { WordSchedule.key(language: language.id, native: native) }

    /// Makes every shown word (dated at or before now, not yet collected) a To Learn entry with one word-of-the-hour
    /// sighting, then marks it collected. Safe to run again after a crash between the two steps: the sighting's id is
    /// the schedule entry's, so the store adds nothing twice. A word the user deletes later stays deleted, because
    /// it is marked collected. Only what the store could keep is marked: a word the language no longer teaches is
    /// not saved and stays unmarked. Nothing due reads one small file and writes none. Throws when a write failed,
    /// and then marks nothing collected, so the next run tries again. Runs off the main actor.
    public func collectDue() async throws {
        let (file, key, now) = (file, key, clock.now)
        let due = await Task.detached { file.read().pairs[key]?.entries.filter { $0.date <= now && !$0.collected } ?? [] }.value
        guard !due.isEmpty else { return }
        let tokens = language.segmenter.tokens(due.map(\.word))
        let occasions = zip(due, tokens).map { entry, token in
            NewOccasion(id: entry.id, text: entry.sentence ?? entry.word, reading: entry.sentence == nil ? entry.reading : nil,
                        cropJPEG: nil, origin: .wordOfTheHour, capturedAt: entry.date, words: [token])
        }
        let saved = NewOccasion.storable(occasions, in: language).map(\.0)
        guard !saved.isEmpty else { return }
        try await store.collect(saved, language: language, native: native)
        let done = Set(saved.map(\.id))
        try await Task.detached {
            try file.update { schedule in
                guard var pair = schedule.pairs[key] else { return }
                pair.markCollected(done)
                pair.prune(now: now)
                schedule.pairs[key] = pair
            }
        }.value
    }

    /// The word shown now: the last entry dated at or before now; nil before any was planned.
    public func current() async -> ScheduledWord? {
        let (file, key, now) = (file, key, clock.now)
        return await Task.detached { file.read().pairs[key]?.current(at: now) }.value
    }

    /// What the widget draws from now on: the current word at now, then every word planned later. Makes sure each
    /// remaining waking hour of today has a word (the first hour of tomorrow once today's are over) and that a
    /// pair with no word shown yet gets one for now, even outside the hours; outside the hours the last word stays.
    /// Hours already planned keep their words, so running it again, or beside another timeline, adds nothing twice.
    /// Plans only; collecting is `collectDue`. Empty when the language has no word to offer.
    public func timeline() async throws -> [WordTimelineEntry] {
        let (file, key, now) = (file, key, clock.now)
        let before = await Task.detached { file.read().pairs[key] }.value
        if before?.current(at: now) == nil { try await plan(at: [now]) { pair, _ in pair.current(at: now) == nil } }
        let planned = Set(before?.entries.map(\.date) ?? [])
        try await plan(at: wakingHours(after: now).filter { !planned.contains($0) }) { pair, slot in
            !pair.entries.contains { $0.date == slot }
        }
        let pair = await Task.detached { file.read().pairs[key] }.value
        guard let current = pair?.current(at: now) else { return [] }
        let later = (pair?.entries ?? []).filter { $0.date > now }.map { WordTimelineEntry(date: $0.date, word: $0) }
        return [WordTimelineEntry(date: now, word: current)] + later
    }

    /// The next control: collects what is due, shows a new word at once (dated now, never one planned for a later
    /// hour or shown before) and collects it. The hours planned later keep their words. nil when no word is left.
    @discardableResult
    public func next() async throws -> ScheduledWord? {
        try await collectDue()
        guard let word = try await plan(at: [clock.now], when: { _, _ in true }).first else { return nil }
        try await collectDue()
        return word
    }

    /// Drops every entry dated after now, for every pair, and lets their words be chosen again: the waking hours or
    /// the language pair changed, so the next timeline plans afresh (research R5).
    public func resetFuture() async throws {
        let (file, now) = (file, clock.now)
        try await Task.detached {
            try file.update { schedule in
                for key in schedule.pairs.keys { schedule.pairs[key]?.dropFuture(after: now) }
            }
        }.value
    }

    /// The whole hours of the waking window after `now`: the rest of today's, else the first of tomorrow's.
    private func wakingHours(after now: Date) -> [Date] {
        let calendar = clock.calendar
        let (first, last) = (hours.firstHour, hours.lastHour)
        func wholeHours(on day: Date) -> [Date] {
            (first...last).compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) }
        }
        let today = wholeHours(on: now).filter { $0 > now }
        guard today.isEmpty, let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return today }
        return Array(wholeHours(on: tomorrow).prefix(1))
    }

    /// Chooses a word for each of `dates`, in order, from one read of what was shown, and plans them in one write,
    /// each provided `isOpen` still holds under the file's lock: another timeline may have planned the same hour
    /// or the same word since the choice, and the file is the one place that is checked. A date taken meanwhile is
    /// dropped; a word taken meanwhile is chosen again. Returns what was planned (fewer when the language runs out).
    @discardableResult
    private func plan(at dates: [Date], when isOpen: @escaping @Sendable (PairSchedule, Date) -> Bool) async throws -> [ScheduledWord] {
        let (file, key, sentences) = (file, key, sentences)
        let picker = WordPicker(language: language, native: native, store: store)
        var planned: [ScheduledWord] = []
        var remaining = dates
        for _ in 0..<Self.planAttempts where !remaining.isEmpty {
            let shown = await Task.detached { Set(file.read().pairs[key]?.shown ?? []) }.value
            let ranked = try await picker.pick(shown: shown, count: remaining.count)
            let chosen = zip(remaining, ranked).map { date, ranked in
                let reading = ranked.word.readings.first
                return ScheduledWord(id: UUID(), date: date, word: ranked.word.text, reading: reading?.pronunciation ?? "",
                                     meaning: reading?.definitions.first ?? "",
                                     sentence: sentences.sentence(containing: ranked.word.text), collected: false)
            }
            guard !chosen.isEmpty else { break }
            let written = chosen
            let (done, retry) = try await Task.detached { () -> ([ScheduledWord], [Date]) in
                try file.update { schedule in
                    var pair = schedule.pairs[key] ?? PairSchedule()
                    var done: [ScheduledWord] = [], retry: [Date] = []
                    for entry in written where isOpen(pair, entry.date) {
                        if pair.shown.contains(entry.word) { retry.append(entry.date); continue }
                        pair.plan(entry)
                        done.append(entry)
                    }
                    schedule.pairs[key] = pair
                    return (done, retry)
                }
            }.value
            planned += done
            remaining = retry
        }
        return planned
    }

    private static let planAttempts = 4
}
