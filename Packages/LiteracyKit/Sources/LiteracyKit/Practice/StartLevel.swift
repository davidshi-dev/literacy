import Foundation

/// The level that new words start from. It is the owner's choice, kept in the app group's
/// `UserDefaults` on this phone, with the count of words that entered practice. The count decides which new word comes
/// from below the level (every 5th word, across practice, the alarm and the gate). With no choice, the level is 1, the easiest.
/// `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct StartLevel: @unchecked Sendable {
    public static let key = "practice.startLevel"
    public static let themesKey = "practice.themes"
    public static let enteredKey = "practice.newWordsEntered"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var level: Int {
        get { max(1, defaults.integer(forKey: Self.key)) }
        nonmutating set { defaults.set(max(1, newValue), forKey: Self.key) }
    }

    /// The themes the owner ticked (lowercase names), whose words share the new words with the level order.
    public var themes: [String] {
        get { defaults.stringArray(forKey: Self.themesKey) ?? [] }
        nonmutating set { defaults.set(newValue, forKey: Self.themesKey) }
    }

    /// The number of words that entered practice, from all callers.
    public var entered: Int { defaults.integer(forKey: Self.enteredKey) }

    private static let lock = NSLock()

    /// Adds one entered word. The read and write use one lock, so callers in this process lose no count.
    func countEntered() {
        Self.lock.withLock { defaults.set(defaults.integer(forKey: Self.enteredKey) + 1, forKey: Self.enteredKey) }
    }
}
