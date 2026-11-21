import Foundation

/// The level new words start from (024-word-levels, Story 3): the owner's choice, kept in `UserDefaults` (the app
/// group's) on this phone, with the count of new words chosen so far, which sets which one comes from below the
/// level (every 5th, across practice, the alarm and the gate). No choice is level 1, the easiest. Practice, the alarm and the gate read it when they
/// choose their cards. `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct StartLevel: @unchecked Sendable {
    public static let key = "practice.startLevel"
    public static let enteredKey = "practice.newWordsEntered"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var level: Int {
        get { max(1, defaults.integer(forKey: Self.key)) }
        nonmutating set { defaults.set(max(1, newValue), forKey: Self.key) }
    }

    /// How many new words have been chosen to enter practice, from every caller.
    public var entered: Int {
        get { defaults.integer(forKey: Self.enteredKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.enteredKey) }
    }
}
