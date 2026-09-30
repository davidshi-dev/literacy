import Foundation

/// One tap in the keyboard's bar: a learning-language word whose definition matches what was typed,
/// or the translation of a phrase or sentence (004-keyboard-translate-and-capture FR-006).
public struct Suggestion: Identifiable, Equatable, Sendable {
    public enum Kind: Sendable { case word, translation }

    public var id: String { "\(kind)-\(text)" }
    public let kind: Kind
    /// What is inserted.
    public let text: String
    /// How it is read (pinyin for Chinese).
    public let reading: String?
    /// The short definition of a word; nil for a translation.
    public let gloss: String?
    /// Every definition of a word, for the long-press (FR-008).
    public let definitions: [String]
    /// A word already in the list (FR-017).
    public let familiarity: Familiarity?
}
