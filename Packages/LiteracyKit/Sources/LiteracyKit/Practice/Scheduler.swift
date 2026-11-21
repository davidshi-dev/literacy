import Foundation

/// What practice remembers about one word (the practice fields of a `WordEntry`).
public struct MemoryState: Equatable, Sendable {
    public var stability: Double?
    public var difficulty: Double?
    public var run: Int
    public var dueAt: Date?
    public var lastAnsweredAt: Date?

    public init(stability: Double? = nil, difficulty: Double? = nil, run: Int = 0, dueAt: Date? = nil,
                lastAnsweredAt: Date? = nil) {
        self.stability = stability
        self.difficulty = difficulty
        self.run = run
        self.dueAt = dueAt
        self.lastAnsweredAt = lastAnsweredAt
    }
}

/// The FSRS-6 memory model (research R1) with its published default parameters and 90% target recall, two
/// grades ("again" for wrong, "good" for right), and the run of right answers that sets familiarity (R2).
/// These are pure functions of a state and a time.
public enum Scheduler {
    /// FSRS-6 default parameters (open-spaced-repetition, MIT; docs/LICENSES.md).
    private static let w: [Double] = [0.2172, 1.1771, 3.2602, 16.1507, 7.0114, 0.57, 2.0966, 0.0069, 1.5261, 0.112,
                                      1.0178, 1.849, 0.1133, 0.3127, 2.2934, 0.2191, 3.0004, 0.7536, 0.3332, 0.1437, 0.2]
    private static let decay = -w[20]
    private static let factor = pow(0.9, 1 / decay) - 1
    private static let day: TimeInterval = 86_400

    /// The state after the word is answered at `now`.
    public static func answer(_ state: MemoryState, correct: Bool, at now: Date) -> MemoryState {
        var next = state
        next.lastAnsweredAt = now
        let grade = correct ? 3.0 : 1.0
        if let stability = state.stability, let difficulty = state.difficulty {
            let elapsed = max(0, now.timeIntervalSince(state.lastAnsweredAt ?? now)) / day
            let retrievability = pow(1 + factor * elapsed / stability, decay)
            next.difficulty = nextDifficulty(difficulty, grade: grade)
            next.stability = correct
                ? afterRecall(stability, difficulty: difficulty, retrievability: retrievability)
                : afterForgetting(stability, difficulty: difficulty, retrievability: retrievability)
        } else {
            next.stability = w[Int(grade) - 1]
            next.difficulty = initialDifficulty(grade)
        }
        next.run = correct ? state.run + 1 : 0
        next.dueAt = now.addingTimeInterval(interval(days: next.stability ?? 1) * day)
        return next
    }

    /// Familiarity 1-4 from a run of right answers: 0-1, 2, 3-4, 5 or more.
    public static func familiarity(forRun run: Int) -> Familiarity {
        switch run {
        case ..<2: .unfamiliar
        case 2: .recognize
        case 3...4: .know
        default: .confident
        }
    }

    /// The run that a word at `level` starts from: the first run that gives that level.
    public static func startingRun(of level: Familiarity) -> Int {
        switch level {
        case .unfamiliar: 0
        case .recognize: 2
        case .know: 3
        case .confident, .fullyFamiliar: 5
        }
    }

    /// The state after the user sets `level` by hand. The run restarts at the level's band, and the schedule
    /// restarts from the typical stability of that band. Level 5 clears the schedule.
    public static func settingFamiliarity(_ level: Familiarity, from state: MemoryState, at now: Date) -> MemoryState {
        var next = state
        next.run = startingRun(of: level)
        guard level != .fullyFamiliar else {
            next.dueAt = nil
            return next
        }
        let stability: Double = switch level {
        case .unfamiliar: 0.5
        case .recognize: 4
        case .know: 14
        default: 30
        }
        next.stability = stability
        next.difficulty = state.difficulty ?? initialDifficulty(3)
        next.dueAt = now.addingTimeInterval(interval(days: stability) * day)
        return next
    }

    /// Whole days, at least one. A word is never due again on the same day.
    private static func interval(days stability: Double) -> Double { max(1, stability.rounded()) }

    private static func initialDifficulty(_ grade: Double) -> Double {
        min(10, max(1, w[4] - exp(w[5] * (grade - 1)) + 1))
    }

    private static func nextDifficulty(_ difficulty: Double, grade: Double) -> Double {
        let stepped = difficulty - w[6] * (grade - 3)
        let damped = difficulty + (stepped - difficulty) * (10 - difficulty) / 9
        let reverted = w[7] * initialDifficulty(4) + (1 - w[7]) * damped
        return min(10, max(1, reverted))
    }

    private static func afterRecall(_ s: Double, difficulty d: Double, retrievability r: Double) -> Double {
        s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp(w[10] * (1 - r)) - 1))
    }

    private static func afterForgetting(_ s: Double, difficulty d: Double, retrievability r: Double) -> Double {
        let forgotten = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp(w[14] * (1 - r))
        return max(0.01, min(forgotten, s))
    }
}
