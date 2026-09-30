# Contract: `KeyboardSession` (LiteracyKit)

The extension is an adapter. It owns the host text field and the key layout; everything else is here.

```swift
@MainActor @Observable
public final class KeyboardSession {
    public init(language: any LearningLanguage, native: Locale.Language,
                translator: (any TextTranslating)?,           // nil: no phrase translation
                collector: (any KeyboardCollecting)?,         // nil: no sharing permission
                debounce: Duration = .milliseconds(350))

    public private(set) var composition: String
    public private(set) var suggestions: [Suggestion]          // the translation first, then words
    public private(set) var status: Status                     // .ready, .noMatch, .translating,
                                                               // .translationUnavailable, .notSaving
    public private(set) var lastCollection: CollectionSummary? // for the brief "new word" marker (FR-017)
    public var directionLabel: String?                         // "English → Chinese" (FR-010)

    public enum HostEdit: Equatable { case insert(String), deleteBackward }

    public func type(_ text: String)                           // a letter joins the composition
    public func space() -> HostEdit?                           // extends the composition (FR-009)
    public func backspace() -> HostEdit?                       // composition first, then the host field
    public func returnKey() -> HostEdit                        // inserts the typed text as it is (FR-009)
    public func symbol(_ text: String) -> [HostEdit]           // numbers and symbols insert directly
    /// Tap: the text to write; collects its words (FR-015, FR-016). Clears the bar.
    public func choose(_ suggestion: Suggestion) -> String
}

public struct Suggestion: Identifiable, Equatable, Sendable {
    public enum Kind { case word, translation }
    public let kind: Kind
    public let text: String            // what is inserted
    public let reading: String?        // pinyin (FR-006)
    public let gloss: String?          // short definition; nil for a translation
    public let definitions: [String]   // all definitions, for the long-press (FR-008)
    public let familiarity: Familiarity?   // FR-017; nil if not in the list
}

@MainActor
public protocol KeyboardCollecting {
    /// One occasion per insertion. Throws when the word can't be saved.
    func collect(_ occasion: NewOccasion) throws -> CollectionSummary
    func familiarities(for words: [String]) -> [String: Familiarity]
}
```

Rules the tests pin down:

- Word lookups run off the main thread; a newer keystroke discards a stale result. Any typed text is
  sent for translation after the pause; a word suggestion equal to the translation is dropped.

- `choose` returns the text even when `collect` throws or `collector` is nil; `status` becomes
  `.notSaving` once per session (FR-018).
- No suggestion, typed text unchanged: `status == .noMatch`, `commitTyped()` still returns the text.
- Nothing typed is kept anywhere but the occasion `choose` builds (FR-024).
- A newer keystroke cancels the pending translation; a late translation never replaces newer
  suggestions.
