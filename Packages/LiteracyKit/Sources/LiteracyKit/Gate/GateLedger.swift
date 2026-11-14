import Foundation

/// The allowed time every gated app gets after its cards (016-app-gate-practice): 5, 15 or 30 minutes, default 15.
public struct GateSettings: @unchecked Sendable {
    public static let key = "gate.allowedMinutes"
    public static let choices = [5, 15, 30]
    public static let defaultMinutes = 15

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var allowedMinutes: Int {
        get { Self.choices.contains(defaults.integer(forKey: Self.key)) ? defaults.integer(forKey: Self.key) : Self.defaultMinutes }
        nonmutating set { if Self.choices.contains(newValue) { defaults.set(newValue, forKey: Self.key) } }
    }
}

/// One gated app's day. `right` counts the right answers toward the open in progress.
public struct GateAppState: Codable, Equatable, Sendable {
    public static let baseCount = 5
    public static let stepCount = 5

    var day: String
    /// Gates passed today: each raises the next count by 5.
    public internal(set) var passes = 0
    public internal(set) var right = 0
    /// Kept across midnight: an app opened before it stays open for the time it was given.
    public internal(set) var allowedUntil: Date?
    /// The right meaning of the last wrong answer, shown with the next card; nil after a right answer.
    public internal(set) var missed: String?

    /// Right answers this open needs: 5, then 10, 15 ... for each pass today.
    public var needed: Int { Self.baseCount + Self.stepCount * passes }
    public var remaining: Int { needed - right }
}

/// What one answer did.
public enum GateOutcome: Equatable, Sendable {
    case right(remaining: Int)
    case wrong(rightMeaning: String)
    case passed(until: Date)
}

/// Every gated app's state, in the shared defaults and keyed by an opaque string the app derives from the app's
/// Screen Time token. Midnight (the clock's calendar) sets every count back to 5.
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
        if state.day != today { state = GateAppState(day: today, allowedUntil: state.allowedUntil) }
        return state
    }

    /// Whether the app is inside its allowed time.
    public func isOpen(_ app: String) -> Bool { state(for: app).allowedUntil.map { $0 > clock.now } ?? false }

    /// Takes back the pass the last right answer made, when the app could not be opened: the app is closed and one
    /// more right answer passes it again.
    func revertPass(for app: String) {
        var state = state(for: app)
        guard state.passes > 0 else { return }
        state.passes -= 1
        state.right = state.needed - 1
        state.allowedUntil = nil
        var everything = all
        everything[app] = state
        defaults.set(try? JSONEncoder().encode(everything), forKey: Self.key)
        GateStats(defaults: defaults, clock: clock).removePass()
    }

    /// Counts one answer. The right one that reaches the needed count opens the app for the allowed time.
    @discardableResult
    public func record(correct: Bool, rightMeaning: String, for app: String) -> GateOutcome {
        var state = state(for: app)
        var outcome = GateOutcome.wrong(rightMeaning: rightMeaning)
        state.missed = correct ? nil : rightMeaning
        var passed = false
        if correct {
            state.right += 1
            outcome = .right(remaining: state.remaining)
            if state.remaining <= 0 {
                let until = clock.now.addingTimeInterval(Double(GateSettings(defaults: defaults).allowedMinutes) * 60)
                state.passes += 1
                state.right = 0
                state.allowedUntil = until
                outcome = .passed(until: until)
                passed = true
            }
        }
        var everything = all
        everything[app] = state
        defaults.set(try? JSONEncoder().encode(everything), forKey: Self.key)
        GateStats(defaults: defaults, clock: clock).add(passed: passed)
        return outcome
    }
}

private extension GateAppState {
    init(day: String, allowedUntil: Date? = nil) {
        self.day = day
        self.allowedUntil = allowedUntil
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

/// Story 3: the day's tallies in the shared defaults, the last 14 days kept.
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

    func removePass() {
        var days = days
        let key = Self.dayKey(clock.now, calendar: clock.calendar)
        guard var tally = days[key], tally.passes > 0 else { return }
        tally.passes -= 1
        days[key] = tally
        defaults.set(try? JSONEncoder().encode(days), forKey: Self.key)
    }

    public var today: GateTally { days[Self.dayKey(clock.now, calendar: clock.calendar)] ?? GateTally() }

    /// The calendar week that holds today.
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
