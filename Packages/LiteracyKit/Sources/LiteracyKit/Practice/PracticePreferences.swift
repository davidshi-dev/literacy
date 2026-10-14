import Foundation

/// How the user practises (011-word-practice Story 6), kept in shared defaults like `KeyboardSettingsStore`.
public struct PracticePreferences: @unchecked Sendable {
    public static let kindsKey = "practice.kinds"
    public static let sessionLengthKey = "practice.sessionLength"
    public static let newPerDayKey = "practice.newPerDay"
    public static let sessionLengths = [10, 20, 30]
    public static let newPerDayChoices = [5, 10, 20]

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The card kinds in use; all until the user turns some off, and never none.
    public var kinds: Set<CardKind> {
        get {
            let stored = (defaults.stringArray(forKey: Self.kindsKey) ?? []).compactMap(CardKind.init(rawValue:))
            return stored.isEmpty ? Set(CardKind.allCases) : Set(stored)
        }
        nonmutating set {
            guard !newValue.isEmpty else { return }
            defaults.set(newValue.map(\.rawValue).sorted(), forKey: Self.kindsKey)
        }
    }

    /// Cards per session: 10, 20 (default) or 30.
    public var sessionLength: Int {
        get { Self.stored(Self.sessionLengthKey, in: defaults, allowed: Self.sessionLengths, default: 20) }
        nonmutating set { Self.store(newValue, Self.sessionLengthKey, in: defaults, allowed: Self.sessionLengths) }
    }

    /// New words per day: 5, 10 (default) or 20.
    public var newPerDay: Int {
        get { Self.stored(Self.newPerDayKey, in: defaults, allowed: Self.newPerDayChoices, default: 10) }
        nonmutating set { Self.store(newValue, Self.newPerDayKey, in: defaults, allowed: Self.newPerDayChoices) }
    }

    private static func stored(_ key: String, in defaults: UserDefaults, allowed: [Int], default value: Int) -> Int {
        let stored = defaults.integer(forKey: key)
        return allowed.contains(stored) ? stored : value
    }

    private static func store(_ value: Int, _ key: String, in defaults: UserDefaults, allowed: [Int]) {
        if allowed.contains(value) { defaults.set(value, forKey: key) }
    }
}
