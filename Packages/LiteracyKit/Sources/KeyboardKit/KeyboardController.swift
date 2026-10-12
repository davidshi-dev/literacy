import Foundation
import KeyboardCommon
import KeyboardSearch
import KeyboardTyping
import LiteracyKit
import Observation

/// The keyboard's two modes and the switch between them (004-keyboard-translate-and-capture FR-047–FR-049):
/// typing by reading aid, which is the default, and search by meaning, opened by holding the space bar.
/// It sends each key to the mode on show and holds nothing of either mode's logic (FR-050). The extension
/// draws what it exposes and writes the edits it returns.
@MainActor @Observable
public final class KeyboardController: InputMode {
    public enum Mode: Equatable, Sendable { case typing, search }

    public private(set) var mode = Mode.typing
    /// What a long press found, shown until anything else is done (FR-008). Showing it changes nothing about
    /// what is typed or offered.
    public private(set) var meaning: Meaning?

    @ObservationIgnored private let typing: TypingSession
    @ObservationIgnored private let search: SearchSession
    @ObservationIgnored private var explained: BarItem?
    /// The translation a long press waits for; awaited by tests.
    @ObservationIgnored private(set) var pendingMeaning: Task<Void, Never>?
    /// False for a language that isn't typed by its reading aid: the keyboard is search only.
    @ObservationIgnored private var typesByReading = true

    public init(typing: TypingSession = TypingSession(), search: SearchSession = SearchSession()) {
        self.typing = typing
        self.search = search
    }

    private var active: any InputMode { mode == .typing ? typing : search }

    // MARK: Loading

    /// The dictionary, translator and language are loaded (or the pair changed).
    /// `translator` turns the user's language into the learning language (search); `meaningTranslator` turns
    /// the learning language into the user's, to say what a candidate means (typing).
    public func attach(language: any LearningLanguage, translator: (any TextTranslating)?,
                       meaningTranslator: (any TextTranslating)? = nil) {
        search.attach(language: language, translator: translator)
        typing.attach(language: language)
        typing.attach(translator: meaningTranslator)
        attach(typesByReading: language.typesByReading)
    }

    func attach(typesByReading: Bool) {
        self.typesByReading = typesByReading
        if !typesByReading { mode = .search }
    }

    /// The list is open, or nil when it can't be opened. Only search collects (FR-053).
    public func attach(collector: (any KeyboardCollecting)?) { search.attach(collector: collector) }

    /// The pinyin engine is loaded; letters typed meanwhile are replayed.
    public func attach(decoder: any ReadingDecoding) { typing.attach(decoder: decoder) }

    /// Words and sentences captured in the app, which typing offers first (FR-051).
    public func attach(captured: any CapturedPhrases) { typing.attach(captured: captured) }

    // MARK: Modes

    /// The space bar was held (FR-047): search opens, and letters already typed become its query (FR-048).
    public func holdSpace() {
        guard mode == .typing else { return }
        dismissMeaning()
        let letters = typing.composition.replacingOccurrences(of: " ", with: "")
        typing.reset()
        mode = .search
        if !letters.isEmpty { search.type(letters) }
    }

    /// Leaves search without inserting anything (FR-049).
    public func cancelSearch() {
        guard mode == .search else { return }
        dismissMeaning()
        search.cancel()
        leaveSearch()
    }

    private func leaveSearch() {
        if typesByReading { mode = .typing }
    }

    // MARK: Long press

    /// A long press on an item (FR-008): its definitions at once, or "looking up" until its translation
    /// arrives. A translation for an item that is no longer the one explained is dropped.
    public func showMeaning(of item: BarItem) {
        pendingMeaning?.cancel()
        explained = item
        guard item.definitions.isEmpty else { return meaning = .found(item.definitions) }
        meaning = .lookingUp
        pendingMeaning = Task {
            let lines = await active.explain(item)
            guard !Task.isCancelled, explained?.id == item.id else { return }
            meaning = lines.isEmpty ? .unavailable : .found(lines)
        }
    }

    public func dismissMeaning() {
        pendingMeaning?.cancel()
        explained = nil
        meaning = nil
    }

    // MARK: Keys and bar, as the mode on show

    public var composition: String { active.composition }
    public var items: [BarItem] { active.items }
    public var isWorking: Bool { active.isWorking }
    public var notice: BarNotice? { active.notice }
    public var lastCollection: CollectionSummary? { active.lastCollection }

    public func type(_ text: String) {
        dismissMeaning()
        active.type(text)
    }

    public func space() -> HostEdit? {
        dismissMeaning()
        return active.space()
    }

    public func backspace() -> HostEdit? {
        dismissMeaning()
        return active.backspace()
    }

    public func symbol(_ text: String) -> [HostEdit] {
        dismissMeaning()
        return active.symbol(text)
    }

    public func explain(_ item: BarItem) async -> [String] { await active.explain(item) }

    /// Return ends a search too (FR-049).
    public func returnKey() -> HostEdit {
        dismissMeaning()
        let edit = active.returnKey()
        if mode == .search { leaveSearch() }
        return edit
    }

    /// A tap on an item. A suggestion inserted from search ends the search (FR-049); a candidate inserted
    /// while typing leaves the typing mode as it is.
    public func choose(_ item: BarItem) -> String {
        dismissMeaning()
        let text = active.choose(item)
        if mode == .search { leaveSearch() }
        return text
    }

    /// The keyboard appears for a field: it always opens in typing mode (FR-005).
    public func reset() {
        dismissMeaning()
        typing.reset()
        search.reset()
        mode = typesByReading ? .typing : .search
    }
}
