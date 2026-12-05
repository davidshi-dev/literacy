import Foundation
import KeyboardCommon
import LiteracyKit
import Observation

/// Typing mode: the user types the reading aid and gets the learning language. The letters stay in the bar as a composition with candidates beside it; the decoder
/// supplies both. It refers to no other mode and collects nothing: words typed this way are not
/// collected.
@MainActor @Observable
public final class TypingSession: InputMode {
    public private(set) var composition = ""
    public private(set) var items: [BarItem] = [] {
        didSet { if oldValue.isEmpty, !items.isEmpty { onBarShown?() } }
    }
    /// Called each time the bar goes from nothing to suggestions.
    @ObservationIgnored public var onBarShown: (() -> Void)?
    public var isWorking: Bool { false }
    public var notice: BarNotice? { nil }
    public var lastCollection: CollectionSummary? { nil }

    /// How many candidates get their reading aid first; the rest of the list follows when it is opened.
    private nonisolated static let readingsShown = 12

    @ObservationIgnored private var loadedDecoder: (any ReadingDecoding)?
    /// The engine, or nil while none is loaded or its restarts failed: the engine-failed state, letters as typed.
    private var decoder: (any ReadingDecoding)? { loadedDecoder.flatMap { $0.isRunning ? $0 : nil } }
    @ObservationIgnored private var language: (any LearningLanguage)?
    /// Letters typed before the decoder arrived; they are replayed when it does.
    @ObservationIgnored private var waiting = ""
    /// The letters of a composition the decoder gave no candidate for; they are the only candidate.
    @ObservationIgnored private var rawFallback = false
    /// Where each item in the bar came from: the decoder's candidate (some are left out), or a word or
    /// sentence captured in the app that covers the first `letters` letters of the input.
    private enum Source { case decoder(Int), captured(letters: Int) }
    @ObservationIgnored private var sources: [Source] = []
    @ObservationIgnored private var captured: (any CapturedPhrases)?
    /// What the decoder last said, so the bar can be rebuilt when the captured phrases arrive after letters were typed.
    @ObservationIgnored private var lastState: DecodedState?
    /// What is known of a candidate: how it is read and what it means (found off the main thread).
    private struct Detail: Sendable {
        var reading: String?
        var gloss: String?
        var definitions: [String] = []
    }

    @ObservationIgnored private var translator: (any TextTranslating)?
    @ObservationIgnored private var details: [String: Detail] = [:]
    /// Translations of whole candidates, by text: the best one after a pause, others when asked.
    @ObservationIgnored private var translations: [String: String] = [:]
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let debounce: Duration
    /// The reading and meaning lookup for the candidates on show; awaited by tests.
    @ObservationIgnored private(set) var pendingReadings: Task<Void, Never>?
    /// The translation of the best candidate; awaited by tests.
    @ObservationIgnored private(set) var pendingTranslation: Task<Void, Never>?

    /// How long typing must pause before the best candidate is translated, as in search.
    public nonisolated static let defaultDebounce = Duration.milliseconds(400)

    public init(debounce: Duration = TypingSession.defaultDebounce) {
        self.debounce = debounce
    }

    /// The decoder is loaded. It outlives the keyboard's view and is shared by every session, so it starts
    /// clean, and anything typed meanwhile is replayed after.
    public func attach(decoder: any ReadingDecoding) {
        if let current = loadedDecoder, current === decoder { return }
        decoder.reset()
        loadedDecoder = decoder
        guard decoder.isRunning, !waiting.isEmpty else { return }
        let letters = waiting
        waiting = ""
        apply(decoder.type(letters))
    }

    /// The words and sentences captured in the app are loaded: they come first among the candidates,
    /// including for letters already typed.
    public func attach(captured: any CapturedPhrases) {
        self.captured = captured
        if let lastState, !lastState.preedit.isEmpty { apply(lastState) }
    }

    /// The learning language is loaded: candidates can show their reading aid and meaning.
    public func attach(language: any LearningLanguage) {
        self.language = language
        showDetails()
    }

