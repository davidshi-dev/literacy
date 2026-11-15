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
    /// The app is open: the allowed time of use is not used up. Kept across midnight (an app in use keeps what is left);
    /// the monitor closes it when the time of use runs out. Leaving the app does not close it.
    public internal(set) var open = false
    /// Every right answer was given but the phone would not lift the block: no cards are asked until it is fixed.
    public internal(set) var liftFailed = false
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
    case passed
    /// The last right answer could not open the app (the phone would not lift the block).
    case unlockFailed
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
        if state.day != today { state = GateAppState(day: today, open: state.open, liftFailed: state.liftFailed) }
        return state
    }

    /// Whether the app is inside its allowed time of use.
    public func isOpen(_ app: String) -> Bool { state(for: app).open }

    /// The allowed time of use ran out (or the day's watch ended): the app is closed and its next open needs the next count.
    func timeUp(for app: String) { change(app) { $0.open = false } }

    /// The pass was earned but the phone would not lift the block: the app stays closed.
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
                state.passes += 1
                state.right = 0
                state.open = true
                outcome = .passed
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
    init(day: String, open: Bool = false, liftFailed: Bool = false) {
        self.day = day
        self.open = open
        self.liftFailed = liftFailed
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
