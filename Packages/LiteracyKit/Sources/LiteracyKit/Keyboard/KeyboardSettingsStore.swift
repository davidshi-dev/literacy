import Foundation

/// The keyboard's settings, kept in the shared defaults so the app can change them
/// (004-keyboard-translate-and-capture FR-027).
/// `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct KeyboardSettingsStore: @unchecked Sendable {
    public static let hapticsKey = "keyboard.haptics"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Tactile feedback on every key tap; on until turned off.
    public var haptics: Bool {
        get { defaults.object(forKey: Self.hapticsKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.hapticsKey) }
    }
}
