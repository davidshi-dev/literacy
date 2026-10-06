import Foundation
import KeyboardCommon
import LiteracyKit
import Observation

/// Typing mode: the user types the reading aid and gets the learning language (004-keyboard-translate-and-capture
/// FR-039–FR-046). The letters stay in the bar as a composition with candidates beside it; the decoder
/// supplies both. It refers to no other mode (FR-050) and collects nothing: words typed this way are not
/// collected (FR-053).
@MainActor @Observable
public final class TypingSession: InputMode {
    public private(set) var composition = ""
    public private(set) var items: [BarItem] = []
    public var isWorking: Bool { false }
    public var notice: BarNotice? { nil }
    public var lastCollection: CollectionSummary? { nil }

    /// How many candidates get their reading aid first; the rest of the list follows when it is opened.
    private nonisolated static let readingsShown = 12

    @ObservationIgnored private var decoder: (any ReadingDecoding)?
    @ObservationIgnored private var language: (any LearningLanguage)?
    /// Letters typed before the decoder arrived; they are replayed when it does.
    @ObservationIgnored private var waiting = ""
    /// The letters of a composition the decoder gave no candidate for; they are the only candidate.
    @ObservationIgnored private var rawFallback = false
    @ObservationIgnored private var readings: [String: String] = [:]
    @ObservationIgnored private var generation = 0
    /// The reading aid lookup for the candidates on show; awaited by tests.
    @ObservationIgnored private(set) var pendingReadings: Task<Void, Never>?

    public init() {}

    /// The decoder is loaded. Anything typed meanwhile is replayed now.
    public func attach(decoder: any ReadingDecoding) {
        self.decoder = decoder
        guard !waiting.isEmpty else { return }
        let letters = waiting
        waiting = ""
        apply(decoder.type(letters))
    }

    /// The learning language is loaded: candidates can show their reading aid.
    public func attach(language: any LearningLanguage) {
        self.language = language
        showReadings()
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
    /// letters, an apostrophe splits a syllable (FR-040) and any other mark first inserts the first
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

    /// A tap on a candidate: its text goes in now and the letters it doesn't cover stay (FR-042). An item
    /// that is no longer in the bar (the list changed under the finger) inserts nothing.
    public func choose(_ item: BarItem) -> String {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return "" }
        if rawFallback {
            let letters = rawLetters
            reset()
            return letters
        }
        guard let decoder else { return "" }
        let state = decoder.choose(index)
        apply(state)
        return state.committed ?? item.text
    }

    public func reset() {
        generation += 1
        pendingReadings?.cancel()
        decoder?.reset()
        waiting = ""
        composition = ""
        items = []
        rawFallback = false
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
        let state = decoder.space()
        apply(state)
        return state.committed
    }

    private var rawLetters: String { composition.replacingOccurrences(of: " ", with: "") }

    private func apply(_ state: DecodedState) {
        generation += 1
        composition = state.preedit
        rawFallback = !composition.isEmpty && state.candidates.isEmpty
        if rawFallback {
            items = [BarItem(text: rawLetters, reading: nil, gloss: nil, definitions: [], familiarity: nil)]
        } else {
            items = state.candidates.map {
                BarItem(text: $0, reading: readings[$0], gloss: nil, definitions: [], familiarity: nil)
            }
        }
        showReadings()
    }

    /// The reading aid of the first candidates, found off the main thread after they are on show and given
    /// up at the next key.
    private func showReadings() {
        pendingReadings?.cancel()
        guard let language, !rawFallback else { return }
        let missing = items.prefix(Self.readingsShown).map(\.text).filter { readings[$0] == nil }
        guard !missing.isEmpty else { return }
        let current = generation
        pendingReadings = Task {
            let found = await Task.detached(priority: .userInitiated) { () -> [String: String] in
                var found: [String: String] = [:]
                for text in missing where !Task.isCancelled {
                    let words = language.segmenter.words(in: text)
                    if let reading = language.sentenceReading(of: text, words: words) { found[text] = reading }
                }
                return found
            }.value
            guard !Task.isCancelled, current == generation else { return }
            readings.merge(found) { $1 }
            items = items.map { $0.reading == nil ? BarItem(text: $0.text, reading: readings[$0.text], gloss: nil,
                                                             definitions: [], familiarity: nil) : $0 }
        }
    }
}
