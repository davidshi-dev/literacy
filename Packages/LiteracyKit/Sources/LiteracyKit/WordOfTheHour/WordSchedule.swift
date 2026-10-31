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

/// The plan for one language pair. `shown` holds every word ever planned, so none comes twice.
public struct PairSchedule: Codable, Sendable, Equatable {
    /// By date; the last one dated at or before now is the current word.
    public private(set) var entries: [ScheduledWord] = []
    /// Sorted.
    public private(set) var shown: [String] = []

    public init() {}

    public mutating func plan(_ entry: ScheduledWord) {
        let at = entries.firstIndex { $0.date > entry.date } ?? entries.endIndex
        entries.insert(entry, at: at)
        if !shown.contains(entry.word) { shown.append(entry.word); shown.sort() }
    }

    public mutating func markCollected(_ ids: Set<UUID>) {
        for index in entries.indices where ids.contains(entries[index].id) { entries[index].collected = true }
    }

    public func current(at now: Date) -> ScheduledWord? { entries.last { $0.date <= now } }

    /// Forgets the entries after `now` and lets their words be chosen again (a changed setting or language pair).
    public mutating func dropFuture(after now: Date) {
        let dropped = Set(entries.filter { $0.date > now }.map(\.word))
        entries.removeAll { $0.date > now }
        shown.removeAll { dropped.contains($0) }
    }

    /// Keeps the current entry, the future ones and any not yet collected; the dropped words stay in `shown`.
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