    /// Turns the learning language into the user's, to say what a candidate means; nil when it can't.
    public func attach(translator: (any TextTranslating)?) {
        self.translator = translator
        scheduleTranslation()
    }

    // MARK: Keys

    public func type(_ text: String) {
        let letters = text.lowercased()
        guard let decoder else {
            waiting += letters
            composition = waiting
            items = []
            return
        }
        apply(decoder.type(letters))
    }

    public func space() -> HostEdit? {
        guard !composition.isEmpty else { return .insert(" ") }
        return commitFirst().map { .insert($0) }
    }

    public func backspace() -> HostEdit? {
        guard !composition.isEmpty else { return .deleteBackward }
        if let decoder {
            apply(decoder.backspace())
        } else {
            waiting.removeLast()
            composition = waiting
        }
        return nil
    }

    public func returnKey() -> HostEdit {
        guard !composition.isEmpty else { return .insert("\n") }
        let letters = rawLetters
        reset()
        return .insert(letters)
    }

    /// Without letters typed, a mark goes in as the language writes it and anything else as it is. With
    /// letters, an apostrophe splits a syllable and any other mark first inserts the first
    /// candidate.
    public func symbol(_ text: String) -> [HostEdit] {
        let mark = language?.punctuation(for: text) ?? text
        guard !composition.isEmpty else { return [.insert(mark)] }
        if text == "'", let decoder {
            apply(decoder.type(text))
            return []
        }
        return (commitFirst().map { [HostEdit.insert($0)] } ?? []) + [.insert(mark)]
    }

