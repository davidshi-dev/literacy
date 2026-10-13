import Foundation

/// Translates one piece of text, for the keyboard's phrase and sentence suggestions.
public protocol TextTranslating: Sendable {
    /// Throws `TranslationNotInstalled` if the language pack is missing.
    func translate(_ text: String) async throws -> String
}
