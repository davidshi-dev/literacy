import Foundation
import KeyboardCommon
import KeyboardSearch
import KeyboardTyping
import LiteracyKit
import Observation

/// The keyboard's two modes and the switch between them:
/// typing by reading aid, which is the default, and search by meaning, opened by holding the space bar.
/// It sends each key to the mode on show and holds nothing of either mode's logic. The extension
/// draws what it exposes and writes the edits it returns.
@MainActor @Observable
public final class KeyboardController: InputMode {
    public enum Mode: Equatable, Sendable { case typing, search }

    public private(set) var mode = Mode.typing
    /// What a long press found, shown until anything else is done. Showing it changes nothing about
    /// what is typed or offered.
    public private(set) var meaning: Meaning?

    @ObservationIgnored private let typing: TypingSession
    @ObservationIgnored private let search: SearchSession
    @ObservationIgnored private var explained: BarItem?
    /// The translation a long press waits for; awaited by tests.
    @ObservationIgnored private(set) var pendingMeaning: Task<Void, Never>?
    /// False for a language that isn't typed by its reading aid: the keyboard is search only.
    @ObservationIgnored private var typesByReading = true

    /// Suggestions shown and used since the keyboard appeared; recorded as one `keyboardSession` by `endSession`.
    @ObservationIgnored private var shown = 0
    @ObservationIgnored private var used = 0
    @ObservationIgnored private let events: EventRecorder?

    public init(typing: TypingSession = TypingSession(), search: SearchSession = SearchSession(),
                events: EventRecorder? = nil) {
        self.typing = typing
        self.search = search
        self.events = events
        if events != nil { watchBar() }
    }

    /// Counts each time the bar goes from nothing to suggestions, whichever mode or late result put them there.
    @ObservationIgnored private(set) var barHadItems = false

    private func watchBar() {
        withObservationTracking { _ = items } onChange: { [weak self] in
            // Runs before the change lands: look once it has.
            Task { @MainActor in self?.barChanged() }
        }
    }

    private func barChanged() {
        let has = !items.isEmpty
        if has && !barHadItems { shown += 1 }
        barHadItems = has
        watchBar()
    }

    /// A suggestion was on the bar and the key inserted text: it was used. Typing's space and marks insert the first
    /// suggestion; search's keep composing and insert nothing; an apostrophe splits a syllable and inserts nothing.
    private func countUse(_ inserted: Bool, whenBarHad hadSuggestion: Bool) {
        if hadSuggestion, inserted { used += 1 }
    }

    /// The keyboard went away or is about to open for another field: what was shown and used is recorded, once.
    public func endSession() {
        guard shown > 0 || used > 0 else { return }
        events?.record(UsageEvents.keyboardSession.name,
                       ["shown": .number(Double(shown)), "used": .number(Double(used))])
        shown = 0
        used = 0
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

    /// The list is open, or nil when it can't be opened. Only search collects.
    public func attach(collector: (any KeyboardCollecting)?) { search.attach(collector: collector) }

    /// The pinyin engine is loaded; letters typed meanwhile are replayed.
    public func attach(decoder: any ReadingDecoding) { typing.attach(decoder: decoder) }

    /// Words and sentences captured in the app, which typing offers first.
    public func attach(captured: any CapturedPhrases) { typing.attach(captured: captured) }

    // MARK: Modes

    /// The space bar was held: search opens with an empty query, and letters already typed are cleared.
    public func holdSpace() {
        guard mode == .typing else { return }
        dismissMeaning()
        typing.reset()
        mode = .search
    }

    /// Leaves search without inserting anything.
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

    /// A long press on an item: its definitions at once, or "looking up" until its translation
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
        let had = !active.items.isEmpty
        let edit = active.space()
        countUse(edit != nil, whenBarHad: had)
        return edit
    }

    public func backspace() -> HostEdit? {
        dismissMeaning()
        return active.backspace()
    }

    public func symbol(_ text: String) -> [HostEdit] {
        dismissMeaning()
        let had = !active.items.isEmpty
        let edits = active.symbol(text)
        countUse(!edits.isEmpty, whenBarHad: had)
        return edits
    }

    public func explain(_ item: BarItem) async -> [String] { await active.explain(item) }

    /// Return ends a search too.
    public func returnKey() -> HostEdit {
        dismissMeaning()
        let edit = active.returnKey()
        if mode == .search { leaveSearch() }
        return edit
    }

    /// A tap on an item. A suggestion inserted from search ends the search; a candidate inserted
    /// while typing leaves the typing mode as it is.
    public func choose(_ item: BarItem) -> String {
        dismissMeaning()
        let text = active.choose(item)
        countUse(!text.isEmpty, whenBarHad: true)
        if mode == .search { leaveSearch() }
        return text
    }

    /// The keyboard appears for a field: it always opens in typing mode.
    public func reset() {
        endSession()
        dismissMeaning()
        typing.reset()
        search.reset()
        mode = typesByReading ? .typing : .search
    }
}
