import Foundation

/// Sentences that the owner hid from practice. They never show again as a card's sentence or a hint on this phone. They are kept in
/// `UserDefaults` (the app group's), by text, so this works for library sentences and stays after a sighting is deleted.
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
