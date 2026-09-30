# Contract: `KeyboardSession` (LiteracyKit)

The extension is an adapter. It owns the host text field and the key layout; everything else is here.

```swift
@MainActor @Observable
public final class KeyboardSession {
    public init(language: any LearningLanguage,
                translator: (any TextTranslating)?,           // nil: nothing can be suggested
                collector: (any KeyboardCollecting)?,         // nil: no sharing permission
                debounce: Duration = .seconds(1))

    public private(set) var composition: String
    public private(set) var suggestions: [Suggestion]          // the translation first, then dictionary words
    public private(set) var status: Status                     // .ready, .translating,
                                                               // .translationUnavailable, .notSaving
    public private(set) var lastCollection: CollectionSummary? // for the brief "new word" marker (FR-017)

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
    public let text: String            // what is inserted
    public let reading: String?        // pinyin (FR-006)
    public let gloss: String?          // short definition, when the text is one dictionary word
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

- A keystroke clears the suggestions at once and shows `.translating`; the text is sent for
  translation only after the pause, and only its final form. A late translation never replaces
  newer text.
- `choose` returns the text even when `collect` throws or `collector` is nil; `status` becomes
  `.notSaving` once per session (FR-018).
- A failed or missing translation gives `.translationUnavailable`; `returnKey()` still returns the
  typed text.
- Nothing typed is kept anywhere but the occasion `choose` builds (FR-024).
