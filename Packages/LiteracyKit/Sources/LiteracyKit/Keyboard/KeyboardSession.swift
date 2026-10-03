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
        /// No translation: not installed, or it failed. Dictionary words may still be suggested, and
        /// the typed text can be inserted.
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
    /// The wait, translation and lookup for the current composition; awaited by tests.
    private(set) var pendingSuggestions: Task<Void, Never>?

    /// How long typing must pause before suggestions are asked for (FR-006).
    public nonisolated static let defaultDebounce = Duration.milliseconds(400)

    /// `translator` nil: dictionary words only. `collector` nil: no sharing permission.
    private nonisolated static let wordLimit = 5
    /// Dictionary phrases are short; a longer text is only translated.
    private nonisolated static let maxLookupWords = 4

    public init(language: any LearningLanguage, translator: (any TextTranslating)?,
                collector: (any KeyboardCollecting)?, debounce: Duration = KeyboardSession.defaultDebounce) {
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

    /// Numbers and symbols join the typed text, like space, so nothing is inserted until return or a
    /// suggestion; with nothing typed they go straight to the host field.
    public func symbol(_ text: String) -> [HostEdit] {
        guard !composition.isEmpty else { return [.insert(text)] }
        type(text)
        return []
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
        pendingSuggestions?.cancel()
        composition = ""
        suggestions = []
        status = .ready
    }

    /// After the typing pause, unless a later keystroke has made the text stale: Apple's translation
    /// first, then dictionary words whose definitions match. The old suggestions go at once, so a
    /// stale one can't be tapped.
    private func refresh() {
        generation += 1
        pendingSuggestions?.cancel()
        suggestions = []
        let typed = composition.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return status = .ready }

        status = .translating
        let current = generation
        let language = language
        let translator = translator
        let debounce = debounce
        let wordCount = typed.split(separator: " ").count
        pendingSuggestions = Task {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            let signposts = KeyboardSignposts.signposter
            let interval = signposts.beginInterval("PauseToSuggestion")
            defer { signposts.endInterval("PauseToSuggestion", interval) }
            async let translated = Self.translation(of: typed, with: translator)
            // Off the main thread: the lookup and the splitting are CPU work.
            let words: [WordToken] = wordCount > Self.maxLookupWords ? [] : await Task.detached {
                language.words(meaning: typed, limit: Self.wordLimit)
            }.value
            let translation = await translated
            let detail = await Task.detached { translation.map { Detail(of: $0, in: language) } }.value
            guard current == generation else { return }

            var found: [Suggestion] = []
            if let translation, let detail {
                found.append(Suggestion(text: translation, reading: detail.reading,
                                        gloss: detail.word?.readings.first?.definitions.first,
                                        definitions: detail.word?.readings.flatMap(\.definitions) ?? [],
                                        familiarity: nil))
            }
            // A dictionary word equal to the translation would only repeat it.
            found += words.filter { $0.text != translation }.map { word in
                Suggestion(text: word.text, reading: word.readings.first?.pronunciation,
                           gloss: word.readings.first?.definitions.first,
                           definitions: word.readings.flatMap(\.definitions), familiarity: nil)
            }
            let known = collector?.familiarities(for: found.map(\.text)) ?? [:]
            suggestions = found.map { $0.withFamiliarity(known[$0.text]) }
            status = translation == nil ? .translationUnavailable : .ready
        }
    }

    private static func translation(of text: String, with translator: (any TextTranslating)?) async -> String? {
        guard let translator, let result = try? await translator.translate(text), !result.isEmpty else { return nil }
        return result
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
