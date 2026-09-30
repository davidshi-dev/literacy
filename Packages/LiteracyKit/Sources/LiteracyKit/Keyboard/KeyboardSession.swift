import Foundation
import Observation

/// What the keyboard does between key taps and the host field: the composition, the suggestions
/// for it, and collecting what is inserted (004-keyboard-translate-and-capture). The extension
/// forwards taps, shows the state and writes the returned text; it holds no logic.
@MainActor @Observable
public final class KeyboardSession {
    public enum Status: Equatable {
        case ready
        /// Nothing matches; the typed text can still be inserted (FR-006).
        case noMatch
        case translating
        /// No translation available: word suggestions only.
        case translationUnavailable
        /// The last insertion wasn't saved; shown once per session (FR-018).
        case notSaving
    }

    public private(set) var composition = ""
    public private(set) var suggestions: [Suggestion] = []
    public private(set) var status = Status.ready
    /// Set by the last insertion that collected words, for the brief "new word" marker (FR-017).
    public private(set) var lastCollection: CollectionSummary?

    /// "English → Chinese" when the dictionary's definitions aren't in the native language (FR-010).
    public var directionLabel: String? {
        guard language.definitionLanguage.languageCode != native.languageCode else { return nil }
        return "\(LanguageNames.englishShort(language.definitionLanguage)) → \(LanguageNames.englishShort(language.locale))"
    }

    private let language: any LearningLanguage
    private let native: Locale.Language
    private let translator: (any TextTranslating)?
    private let collector: (any KeyboardCollecting)?
    private let debounce: Duration
    private var generation = 0
    private var saidNotSaving = false
    /// The wait-and-translate for the current composition; awaited by tests.
    private(set) var pendingTranslation: Task<Void, Never>?

    private static let wordLimit = 8

    /// `translator` nil: no phrase translation. `collector` nil: no sharing permission.
    public init(language: any LearningLanguage, native: Locale.Language, translator: (any TextTranslating)?,
                collector: (any KeyboardCollecting)?, debounce: Duration = .milliseconds(350)) {
        self.language = language
        self.native = native
        self.translator = translator
        self.collector = collector
        self.debounce = debounce
    }

    /// A change the host field must make.
    public enum HostEdit: Equatable, Sendable {
        case insert(String)
        case deleteBackward
    }

    /// A letter: it joins the composition.
    public func type(_ text: String) {
        composition += text
        refresh()
    }

    /// Space extends the composition so multi-word meanings can be typed (FR-009); with nothing
    /// composed it is an ordinary space.
    public func space() -> HostEdit? {
        guard !composition.isEmpty else { return .insert(" ") }
        type(" ")
        return nil
    }

    /// Deletes from the composition, or from the host field when nothing is composed.
    public func backspace() -> HostEdit? {
        guard !composition.isEmpty else { return .deleteBackward }
        composition.removeLast()
        refresh()
        return nil
    }

    /// Return inserts the typed text as it is, and collects nothing (FR-009).
    public func returnKey() -> HostEdit {
        .insert(composition.isEmpty ? "\n" : commitTyped())
    }

    /// Numbers and symbols go straight to the host field, after any typed text.
    public func symbol(_ text: String) -> [HostEdit] {
        (composition.isEmpty ? [] : [.insert(commitTyped())]) + [.insert(text)]
    }

    private func commitTyped() -> String {
        let text = composition
        clear()
        return text
    }

    /// A tap: the text to insert. Its words are collected with the typed text as the example
    /// (FR-015, FR-016); if that fails the text is inserted anyway (FR-018).
    public func choose(_ suggestion: Suggestion) -> String {
        let occasion = Collector.occasion(inserting: suggestion.text, typed: composition, language: language)
        clear()
        lastCollection = nil
        if let collector, let summary = try? collector.collect(occasion) {
            lastCollection = summary
        } else if !saidNotSaving {
            saidNotSaving = true
            status = .notSaving
        }
        return suggestion.text
    }

    private func clear() {
        generation += 1
        pendingTranslation?.cancel()
        composition = ""
        suggestions = []
        status = .ready
    }

    private func refresh() {
        generation += 1
        pendingTranslation?.cancel()
        let typed = composition.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return clearSuggestions() }

        let words = language.words(meaning: typed, limit: Self.wordLimit)
        let known = collector?.familiarities(for: words.map(\.text)) ?? [:]
        suggestions = words.map { word in
            Suggestion(kind: .word, text: word.text, reading: word.readings.first?.pronunciation,
                       gloss: word.readings.first?.definitions.first,
                       definitions: word.readings.flatMap(\.definitions), familiarity: known[word.text])
        }
        let isPhrase = typed.contains(" ")
        if isPhrase, translator != nil {
            status = .translating
            translate(typed)
        } else {
            status = isPhrase ? .translationUnavailable : (suggestions.isEmpty ? .noMatch : .ready)
        }
    }

    private func clearSuggestions() {
        suggestions = []
        status = .ready
    }

    /// After the typing pause, unless a later keystroke has made the text stale.
    private func translate(_ text: String) {
        guard let translator else { return }
        let current = generation
        pendingTranslation = Task {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            let result: String?
            do { result = try await translator.translate(text) } catch { result = nil }
            guard current == generation else { return }
            if let translation = result {
                let words = language.segmenter.words(in: translation)
                suggestions.append(Suggestion(kind: .translation, text: translation,
                                              reading: language.sentenceReading(of: translation, words: words),
                                              gloss: nil, definitions: [], familiarity: nil))
                status = .ready
            } else {
                status = .translationUnavailable
            }
        }
    }
}
