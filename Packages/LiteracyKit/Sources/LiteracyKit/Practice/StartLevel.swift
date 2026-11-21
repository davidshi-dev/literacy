import Foundation

/// The level new words start from (024-word-levels, Story 3): the owner's choice, kept in the app group's
/// `UserDefaults` on this phone, with the count of words that have entered practice, which sets which new word comes
/// from below the level (every 5th, across practice, the alarm and the gate). No choice is level 1, the easiest.
/// `@unchecked Sendable`: `UserDefaults` is thread-safe.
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

    /// How many words have entered practice, from every caller.
    public var entered: Int { defaults.integer(forKey: Self.enteredKey) }

    private static let lock = NSLock()

    /// Adds one entered word. The read and write happen under one lock, so callers in this process lose no count.
    func countEntered() {
        Self.lock.withLock { defaults.set(defaults.integer(forKey: Self.enteredKey) + 1, forKey: Self.enteredKey) }
    }
}
