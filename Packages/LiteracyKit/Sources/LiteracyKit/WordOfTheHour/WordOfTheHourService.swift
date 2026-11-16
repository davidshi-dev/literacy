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
    /// How the set is shuffled into a deck; random unless a test says otherwise.
    public let shuffle: @Sendable ([String]) -> [String]

    public init(file: WordScheduleFile, store: VocabularyStore, language: any LearningLanguage, native: String,
                clock: any WallClock = SystemWallClock(),
                hours: WordOfTheHourSettings = WordOfTheHourSettings(defaults: AppGroup.defaults),
                sentences: (any SentenceSource)? = nil,
                shuffle: @escaping @Sendable ([String]) -> [String] = { $0.shuffled() }) {
        self.file = file
        self.store = store
        self.language = language
        self.native = native
        self.clock = clock
        self.hours = hours
        self.sentences = sentences ?? LanguageSentences(language)
        self.shuffle = shuffle
    }

    private var key: String { WordSchedule.key(language: language.id, native: native) }

    /// Makes every shown word (dated at or before now, not yet collected) a To Learn entry with one word-of-the-hour
    /// sighting, then marks it collected. Safe to run again after a crash between the two steps: the sighting's id is
    /// the schedule entry's, so the store adds nothing twice. A word the user deletes later stays deleted, because
    /// it is marked collected. Only what the store could keep is marked: a word the language no longer teaches is
    /// not saved and stays unmarked. Nothing due reads one small file and writes none. Throws when a write failed,
    /// and then marks nothing collected, so the next run tries again. Runs off the main actor.
    public func collectDue() async throws {
        let (key, now) = (key, clock.now)
        let due = await readPair()?.entries.filter { $0.date <= now && !$0.collected } ?? []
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
        try await update { schedule in
            guard var pair = schedule.pairs[key] else { return }
            pair.markCollected(done)
            pair.prune(now: now)
            schedule.pairs[key] = pair
        }
    }

    /// The word shown now: the last entry dated at or before now; nil before any was planned.
    public func current() async -> ScheduledWord? {
        let now = clock.now
        return await readPair()?.current(at: now)
    }

    /// What the widget draws from now on: the current word at now, then every word planned later. Makes sure each
    /// remaining waking hour of today has a word (the first hour of tomorrow once today's are over) and that a
    /// pair with no word shown yet gets one for now, even outside the hours; outside the hours the last word stays.
    /// Hours already planned keep their words, so running it again, or beside another timeline, adds nothing twice.
    /// Plans only; collecting is `collectDue`. Empty when the language has no word to offer.
    public func timeline() async throws -> [WordTimelineEntry] {
        let now = clock.now
        let before = await readPair()
        if before?.current(at: now) == nil { try await plan(at: [now]) { pair, _ in pair.current(at: now) == nil } }
        let planned = Set(before?.entries.map(\.date) ?? [])
        try await plan(at: wakingHours(after: now).filter { !planned.contains($0) }) { pair, slot in
            !pair.entries.contains { $0.date == slot }
        }
        let pair = await readPair()
        guard let current = pair?.current(at: now) else { return [] }
        let later = (pair?.entries ?? []).filter { $0.date > now }.map { WordTimelineEntry(date: $0.date, word: $0) }
        return [WordTimelineEntry(date: now, word: current)] + later
    }

    /// The next control: collects what is due, shows the deck's next word at once (dated now, never the word just
    /// shown) and collects it. The hours planned later keep their words. nil when no word is left.
    @discardableResult
    public func next() async throws -> ScheduledWord? {
        try await collectDue()
        guard let word = try await plan(at: [clock.now], when: { _, _ in true }).first else { return nil }
        try await collectDue()
        return word
    }

    /// Drops every entry dated after now, for every pair, and returns their words to the deck: the waking hours or
    /// the language pair changed, so the next timeline plans afresh (research R5).
    public func resetFuture() async throws {
        let now = clock.now
        try await update { schedule in
            for key in schedule.pairs.keys { schedule.pairs[key]?.dropFuture(after: now) }
        }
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

    /// Plans the deck's next word for each of `dates`, in order, in one write, each provided `isOpen` still holds
    /// under the file's lock: another timeline may have planned the same hour since, and the file is the one place
    /// that is checked. A date taken meanwhile is dropped. Before drawing it makes this month's set when the pair
    /// has none for it, and takes out the words the user deleted after they were collected. Returns what was
    /// planned (nothing when the language has no word to offer).
    @discardableResult
    private func plan(at dates: [Date], when isOpen: @escaping @Sendable (PairSchedule, Date) -> Bool) async throws -> [ScheduledWord] {
        let (key, sentences, shuffle, month, now) = (key, sentences, shuffle, monthKey(clock.now), clock.now)
        let before = await readPair()
        let held = before?.listed ?? []
        let deleted = held.isEmpty ? [] : held.subtracting(try await listed(among: held))
        let made: [SetWord] = before?.month == month ? [] : try await
            unlisted(count: setSize(at: clock.now), excluding: (before?.deleted ?? []).union(deleted)).map {
                let reading = $0.word.readings.first
                return SetWord(word: $0.word.text, reading: reading?.pronunciation ?? "", meaning: reading?.definitions.first ?? "")
            }
        return try await update { schedule in
            var pair = schedule.pairs[key] ?? PairSchedule()
            pair.makeSet(made, month: month, shuffle: shuffle)
            pair.remove(deleted, after: now)
            var planned: [ScheduledWord] = []
            for date in dates where isOpen(pair, date) {
                guard let entry = pair.draw(at: date, shuffle: shuffle, sentence: { sentences.sentence(containing: $0) }) else { break }
                planned.append(entry)
            }
            schedule.pairs[key] = pair
            return planned
        }
    }

    /// This pair's schedule, read off the main actor.
    private func readPair() async -> PairSchedule? {
        let (file, key) = (file, key)
        return await Task.detached { file.read().pairs[key] }.value
    }

    /// Changes the schedule file under its lock, off the main actor.
    private func update<T: Sendable>(_ change: @escaping @Sendable (inout WordSchedule) -> T) async throws -> T {
        let file = file
        return try await Task.detached { try file.update(change) }.value
    }

    /// The first `count` words of the learning order that are learnable and not in the list, in order, fewer when the
    /// order runs out, from one walk. Words in the list are passed over by a count per batch of the order, so a long
    /// list costs a few light queries, not a dictionary read or a loaded row per word skipped (`StoreWorker.unlisted`).
    /// `excluding` are passed over too (words the user deleted after they were collected).
    func unlisted(count: Int, excluding: Set<String> = []) async throws -> [RankedWord] {
        let (language, native) = (language, native)
        return try await store.offMain { try await $0.unlisted(in: language, native: native, count: count, excluding: excluding) }
    }

    /// Which of `words` are still in the list.
    func listed(among words: Set<String>) async throws -> Set<String> {
        let (language, native) = (language.id, native)
        return try await store.offMain { try await $0.listed(among: words, language: language, native: native) }
    }

    /// "2026-11": the month a set belongs to.
    private func monthKey(_ date: Date) -> String {
        let parts = clock.calendar.dateComponents([.year, .month], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)"
    }

    /// The words-per-month number, cut to the share of the month left (today included) when made mid-month.
    private func setSize(at date: Date) -> Int {
        let calendar = clock.calendar
        let days = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        let left = days - calendar.component(.day, from: date) + 1
        return max(1, Int((Double(hours.wordsPerMonth) * Double(left) / Double(days)).rounded(.up)))
    }
}
