import Foundation

/// How the user practises, kept in shared defaults like `KeyboardSettingsStore`.
public struct PracticePreferences: @unchecked Sendable {
    public static let offKindsKey = "practice.offKinds"
    private static let oldKindsKey = "practice.kinds"
    private static let kindsBeforeSentences: Set<CardKind> = [.read, .writeReading, .chooseMeaning]
    public static let sessionLengthKey = "practice.sessionLength"
    public static let newPerDayKey = "practice.newPerDay"
    public static let nudgeKey = "practice.nudgeMinutes"
    public static let sessionLengths = [10, 20, 30]
    public static let newPerDayChoices = [5, 10, 20]

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The card kinds in use: all kinds except those that the user switched off, and never none. It stores the kinds
    /// that are off, so a kind added later is on. The first read converts the old `practice.kinds` (the kinds on, among the first three)
    /// to this form and removes it.
    public var kinds: Set<CardKind> {
        get {
            convertOldKinds()
            let off = Set((defaults.stringArray(forKey: Self.offKindsKey) ?? []).compactMap(CardKind.init(rawValue:)))
            let on = Set(CardKind.allCases).subtracting(off)
            return on.isEmpty ? Set(CardKind.allCases) : on
        }
        nonmutating set {
            guard !newValue.isEmpty else { return }
            convertOldKinds()
            defaults.set(Set(CardKind.allCases).subtracting(newValue).map(\.rawValue).sorted(), forKey: Self.offKindsKey)
        }
    }

    private func convertOldKinds() {
        guard let old = defaults.stringArray(forKey: Self.oldKindsKey) else { return }
        defaults.removeObject(forKey: Self.oldKindsKey)
        let on = Set(old.compactMap(CardKind.init(rawValue:)))
        guard !on.isEmpty, defaults.object(forKey: Self.offKindsKey) == nil else { return }
        defaults.set(Self.kindsBeforeSentences.subtracting(on).map(\.rawValue).sorted(), forKey: Self.offKindsKey)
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

    /// The daily talk reminder's time as minutes after midnight; nil (the default) is off.
    public var nudgeMinutes: Int? {
        get { defaults.object(forKey: Self.nudgeKey) as? Int }
        nonmutating set { if let newValue { defaults.set(min(max(newValue, 0), 1439), forKey: Self.nudgeKey) } else { defaults.removeObject(forKey: Self.nudgeKey) } }
    }

    private static func stored(_ key: String, in defaults: UserDefaults, allowed: [Int], default value: Int) -> Int {
        let stored = defaults.integer(forKey: key)
        return allowed.contains(stored) ? stored : value
    }

    private static func store(_ value: Int, _ key: String, in defaults: UserDefaults, allowed: [Int]) {
        if allowed.contains(value) { defaults.set(value, forKey: key) }
    }
}