    /// A tap on a candidate: its text goes in now and the letters it doesn't cover stay. An item
    /// that is no longer in the bar (the list changed under the finger) inserts nothing.
    public func choose(_ item: BarItem) -> String {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return "" }
        if rawFallback {
            let letters = rawLetters
            reset()
            return letters
        }
        guard let decoder else { return "" }
        if case .captured(let letters) = sources[index] {
            // The decoder doesn't know this text: it is inserted here and the letters it covers are dropped.
            let rest = String(rawLetters.filter(\.isLetter).dropFirst(letters))
            decoder.reset()
            apply(rest.isEmpty ? DecodedState(preedit: "", candidates: [], committed: nil) : decoder.type(rest))
            return item.text
        }
        guard case .decoder(let candidate) = sources[index] else { return "" }
        let state = decoder.choose(candidate)
        apply(state)
        return state.committed ?? item.text
    }

    public func reset() {
        details = [:]; translations = [:]
        generation += 1
        pendingReadings?.cancel()
        pendingTranslation?.cancel()
        decoder?.reset()
        lastState = nil
        waiting = ""
        composition = ""
        items = []
        rawFallback = false
        sources = []
    }

    // MARK: State

    /// The text of the first candidate, inserted by space or a mark; the letters as typed when there is no
    /// engine or no candidate.
    private func commitFirst() -> String? {
        guard let decoder, !rawFallback else {
            let letters = rawLetters
            reset()
            return letters
        }
        if case .captured = sources.first, let first = items.first { return choose(first) }
        let state = decoder.space()
        apply(state)
        return state.committed
    }

    private var rawLetters: String { composition.replacingOccurrences(of: " ", with: "") }

    private func apply(_ state: DecodedState) {
        generation += 1
        lastState = state
        composition = state.preedit
        rawFallback = !composition.isEmpty && state.candidates.isEmpty
        if rawFallback {
            sources = []
            items = [BarItem(text: rawLetters, reading: nil, gloss: nil, definitions: [], familiarity: nil)]
        } else {
            let leading = capturedPhrases(preedit: state.preedit)
            let shown = Self.shown(state.candidates, preedit: state.preedit)
            sources = leading.map { .captured(letters: $0.letters) } + shown.map { .decoder($0) }
            items = leading.map { item(for: $0.text) } + shown.map { item(for: state.candidates[$0]) }
        }
        showDetails()
    }

    /// Captured words and sentences that spell the whole input or its start, whole input and longer ones first. A single syllable is not offered for the start of a longer input.
    private func capturedPhrases(preedit: String) -> [(text: String, letters: Int)] {
        guard let captured else { return [] }
        let syllables = preedit.split(whereSeparator: { $0 == " " || $0 == "'" })
        var found: [(text: String, letters: Int)] = []
        for count in stride(from: syllables.count, through: 1, by: -1) {
            if count == 1, syllables.count > 1 { break }
            let letters = syllables.prefix(count).joined()
            for text in captured.texts(forLetters: letters) where !found.contains(where: { $0.text == text }) {
                found.append((text, letters.count))
            }
        }
        return Array(found.prefix(Self.capturedShown))
    }

    /// At most this many captured phrases lead the bar, so the decoder's best stay in view.
    private nonisolated static let capturedShown = 3

    /// The candidates to show, by index: with two or more syllables a single character is left out
    /// as long as a longer candidate exists.
    private static func shown(_ candidates: [String], preedit: String) -> [Int] {
        let syllables = preedit.split(whereSeparator: { $0 == " " || $0 == "'" }).count
        guard syllables >= 2, candidates.contains(where: { $0.count > 1 }) else { return Array(candidates.indices) }
        return candidates.indices.filter { candidates[$0].count > 1 }
    }

    private func item(for text: String) -> BarItem {
        let detail = details[text]
        return BarItem(text: text, reading: detail?.reading, gloss: detail?.gloss ?? translations[text],
                       definitions: detail?.definitions ?? [], familiarity: nil)
    }

    /// What an item means: the dictionary's definitions for a word, else a translation, asked for
    /// now if it isn't known yet.
    public func explain(_ item: BarItem) async -> [String] {
        if !item.definitions.isEmpty { return item.definitions }
        if let known = translations[item.text] { return [known] }
        guard let translator, let text = try? await translator.translate(item.text), !text.isEmpty else { return [] }
        translations[item.text] = text
        items = items.map { $0.text == item.text ? self.item(for: $0.text) : $0 }
        return [text]
    }

    /// The reading aid and meaning of the first candidates, found off the main thread after they are on show
    /// and given up at the next key. A word's meaning is the dictionary's; a longer candidate gets its
    /// translation, for the best one, after a pause.
    private func showDetails() {
        pendingReadings?.cancel()
        guard let language, !rawFallback else { return }
        let missing = items.prefix(Self.readingsShown).map(\.text).filter { details[$0] == nil }
        guard !missing.isEmpty else { return scheduleTranslation() }
        let current = generation
        pendingReadings = Task {
            let found = await Task.detached(priority: .userInitiated) { () -> [String: Detail] in
                var found: [String: Detail] = [:]
                for text in missing where !Task.isCancelled {
                    let words = language.segmenter.words(in: text)
                    var detail = Detail(reading: language.sentenceReading(of: text, words: words))
                    if words.count == 1, words[0].text == text {
                        detail.gloss = words[0].readings.first?.definitions.first
                        detail.definitions = words[0].readings.flatMap(\.definitions)
                    }
                    found[text] = detail
                }
                return found
            }.value
            guard !Task.isCancelled, current == generation else { return }
            details.merge(found) { $1 }
            items = items.map { item(for: $0.text) }
            scheduleTranslation()
        }
    }

    /// The best candidate's meaning, when the dictionary has none for it and typing has paused.
    private func scheduleTranslation() {
        pendingTranslation?.cancel()
        guard let translator, !rawFallback, let best = items.first, best.gloss == nil else { return }
        let current = generation
        let text = best.text
        pendingTranslation = Task {
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, current == generation,
                  let translated = try? await translator.translate(text), !translated.isEmpty,
                  !Task.isCancelled, current == generation else { return }
            translations[text] = translated
            items = items.map { $0.text == text ? item(for: text) : $0 }
        }
    }
}
