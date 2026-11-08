import Foundation

/// How the user practises (011-word-practice Story 6), kept in shared defaults like `KeyboardSettingsStore`.
public struct PracticePreferences: @unchecked Sendable {
    public static let offKindsKey = "practice.offKinds"
    private static let oldKindsKey = "practice.kinds"
    private static let kindsBeforeSentences: Set<CardKind> = [.read, .writeReading, .chooseMeaning]
    public static let sessionLengthKey = "practice.sessionLength"
    public static let newPerDayKey = "practice.newPerDay"
    public static let sessionLengths = [10, 20, 30]
    public static let newPerDayChoices = [5, 10, 20]

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The card kinds in use: every kind except those the user switched off, and never none. Stored as the kinds
    /// switched off, so a kind added later is on. The old `practice.kinds` (the kinds on, among the first three) is
    /// turned into that on the first read and removed.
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

    private static func stored(_ key: String, in defaults: UserDefaults, allowed: [Int], default value: Int) -> Int {
        let stored = defaults.integer(forKey: key)
        return allowed.contains(stored) ? stored : value
    }

    private static func store(_ value: Int, _ key: String, in defaults: UserDefaults, allowed: [Int]) {
        if allowed.contains(value) { defaults.set(value, forKey: key) }
    }
}
