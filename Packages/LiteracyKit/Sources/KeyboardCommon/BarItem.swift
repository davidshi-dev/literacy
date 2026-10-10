import Foundation
import LiteracyKit

/// One entry in the keyboard's bar or list: a candidate for typed letters, or a suggestion for typed
/// meaning (the translation, or a dictionary word whose definition matches), 004-keyboard-translate-and-capture
/// FR-006 and FR-041.
public struct BarItem: Identifiable, Equatable, Sendable {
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

    public init(text: String, reading: String?, gloss: String?, definitions: [String], familiarity: Familiarity?) {
        self.text = text
        self.reading = reading
        self.gloss = gloss
        self.definitions = definitions
        self.familiarity = familiarity
    }

    public func withFamiliarity(_ familiarity: Familiarity?) -> BarItem {
        BarItem(text: text, reading: reading, gloss: gloss, definitions: definitions, familiarity: familiarity)
    }
}
