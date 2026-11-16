import Foundation
import KeyboardCommon
import LiteracyKit
import Observation

/// Search mode: what the keyboard does between key taps and the host field while the user types their
/// own language to find a word: the composition, the translation suggested for it, and collecting what
/// is inserted. It refers to no other
/// mode.
@MainActor @Observable
public final class SearchSession: InputMode {
    public enum Status: Equatable {
        case ready
        /// From the first keystroke until the translation arrives.
        case translating
        /// No translation: not installed, or it failed. Dictionary words may still be suggested, and
        /// the typed text can be inserted.
        case translationUnavailable
        /// The last insertion wasn't saved (the list can't be opened, or the save failed); shown once per session.
        case notSaving
    }

    public private(set) var composition = ""
    public private(set) var items: [BarItem] = [] {
        didSet { if oldValue.isEmpty, !items.isEmpty { onBarShown?() } }
    }
    /// Called each time the bar goes from nothing to suggestions.
    @ObservationIgnored public var onBarShown: (() -> Void)?
    public private(set) var status = Status.ready
    public var isWorking: Bool { status == .translating }
    public var notice: BarNotice? {
        switch status {
        case .translationUnavailable: .translationUnavailable
        case .notSaving: .notSaving
        case .ready, .translating: nil
        }
    }
    /// Set by the last insertion that collected words, for the brief "new word" marker.
    public private(set) var lastCollection: CollectionSummary?

    /// Nil until `attach` gives them: the keys work from the first moment, suggestions and saving follow
    /// when the dictionary, the translator and the list are loaded.
    private var language: (any LearningLanguage)?
    private var translator: (any TextTranslating)?
    private var collector: (any KeyboardCollecting)?
    /// False until the list is attached or known to be unavailable; insertions wait for it.
    private var collectorKnown: Bool
    private var waitingToCollect: [NewOccasion] = []
    private let debounce: Duration
    private var generation = 0
    private var saidNotSaving = false
    /// The wait, translation and lookup for the current composition; awaited by tests.
    private(set) var pendingSuggestions: Task<Void, Never>?
    /// The save after the last `choose`; awaited by tests.
    private(set) var pendingCollection: Task<Void, Never>?

    /// How long typing must pause before suggestions are asked for.
    public nonisolated static let defaultDebounce = Duration.milliseconds(400)

    /// `translator` nil: dictionary words only. `collector` nil: the list can't be opened.
    private nonisolated static let wordLimit = 5
    /// Dictionary phrases are short; a longer text is only translated.
    private nonisolated static let maxLookupWords = 4

    public init(language: any LearningLanguage, translator: (any TextTranslating)?,
                collector: (any KeyboardCollecting)?, debounce: Duration = SearchSession.defaultDebounce) {
        self.language = language
        self.translator = translator
        self.collector = collector
        collectorKnown = true
        self.debounce = debounce
    }

    /// A session whose language, translator and list arrive later through `attach`.
    public init(debounce: Duration = SearchSession.defaultDebounce) {
        collectorKnown = false
        self.debounce = debounce
    }

    /// The dictionary and translator are loaded (or the pair changed). Anything typed meanwhile gets its
    /// suggestions now.
    public func attach(language: any LearningLanguage, translator: (any TextTranslating)?) {
        self.language = language
        self.translator = translator
        if !composition.isEmpty { refresh() }
    }

    /// The list is open, or nil when it can't be opened. Words chosen before
    /// this are saved now.
    public func attach(collector: (any KeyboardCollecting)?) {
        self.collector = collector
        collectorKnown = true
        guard !waitingToCollect.isEmpty else { return }
        let waiting = waitingToCollect
        waitingToCollect = []
        pendingCollection = Task { for occasion in waiting { await collect(occasion) } }
    }

    /// A letter: it joins the composition.
    public func type(_ text: String) {
        composition += text
        refresh()
    }

    /// Space extends the composition so phrases can be typed; with nothing composed it is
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

    /// Return inserts the typed text as it is, and collects nothing.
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

    /// A tap: the text to insert, returned at once. Its words are collected afterwards, with the typed
    /// text as the example; if that fails the text was inserted anyway.
    /// The result arrives in `lastCollection` or `status`.
    public func choose(_ item: BarItem) -> String {
        let occasion = language.map { Collector.occasion(inserting: item.text, typed: composition, language: $0) }
        clear()
        lastCollection = nil
        if let occasion { pendingCollection = Task { await collect(occasion) } }
        return item.text
    }

    /// The definitions found with the suggestion.
    public func explain(_ item: BarItem) async -> [String] {
        item.definitions.isEmpty ? item.gloss.map { [$0] } ?? [] : item.definitions
    }

    /// The save, after the text is in the field. The one `await` here is where a collector that saves in
    /// the background is waited for.
    private func collect(_ occasion: NewOccasion) async {
        guard collectorKnown else { return waitingToCollect.append(occasion) }
        if let collector, let summary = try? await collector.collect(occasion) {
            lastCollection = summary
        } else if !saidNotSaving, composition.isEmpty {
            saidNotSaving = true
            status = .notSaving
        }
    }

    private func commitTyped() -> String {
        let text = composition
        clear()
        return text
    }

    /// The keyboard appears for a field: nothing composed, nothing said yet about saving.
    public func reset() {
        clear()
        saidNotSaving = false
    }

    /// Drops what was typed, keeping what was already said about saving.
    public func cancel() { clear() }

    private func clear() {
        generation += 1
        pendingSuggestions?.cancel()
        composition = ""
        items = []
        status = .ready
    }

    /// After the typing pause, unless a later keystroke has made the text stale: Apple's translation
    /// first, then dictionary words whose definitions match. The old suggestions go at once, so a
    /// stale one can't be tapped.
    private func refresh() {
        generation += 1
        pendingSuggestions?.cancel()
        items = []
        let typed = composition.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return status = .ready }

        status = .translating
        // No dictionary yet: `attach` asks again when it arrives.
        guard let language else { return }
        let current = generation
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
            // Off the main thread, and given up at the next key: the lookup and the splitting are CPU work.
            let words: [WordToken] = wordCount > Self.maxLookupWords ? []
                : await Self.offMain { language.words(meaning: typed, limit: Self.wordLimit) } ?? []
            guard !Task.isCancelled else { return }
            let translation = await translated
            guard !Task.isCancelled else { return }
            let detail = translation == nil ? nil : await Self.offMain { Detail(of: translation!, in: language) }
            guard !Task.isCancelled, current == generation else { return }

            var found: [BarItem] = []
            if let translation, let detail {
                found.append(BarItem(text: translation, reading: detail.reading,
                                        gloss: detail.word?.readings.first?.definitions.first,
                                        definitions: detail.word?.readings.flatMap(\.definitions) ?? [],
                                        familiarity: nil))
            }
            // A dictionary word equal to the translation would only repeat it.
            found += words.filter { $0.text != translation }.map { word in
                BarItem(text: word.text, reading: word.readings.first?.pronunciation,
                           gloss: word.readings.first?.definitions.first,
                           definitions: word.readings.flatMap(\.definitions), familiarity: nil)
            }
            let known = collector?.familiarities(for: found.map(\.text)) ?? [:]
            items = found.map { $0.withFamiliarity(known[$0.text]) }
            status = translation == nil ? .translationUnavailable : .ready
        }
    }

    /// Runs `work` off the main thread. Cancelling the caller cancels the work if it hasn't started, and
    /// the result is nil then, so a stale lookup is skipped and never published.
    private static func offMain<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T? {
        let task = Task.detached(priority: .userInitiated) { Task.isCancelled ? nil : work() }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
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
