import Foundation

/// One word planned for an hour (017-daily-word, data-model.md). `id` is also the sighting's id, so a word is
/// collected once however often collection runs.
public struct ScheduledWord: Codable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let word: String
    /// What the widget draws, so drawing reads no dictionary.
    public let reading: String
    public let meaning: String
    public let sentence: String?
    public var collected: Bool

    public init(id: UUID, date: Date, word: String, reading: String, meaning: String, sentence: String?, collected: Bool) {
        self.id = id
        self.date = date
        self.word = word
        self.reading = reading
        self.meaning = meaning
        self.sentence = sentence
        self.collected = collected
    }
}

/// One word of the month's set, with what the widget draws.
public struct SetWord: Codable, Sendable, Equatable {
    public let word: String
    public let reading: String
    public let meaning: String

    public init(word: String, reading: String, meaning: String) {
        self.word = word
        self.reading = reading
        self.meaning = meaning
    }
}

/// The plan for one language pair: the month's set, the deck it is played from, and the hours planned.
public struct PairSchedule: Codable, Sendable, Equatable {
    /// By date; the last one dated at or before now is the current word.
    public private(set) var entries: [ScheduledWord] = []
    /// The month the set was made for ("2026-11"); nil before any set.
    public private(set) var month: String?
    /// The month's words, in the order of the learning order.
    public private(set) var set: [SetWord] = []
    /// The words of the set not yet played in this shuffle; the next one is drawn from here, and when it is empty
    /// the set is shuffled again.
    public private(set) var deck: [String] = []
    /// The words collected into the To Learn list, kept across months so a later deletion is still noticed. Showing
    /// one again collects nothing.
    public private(set) var listed: Set<String> = []
    /// The words the user deleted from the list after they were collected, kept across months so no later set
    /// offers them again. It grows only by the user's own deletions, never by the hour.
    public private(set) var deleted: Set<String> = []

    public init() {}

    public mutating func plan(_ entry: ScheduledWord) {
        let at = entries.firstIndex { $0.date > entry.date } ?? entries.endIndex
        entries.insert(entry, at: at)
    }

    /// Starts the month's set and plays it as a new deck. Does nothing when this month already has one (another
    /// timeline made it first).
    public mutating func makeSet(_ words: [SetWord], month: String, shuffle: ([String]) -> [String]) {
        guard self.month != month else { return }
        self.month = month
        set = words
        deck = shuffle(words.map(\.word))
    }

    /// Takes words out of the set and the deck: the user deleted them from the list after they were collected.
    /// They are remembered, so the next months' sets leave them out too, and their hours planned after `now` go.
    public mutating func remove(_ words: Set<String>, after now: Date) {
        guard !words.isEmpty else { return }
        deleted.formUnion(words)
        set.removeAll { words.contains($0.word) }
        deck.removeAll { words.contains($0) }
        entries.removeAll { words.contains($0.word) && $0.date > now }
        listed.subtract(words)
    }

    /// Plans the deck's next word at `date`: every word of the set once before any repeats, then the set is shuffled
    /// again. The word before it is passed over once so the same word never shows twice in a row (unless the set
    /// has only that word). A word already in the list, or planned earlier and not yet collected, is entered as
    /// collected: a repeat adds nothing to the list. A word planned for a later hour and not yet collected is
    /// collected by this showing instead, so the later hour adds nothing either. nil when the set is empty.
    public mutating func draw(at date: Date, shuffle: ([String]) -> [String], sentence: (String) -> String?) -> ScheduledWord? {
        guard !set.isEmpty else { return nil }
        if deck.isEmpty { deck = shuffle(set.map(\.word)) }
        let previous = entries.last { $0.date <= date }?.word
        let index = deck.firstIndex { $0 != previous } ?? 0
        let text = deck.remove(at: index)
        guard let item = set.first(where: { $0.word == text }) else { return nil }
        let repeated = listed.contains(text) || entries.contains { $0.word == text && !$0.collected && $0.date < date }
        let entry = ScheduledWord(id: UUID(), date: date, word: text, reading: item.reading, meaning: item.meaning,
                                  sentence: sentence(text), collected: repeated)
        for index in entries.indices where entries[index].word == text && entries[index].date > date { entries[index].collected = true }
        plan(entry)
        return entry
    }

    public mutating func markCollected(_ ids: Set<UUID>) {
        for index in entries.indices where ids.contains(entries[index].id) {
            entries[index].collected = true
            listed.insert(entries[index].word)
        }
    }

    public func current(at now: Date) -> ScheduledWord? { entries.last { $0.date <= now } }

    /// Forgets the entries after `now` and puts their words back at the front of the deck, in their order (a
    /// changed setting or language pair).
    public mutating func dropFuture(after now: Date) {
        let dropped = entries.filter { $0.date > now }.map(\.word)
        entries.removeAll { $0.date > now }
        var back: [String] = []
        for word in dropped where !back.contains(word) && set.contains(where: { $0.word == word }) { back.append(word) }
        deck = back + deck.filter { !back.contains($0) }
    }

    /// Keeps the current entry, the future ones and any not yet collected.
    public mutating func prune(now: Date) {
        let current = self.current(at: now)
        entries.removeAll { $0.collected && $0.date < (current?.date ?? .distantPast) }
    }
}

public struct WordSchedule: Codable, Sendable, Equatable {
    /// Keyed by `WordSchedule.key(language:native:)`.
    public var pairs: [String: PairSchedule] = [:]

    public init() {}

    public static func key(language: String, native: String) -> String { "\(language)|\(native)" }
}

/// `wordofthehour.json` in the App Group: the app, the widget and the intent all read and write it, so every
/// read-modify-write runs under `NSFileCoordinator` and two writers never lose an entry.
public struct WordScheduleFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// The app's file; the temporary directory when the group isn't entitled.
    public static var shared: WordScheduleFile {
        WordScheduleFile(url: (AppGroup.container ?? FileManager.default.temporaryDirectory).appending(path: "wordofthehour.json"))
    }

    /// A missing or unreadable file is an empty schedule.
    public func read() -> WordSchedule {
        var result = WordSchedule()
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { Self.load($0, into: &result) }
        return result
    }

    /// Runs `change` on the current schedule and writes the result, atomically, as one coordinated step. Throws when
    /// the step could not run or the write failed, so a caller never treats an unsaved change as saved.
    @discardableResult
    public func update<T>(_ change: (inout WordSchedule) -> T) throws -> T {
        var outcome: Result<T, Error>?
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &error) { url in
            var schedule = WordSchedule()
            Self.load(url, into: &schedule)
            let value = change(&schedule)
            outcome = Result { try JSONEncoder().encode(schedule).write(to: url, options: .atomic) }.map { value }
        }
        if let error { throw error }
        guard let outcome else { throw CocoaError(.fileWriteUnknown) }
        return try outcome.get()
    }

    private static func load(_ url: URL, into schedule: inout WordSchedule) {
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(WordSchedule.self, from: data) {
            schedule = decoded
        }
    }
}
