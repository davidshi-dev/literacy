import Foundation

/// The language being learned and the language translations are shown in.
public struct LanguagePair: Equatable, Sendable {
    /// A `LearningLanguages.supported` id.
    public var learning: String
    public var native: Locale.Language

    /// "zh-Hans>en": the one form of a pair in telemetry, for the app, the widgets and the extensions.
    public var telemetryID: String { "\(learning)>\(native.minimalIdentifier)" }

    public init(learning: String, native: Locale.Language) {
        self.learning = learning
        self.native = native
    }

    /// Never derived from the phone's language: the owner's phone may be set to the learning
    /// language itself.
    public static let initial = LanguagePair(learning: LearningLanguages.defaultID,
                                             native: Locale.Language(identifier: "en"))
}

/// Reads and writes the language settings in `UserDefaults`.
/// `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct LanguageSettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private enum Key {
        static let learning = "language.learning"
        static let native = "language.native"
        static let fellBack = "language.fellBack"
    }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Copies the settings from `old` (the app's own defaults, before the keyboard shared them) when
    /// this store has none yet.
    public func adopt(from old: UserDefaults) {
        guard defaults.object(forKey: Key.native) == nil, defaults.object(forKey: Key.learning) == nil else { return }
        for key in [Key.learning, Key.native, Key.fellBack] {
            if let value = old.object(forKey: key) { defaults.set(value, forKey: key) }
        }
    }

    public var pair: LanguagePair {
        get {
            let learning = defaults.string(forKey: Key.learning)
                .flatMap { LearningLanguages.supported.contains($0) ? $0 : nil }
            let native = defaults.string(forKey: Key.native).map(Locale.Language.init(identifier:))
            return LanguagePair(learning: learning ?? LanguagePair.initial.learning,
                                native: native ?? LanguagePair.initial.native)
        }
        nonmutating set {
            defaults.set(newValue.learning, forKey: Key.learning)
            defaults.set(newValue.native.minimalIdentifier, forKey: Key.native)
        }
    }

    /// Set when the chosen native language stopped being supported and was reset to English;
    /// cleared once the owner has been told.
    public var fellBack: Bool {
        get { defaults.bool(forKey: Key.fellBack) }
        nonmutating set { defaults.set(newValue, forKey: Key.fellBack) }
    }
}
