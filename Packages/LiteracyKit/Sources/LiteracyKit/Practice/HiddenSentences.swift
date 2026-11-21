import Foundation

/// Sentences the owner hid from practice (011 Story 9): never a card's sentence or a hint again on this phone. Kept in
/// `UserDefaults` (the app group's), by text, so it holds for library sentences and survives a sighting's deletion.
/// Nothing is sent anywhere. `@unchecked Sendable`: `UserDefaults` is thread-safe.
public struct HiddenSentences: @unchecked Sendable {
    public static let key = "practice.hiddenSentences"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var texts: Set<String> { Set(defaults.stringArray(forKey: Self.key) ?? []) }

    public func hide(_ text: String) {
        defaults.set(Array(texts.union([text])).sorted(), forKey: Self.key)
    }
}
