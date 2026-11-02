import Foundation

/// The waking hours a word is planned for and the size of the month's set (017-daily-word), kept in shared defaults
/// like `PracticePreferences`: a word on each whole hour from the first through the last.
public struct WordOfTheHourSettings: @unchecked Sendable {
    public static let firstHourKey = "wordOfTheHour.firstHour"
    public static let lastHourKey = "wordOfTheHour.lastHour"

    public static let wordsPerMonthKey = "wordOfTheHour.wordsPerMonth"
    public static let wordsPerMonthSteps = Array(stride(from: 50, through: 300, by: 50))

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The first waking hour, 0-23; 8 until set.
    public var firstHour: Int {
        get { Self.stored(Self.firstHourKey, in: defaults, default: 8) }
        nonmutating set { defaults.set(min(max(newValue, 0), 23), forKey: Self.firstHourKey) }
    }

    /// The last waking hour, never before the first; 22 until set.
    public var lastHour: Int {
        get { max(Self.stored(Self.lastHourKey, in: defaults, default: 22), firstHour) }
        nonmutating set { defaults.set(min(max(newValue, firstHour), 23), forKey: Self.lastHourKey) }
    }

    /// Words in a month's set: 50 to 300 in steps of 50 (a stored number is moved to the nearest step); 150 until set.
    public var wordsPerMonth: Int {
        get {
            guard defaults.object(forKey: Self.wordsPerMonthKey) != nil else { return 150 }
            return Self.nearestStep(defaults.integer(forKey: Self.wordsPerMonthKey))
        }
        nonmutating set { defaults.set(Self.nearestStep(newValue), forKey: Self.wordsPerMonthKey) }
    }

    private static func nearestStep(_ value: Int) -> Int {
        min(max(Int((Double(value) / 50).rounded()) * 50, 50), 300)
    }

    private static func stored(_ key: String, in defaults: UserDefaults, default value: Int) -> Int {
        guard defaults.object(forKey: key) != nil else { return value }
        return min(max(defaults.integer(forKey: key), 0), 23)
    }
}
