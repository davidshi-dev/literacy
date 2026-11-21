import Foundation

/// One week of a list's growth (020-progress-report). Weeks start on Monday, local time.
public struct WeekReport: Equatable, Sendable, Identifiable {
    public let weekStart: Date
    /// Words at familiarity 1 to 5 at the end of the week.
    public let levelCounts: [Int]
    /// Distinct words seen in a passage this week.
    public let wordsMet: Int
    /// Words first seen this week.
    public let newWords: Int
    /// Distinct words answered this week.
    public let wordsPractised: Int
    /// Cards answered this week, repeats of a wrong word included.
    public let answers: Int
    public let answersRight: Int
    /// Share of the words in the week's passages at familiarity 3 or higher. Nil with no passages.
    public let coverage: Double?

    public var id: Date { weekStart }
    public var percentRight: Int? { answers == 0 ? nil : Int((Double(answersRight) / Double(answers) * 100).rounded()) }

    public init(weekStart: Date, levelCounts: [Int], wordsMet: Int, newWords: Int, wordsPractised: Int, answers: Int,
                answersRight: Int, coverage: Double?) {
        self.weekStart = weekStart
        self.levelCounts = levelCounts
        self.wordsMet = wordsMet
        self.newWords = newWords
        self.wordsPractised = wordsPractised
        self.answers = answers
        self.answersRight = answersRight
        self.coverage = coverage
    }
}

/// A word whose level changed this week.
public struct LevelMove: Equatable, Sendable {
    public let text: String
    public let from: Familiarity
    public let to: Familiarity
    public var isUp: Bool { to.rawValue > from.rawValue }
}

/// Every week from the first one with data to this one (last), and the words that moved a level this week.
public struct ProgressReport: Equatable, Sendable {
    public let weeks: [WeekReport]
    public let moved: [LevelMove]
    public var thisWeek: WeekReport { weeks[weeks.count - 1] }
}

/// What the report needs of a list, as plain values read in one fetch per model (the words are numbered by position).
struct ProgressFacts: Sendable {
    struct Word: Sendable { let text: String, createdAt: Date, level: Familiarity }
    struct Answer: Sendable { let word: Int, at: Date, correct: Bool, isRepeat: Bool }
    struct Sighting: Sendable { let at: Date, words: [Int] }
    var words: [Word] = []
    var answers: [Answer] = []
    var sightings: [Sighting] = []
}

extension ProgressReport {
    /// A list's report at `now`. `closed` are the weeks already written: they are used as they are and never
    /// recomputed. `toClose` are the ended weeks that were not written yet.
    ///
    /// A word's past levels are replayed from its dated answers through `Scheduler`'s rule (research R1). Before its
    /// first answer a word counts as unfamiliar. A word with no answer has a level set by hand, which has no date, so
    /// it counts at that level from the week it was created. This week's counts use each word's level as stored now.
    static func build(_ facts: ProgressFacts, closed: [Date: WeekReport], now: Date, calendar: Calendar)
        -> (report: ProgressReport, toClose: [WeekReport]) {
        var calendar = calendar
        calendar.firstWeekday = 2
        func start(of date: Date) -> Date { calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date }
        let thisStart = start(of: now)

        let earliest = (facts.words.map(\.createdAt) + facts.answers.map(\.at) + facts.sightings.map(\.at)).min() ?? now
        var starts: [Date] = []
        var next = start(of: earliest)
        while next <= thisStart {
            starts.append(next)
            guard let following = calendar.date(byAdding: .weekOfYear, value: 1, to: next) else { break }
            next = following
        }

        var timelines = [Int: [(at: Date, level: Familiarity)]]()
        var state = [Int: MemoryState]()
        for answer in facts.answers.filter({ !$0.isRepeat }).sorted(by: { $0.at < $1.at }) {
            let after = Scheduler.answer(state[answer.word] ?? MemoryState(), correct: answer.correct, at: answer.at)
            state[answer.word] = after
            timelines[answer.word, default: []].append((answer.at, Scheduler.familiarity(forRun: after.run)))
        }
        /// The word's level just before `time`. Nil if the word did not exist yet.
        func level(of word: Int, before time: Date) -> Familiarity? {
            guard facts.words[word].createdAt < time else { return nil }
            guard let timeline = timelines[word] else { return facts.words[word].level }
            return timeline.last { $0.at < time }?.level ?? .unfamiliar
        }

        func week(_ weekStart: Date) -> WeekReport {
            let end = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart) ?? .distantFuture
            let isCurrent = weekStart == thisStart
            func levelAtEnd(_ word: Int) -> Familiarity? {
                isCurrent ? facts.words[word].level : level(of: word, before: end)
            }
            var counts = [Int](repeating: 0, count: Familiarity.allCases.count)
            for word in facts.words.indices { if let level = levelAtEnd(word) { counts[level.rawValue - 1] += 1 } }
            let answers = facts.answers.filter { $0.at >= weekStart && $0.at < end }
            let met = Set(facts.sightings.filter { $0.at >= weekStart && $0.at < end }.flatMap(\.words))
            let readable = met.filter { (levelAtEnd($0)?.rawValue ?? 0) >= Familiarity.know.rawValue }
            return WeekReport(
                weekStart: weekStart, levelCounts: counts, wordsMet: met.count,
                newWords: facts.words.filter { $0.createdAt >= weekStart && $0.createdAt < end }.count,
                wordsPractised: Set(answers.map(\.word)).count, answers: answers.count,
                answersRight: answers.filter(\.correct).count,
                coverage: met.isEmpty ? nil : Double(readable.count) / Double(met.count))
        }

        var weeks: [WeekReport] = []
        var toClose: [WeekReport] = []
        for weekStart in starts {
            if weekStart < thisStart, let kept = closed[weekStart] {
                weeks.append(kept)
            } else {
                let built = week(weekStart)
                weeks.append(built)
                if weekStart < thisStart { toClose.append(built) }
            }
        }
        if weeks.last?.weekStart != thisStart { weeks.append(week(thisStart)) }

        let moved: [LevelMove] = timelines.keys.compactMap { word in
            guard let from = level(of: word, before: thisStart), let to = timelines[word]?.last?.level, from != to else { return nil }
            return LevelMove(text: facts.words[word].text, from: from, to: to)
        }.sorted { $0.text < $1.text }
        return (ProgressReport(weeks: weeks, moved: moved), toClose)
    }
}
