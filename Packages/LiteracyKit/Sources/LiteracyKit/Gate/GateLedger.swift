import Foundation

/// The allowed time that each gated app gets after its cards: 5, 15 or 30 minutes. The default is 15.
public struct GateSettings: @unchecked Sendable {
    public static let key = "gate.allowedMinutes"
    public static let choices = [5, 15, 30]
    public static let defaultMinutes = 15

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public static let lockoutKey = "gate.lockoutMinutes"
    /// 0 is Off.
    public static let lockoutChoices = [0, 5, 15, 30]
    public static let defaultLockoutMinutes = 15

    /// How long an app is locked after five wrong answers in a row: Off (0), 5, 15 or 30 minutes.
    public var lockoutMinutes: Int {
        get {
            defaults.object(forKey: Self.lockoutKey) != nil && Self.lockoutChoices.contains(defaults.integer(forKey: Self.lockoutKey))
                ? defaults.integer(forKey: Self.lockoutKey) : Self.defaultLockoutMinutes
        }
        nonmutating set { if Self.lockoutChoices.contains(newValue) { defaults.set(newValue, forKey: Self.lockoutKey) } }
    }

    public var allowedMinutes: Int {
        get { Self.choices.contains(defaults.integer(forKey: Self.key)) ? defaults.integer(forKey: Self.key) : Self.defaultMinutes }
        nonmutating set { if Self.choices.contains(newValue) { defaults.set(newValue, forKey: Self.key) } }
    }
}

/// One gated app's day. `right` counts the right answers for the open in progress.
public struct GateAppState: Codable, Equatable, Sendable {
    public static let baseCount = 5
    public static let stepCount = 5
    /// The number of wrong answers in a row that lock the app.
    public static let wrongRunLimit = 5

    var day: String
    /// Gates passed today. Each one increases the next count by 5.
    public internal(set) var passes = 0
    public internal(set) var right = 0
    /// The app is open: the allowed time of use is not used. It stays across midnight (an app in use keeps the time that is left).
    /// The monitor closes it when the time of use ends. Leaving the app does not close it.
    public internal(set) var open = false
    /// All right answers were given but the phone did not lift the block. No cards are asked until this is fixed.
    public internal(set) var liftFailed = false
    /// The right meaning of the last wrong answer, shown with the next card. Nil after a right answer.
    public internal(set) var missed: String?
    /// The reading of that word (pinyin for Chinese), shown with the right meaning.
    public internal(set) var missedReading: String?
    /// Wrong answers in a row. A right answer or a lock resets it.
    public internal(set) var wrongRun = 0
    /// Locked for guessing until this time (stays across midnight). Nil if never locked.
    public internal(set) var lockedUntil: Date?

    /// Right answers that this open needs: 5, then 10, 15 ... for each pass today.
    public var needed: Int { Self.baseCount + Self.stepCount * passes }
    public var remaining: Int { needed - right }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        passes = try c.decode(Int.self, forKey: .passes)
        right = try c.decode(Int.self, forKey: .right)
        open = try c.decode(Bool.self, forKey: .open)
        liftFailed = try c.decode(Bool.self, forKey: .liftFailed)
        missed = try c.decodeIfPresent(String.self, forKey: .missed)
        missedReading = try c.decodeIfPresent(String.self, forKey: .missedReading)
        wrongRun = try c.decodeIfPresent(Int.self, forKey: .wrongRun) ?? 0
        lockedUntil = try c.decodeIfPresent(Date.self, forKey: .lockedUntil)
    }
}

/// What one answer did.
public enum GateOutcome: Equatable, Sendable {
    case right(remaining: Int)
    case wrong(rightMeaning: String)
    case passed
    /// The wrong answer was the fifth in a row. The app is locked until then.
    case locked(until: Date)
    /// The last right answer could not open the app (the phone did not lift the block).
    case unlockFailed
}

/// The state of each gated app, in the shared defaults, with an opaque string key that the app derives from the app's
/// Screen Time token. At midnight (the clock's calendar), each count returns to 5.
public struct GateLedger: @unchecked Sendable {
    public static let key = "gate.apps"

    private let defaults: UserDefaults
    private let clock: any WallClock

    public init(defaults: UserDefaults, clock: any WallClock = SystemWallClock()) {
        self.defaults = defaults
        self.clock = clock
    }

    private var today: String { GateStats.dayKey(clock.now, calendar: clock.calendar) }

