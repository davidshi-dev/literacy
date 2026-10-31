import Foundation

/// The waking hours a word is planned for (017-daily-word), kept in shared defaults like `PracticePreferences`:
/// a word on each whole hour from the first through the last.
public struct WordOfTheHourSettings: @unchecked Sendable {
    public static let firstHourKey = "wordOfTheHour.firstHour"
    public static let lastHourKey = "wordOfTheHour.lastHour"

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

    private static func stored(_ key: String, in defaults: UserDefaults, default value: Int) -> Int {
        guard defaults.object(forKey: key) != nil else { return value }
        return min(max(defaults.integer(forKey: key), 0), 23)
    }
}
