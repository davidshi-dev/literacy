import Foundation

/// One suggestion in the keyboard's bar: the translation of what was typed, or a dictionary word
/// whose definition matches it (004-keyboard-translate-and-capture FR-006).
public struct Suggestion: Identifiable, Equatable, Sendable {
    public var id: String { text }
    /// What is inserted.
    public let text: String
    /// How it is read (pinyin for Chinese).
    public let reading: String?
    /// When the translation is one dictionary word: its short definition, and all of them for the
    /// long-press (FR-008). Empty otherwise.
    public let gloss: String?
    public let definitions: [String]
    /// A word already in the list (FR-017).
    public let familiarity: Familiarity?

    func withFamiliarity(_ familiarity: Familiarity?) -> Suggestion {
        Suggestion(text: text, reading: reading, gloss: gloss, definitions: definitions, familiarity: familiarity)
    }
}