    private var all: [String: GateAppState] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: GateAppState].self, from: $0) } ?? [:]
    }

    /// The app's state for today.
    public func state(for app: String) -> GateAppState {
        guard var state = all[app] else { return GateAppState(day: today) }
        if state.day != today { state = GateAppState(day: today, open: state.open, liftFailed: state.liftFailed, lockedUntil: state.lockedUntil) }
        return state
    }

    /// When the app's lock for guessing ends. Nil if it is not locked now.
    public func lockedUntil(for app: String) -> Date? {
        state(for: app).lockedUntil.flatMap { $0 > clock.now ? $0 : nil }
    }

    /// Whether the app is inside its allowed time of use.
    public func isOpen(_ app: String) -> Bool { state(for: app).open }

    /// The allowed time of use ended (or the day's watch ended). The app is closed and its next open needs the next count.
    func timeUp(for app: String) { change(app) { $0.open = false } }

    /// The user earned the pass but the phone did not lift the block. The app stays closed.
    func failLift(for app: String) { change(app) { $0.open = false; $0.liftFailed = true } }

    /// The block was lifted after an earlier failure.
    func liftSucceeded(for app: String) { change(app) { $0.open = true; $0.liftFailed = false } }

    private func change(_ app: String, _ body: (inout GateAppState) -> Void) {
        var state = state(for: app)
        body(&state)
        var everything = all
        everything[app] = state
        defaults.set(try? JSONEncoder().encode(everything), forKey: Self.key)
    }

    /// Counts one answer. The right answer that reaches the needed count opens the app for the allowed time. The
    /// `GateAppState.wrongRunLimit`th wrong answer in a row locks the app for `lockoutMinutes` (0 locks nothing).
    @discardableResult
    public func record(correct: Bool, rightMeaning: String, reading: String? = nil, lockoutMinutes: Int = 0, for app: String) -> GateOutcome {
        var outcome = GateOutcome.wrong(rightMeaning: rightMeaning)
        var passed = false
        change(app) { state in
            state.missed = correct ? nil : rightMeaning
            state.missedReading = correct ? nil : reading
            state.wrongRun = correct ? 0 : state.wrongRun + 1
            guard correct else {
                if state.wrongRun >= GateAppState.wrongRunLimit, lockoutMinutes > 0 {
                    let until = clock.now.addingTimeInterval(Double(lockoutMinutes) * 60)
                    state.lockedUntil = until
                    state.wrongRun = 0
                    outcome = .locked(until: until)
                }
                return
            }
            state.right += 1
            outcome = .right(remaining: state.remaining)
            if state.remaining <= 0 {
                state.passes += 1
                state.right = 0
                state.open = true
                outcome = .passed
                passed = true
            }
        }
        GateStats(defaults: defaults, clock: clock).add(passed: passed)
        return outcome
    }
}

private extension GateAppState {
    init(day: String, open: Bool = false, liftFailed: Bool = false, lockedUntil: Date? = nil) {
        self.day = day
        self.open = open
        self.liftFailed = liftFailed
        self.lockedUntil = lockedUntil
    }
}

/// Gates passed and cards answered (right or wrong) in a period.
public struct GateTally: Codable, Equatable, Sendable {
    public var passes = 0
    public var answered = 0

    public init(passes: Int = 0, answered: Int = 0) {
        self.passes = passes
        self.answered = answered
    }
}

/// The day's totals in the shared defaults. It keeps the last 14 days.
public struct GateStats: @unchecked Sendable {
    public static let key = "gate.days"
    static let daysKept = 14

    private let defaults: UserDefaults
    private let clock: any WallClock

    public init(defaults: UserDefaults, clock: any WallClock = SystemWallClock()) {
        self.defaults = defaults
        self.clock = clock
    }

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private var days: [String: GateTally] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: GateTally].self, from: $0) } ?? [:]
    }

    var dayCount: Int { days.count }

    func add(passed: Bool) {
        var days = days
        let key = Self.dayKey(clock.now, calendar: clock.calendar)
        var tally = days[key] ?? GateTally()
        tally.answered += 1
        if passed { tally.passes += 1 }
        days[key] = tally
        for old in days.keys.sorted().dropLast(Self.daysKept) { days[old] = nil }
        defaults.set(try? JSONEncoder().encode(days), forKey: Self.key)
    }

    public var today: GateTally { days[Self.dayKey(clock.now, calendar: clock.calendar)] ?? GateTally() }

    /// The calendar week that has today.
    public var thisWeek: GateTally {
        guard let week = clock.calendar.dateInterval(of: .weekOfYear, for: clock.now) else { return today }
        let days = days
        var total = GateTally()
        var day = week.start
        while day < week.end {
            if let tally = days[Self.dayKey(day, calendar: clock.calendar)] {
                total.passes += tally.passes
                total.answered += tally.answered
            }
            day = clock.calendar.date(byAdding: .day, value: 1, to: day) ?? week.end
        }
        return total
    }
}
