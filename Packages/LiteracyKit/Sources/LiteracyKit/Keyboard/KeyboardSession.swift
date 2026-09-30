import Foundation
import Observation

/// What the keyboard does between key taps and the host field: the composition, the translation
/// suggested for it, and collecting what is inserted (004-keyboard-translate-and-capture). The
/// extension forwards taps, shows the state and writes the returned text; it holds no logic.
@MainActor @Observable
public final class KeyboardSession {
    public enum Status: Equatable {
        case ready
        /// From the first keystroke until the translation arrives (FR-006).
        case translating
        /// No translation: not installed, or it failed. The typed text can still be inserted.
        case translationUnavailable
        /// The last insertion wasn't saved; shown once per session (FR-018).
        case notSaving
    }

    public private(set) var composition = ""
    public private(set) var suggestions: [Suggestion] = []
    public private(set) var status = Status.ready
    /// Set by the last insertion that collected words, for the brief "new word" marker (FR-017).
    public private(set) var lastCollection: CollectionSummary?

    private let language: any LearningLanguage
    private let translator: (any TextTranslating)?
    private let collector: (any KeyboardCollecting)?
    private let debounce: Duration
    private var generation = 0
    private var saidNotSaving = false
    /// The wait-and-translate for the current composition; awaited by tests.
    private(set) var pendingTranslation: Task<Void, Never>?

    /// `translator` nil: nothing can be suggested. `collector` nil: no sharing permission.
    public init(language: any LearningLanguage, translator: (any TextTranslating)?,
                collector: (any KeyboardCollecting)?, debounce: Duration = .seconds(1)) {
        self.language = language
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

    /// Space extends the composition so phrases can be typed (FR-009); with nothing composed it is
    /// an ordinary space.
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

    private func commitTyped() -> String {
        let text = composition
        clear()
        return text
    }

    private func clear() {
        generation += 1
        pendingTranslation?.cancel()
        composition = ""
        suggestions = []
        status = .ready
    }

    /// Translates the text once typing has paused, unless a later keystroke has made it stale. The
    /// old suggestion goes at once, so a stale one can't be tapped.
    private func refresh() {
        generation += 1
        pendingTranslation?.cancel()
        suggestions = []
        let typed = composition.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return status = .ready }
        guard let translator else { return status = .translationUnavailable }

        status = .translating
        let current = generation
        let language = language
        let debounce = debounce
        pendingTranslation = Task {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            let translation: String?
            do { translation = try await translator.translate(typed) } catch { translation = nil }
            guard let translation, !translation.isEmpty else {
                if current == generation { status = .translationUnavailable }
                return
            }
            // Splitting the translation is CPU work: keep it off the main thread.
            let detail = await Task.detached { Detail(of: translation, in: language) }.value
            guard current == generation else { return }
            let familiarity = collector?.familiarities(for: [translation])[translation]
            suggestions = [Suggestion(text: translation, reading: detail.reading,
                                      gloss: detail.word?.readings.first?.definitions.first,
                                      definitions: detail.word?.readings.flatMap(\.definitions) ?? [],
                                      familiarity: familiarity)]
            status = .ready
        }
    }

    /// The reading of a translation, and its word when it is exactly one.
    private struct Detail: Sendable {
        let reading: String?
        let word: WordToken?

        init(of text: String, in language: any LearningLanguage) {
            let words = language.segmenter.words(in: text)
            reading = language.sentenceReading(of: text, words: words)
            word = words.count == 1 && words[0].text == text ? words[0] : nil
        }
    }
}
