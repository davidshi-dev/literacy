import Foundation
import Observation
import SwiftData

/// One practice session (011-word-practice): chooses the cards, takes the answers, saves each at once and
/// reports what the screen should show. Screens and routines render its state and call its actions.
@MainActor
@Observable
public final class PracticeSession {
    public enum State: Equatable, Sendable {
        case loading
        case asking
        case finished
        /// The list has nothing due, nothing new and nothing to fill with.
        case nothingToPractise
    }

    /// What answering a card showed: for write and choose cards, the feedback before moving on.
    public struct Result: Equatable, Sendable {
        public let correct: Bool
        /// Write cards: syllables of the right reading that were not typed right.
        public let wrongSyllables: [Int]
        public let right: String?
        /// Choose-meaning cards: how the word is said (pinyin for Chinese), shown only after the tap.
        public let reading: String?
    }

    public private(set) var state = State.loading
    public private(set) var card: Card?
    /// Read cards: the card has been revealed and awaits its grade.
    public private(set) var isRevealed = false
    public private(set) var result: Result?
    public private(set) var answers: [GivenAnswer] = []
    /// A word set to fully familiar that `undoKnown()` can bring back.
    public private(set) var canUndoKnown = false
    /// Cards asked so far and the number planned (repeats of wrong words are added as they happen).
    public private(set) var asked = 0
    public private(set) var planned = 0

    private let configuration: SessionConfiguration
    private let store: VocabularyStore
    private let language: any LearningLanguage
    private let native: String
    private let clock: any WallClock
    private let shuffle: @Sendable ([String]) -> [String]
    /// An index below the count it is given; injected so tests choose the hint.
    private let pick: @Sendable (Int) -> Int
    private let translator: (any TextTranslating)?
    private let wordOfTheHour: WordOfTheHourService?
    private let report: @Sendable (_ stage: String, _ error: Error) -> Void

    /// Sentences translated so far (by their text), so a repeat or a later card of the same sentence asks again for nothing.
    private var translated: [String: String] = [:]
    private var translating: Task<Void, Never>?
    private var pending: [PracticeWord] = []
    private var repeats: [(word: PracticeWord, kind: CardKind, passage: PracticePassage?)] = []
    private var cursor = 0
    /// Words brought back by undo, asked before the rest.
    private var front: [PracticeWord] = []
    private var familiarities: [PersistentIdentifier: Familiarity] = [:]
    private var originals: [PersistentIdentifier: (text: String, familiarity: Familiarity)] = [:]
    private var lastKnown: (word: PracticeWord, snapshot: MemorySnapshot)?
    /// The last hint given and the card it was for, so a second tap on that card gives another sentence.
    private var lastHint: (card: UUID, text: String, sightingID: UUID?)?
    /// The sentences a hint can show for the card on screen, chosen once: the availability check and the tap share it.
    private var hintPool: (card: UUID, sentences: [HintSentence])?
    /// Sightings deleted in this session, so a card built before the delete does not show them.
    private var deleted: Set<UUID> = []
    private var prefetched: Task<Card?, Never>?
    private var nextKindIndex = 0

    public init(configuration: SessionConfiguration, store: VocabularyStore, language: any LearningLanguage,
                native: String = VocabularyStore.defaultNative, clock: any WallClock = SystemWallClock(),
                translator: (any TextTranslating)? = nil, wordOfTheHour: WordOfTheHourService? = nil,
                report: @escaping @Sendable (String, Error) -> Void = { _, _ in },
                shuffle: @escaping @Sendable ([String]) -> [String] = { $0.shuffled() },
                pick: @escaping @Sendable (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.pick = pick
        self.translator = translator
        self.wordOfTheHour = wordOfTheHour
        self.report = report
        self.configuration = configuration
        self.store = store
        self.language = language
        self.native = native
        self.clock = clock
        self.shuffle = shuffle
    }

    /// The translation of the card's sentence: the sighting's own when the sentence is the whole sighting, else the
    /// on-device translation once it has arrived; nil before then, when no pack is installed and for a card with no sentence.
    public var sentenceTranslation: String? {
        guard let passage = card?.passage else { return nil }
        return passage.translation ?? translated[passage.text]
    }

    /// The level of the word on the card, for its detail (nil when beyond the list or no card). The dictionary
    /// lookup runs off the main actor.
    public func currentLevel() async -> Int? {
        guard let text = card?.word.text else { return nil }
        let language = language
        return await Task.detached { language.levels(of: [text])[text] }.value
    }

    // MARK: Starting

    /// Chooses the words and shows the first card. The store work runs on its worker, off the main actor.
    public func start() async {
        guard state == .loading else { return }
        // The shown words join the list before the choice. A failed collection is reported (the app sends it to
        // telemetry) and retried by the next run; it never blocks practice.
        do { try await wordOfTheHour?.collectDue() } catch { report("word-of-the-hour", error) }
        let words = (try? await chooseWords()) ?? []
        guard !words.isEmpty else {
            state = .nothingToPractise
            return
        }
        for word in words {
            guard let id = word.entryID else { continue }
            familiarities[id] = word.familiarity
            originals[id] = (word.text, word.familiarity)
        }
        pending = words
        planned = words.count
        await showNext()
    }

    private func chooseWords() async throws -> [PracticeWord] {
        let id = language.id
        var words: [PracticeWord]
        switch configuration.order {
        case .mostDue:
            let counts = try await store.practiceCounts(language: id, native: native, newPerDay: configuration.newPerDay, clock: clock)
            words = try await store.dueWords(language: id, native: native, limit: configuration.length, now: clock.now)
            let room = configuration.length - words.count
            let newLimit = configuration.beyondDailyLimit ? room : min(counts.newLeftToday, room)
            if newLimit > 0 {
                let language = language
                words += try await store.newWords(language: id, native: native, limit: newLimit, levels: { language.levels(of: $0) })
            }
        case .bestKnownFirst:
            words = try await store.bestKnownWords(language: id, native: native, limit: configuration.length)
        }
        let missing = configuration.length - words.count
        if missing > 0, configuration.fillFromCommonWords {
            let taken = Set(words.map(\.text))
            words += language.commonWords(limit: missing, excluding: taken)
                .map { PracticeWord(entryID: nil, text: $0.text, readings: $0.readings) }
        }
        return words
    }

    // MARK: Answering

    /// Read cards: shows the answer side.
    public func reveal() {
        guard card?.kind == .read, result == nil else { return }
        isRevealed = true
    }

    /// Read cards: the user's own grade after revealing.
    public func grade(knew: Bool) async {
        guard let card, card.kind == .read, isRevealed, result == nil else { return }
        await finish(card, correct: knew, wrongSyllables: [], right: nil)
    }

    /// Write cards: checks `typed` against the word's readings.
    public func submit(reading typed: String) async {
        guard let card, card.kind == .writeReading, result == nil else { return }
        let check = language.checkReading(typed, readings: card.word.readings)
        await finish(card, correct: check?.isRight ?? false, wrongSyllables: check?.wrongSyllables ?? [],
                     right: check?.reading?.pinyin ?? card.word.readings.first?.pinyin)
    }

    /// Write cards: the user can't type it; a wrong answer that shows the reading.
    public func dontKnow() async {
        guard let card, card.kind == .writeReading, result == nil else { return }
        await finish(card, correct: false, wrongSyllables: [], right: card.word.readings.first?.pinyin)
    }

    /// Choose-meaning cards: the meaning the user tapped.
    public func choose(_ meaning: String) async {
        guard let card, card.kind == .chooseMeaning, result == nil else { return }
        await finish(card, correct: meaning == card.rightChoice, wrongSyllables: [], right: card.rightChoice)
    }

    private func finish(_ card: Card, correct: Bool, wrongSyllables: [Int], right: String?) async {
        let at = clock.now
        let given = GivenAnswer(card: card, correct: correct, at: at)
        answers.append(given)
        result = Result(correct: correct, wrongSyllables: wrongSyllables, right: right,
                        reading: card.kind == .chooseMeaning ? card.word.readings.first?.pronunciation : nil)
        if let id = card.word.entryID {
            let input = PracticeAnswerInput(word: card.word, kind: card.kind, correct: correct, at: at,
                                            updatesMemory: !card.isRepeat)
            if let outcome = try? await store.record(input) { familiarities[id] = outcome.after }
        }
        if !correct, !card.isRepeat { repeats.append((card.word, card.kind, card.passage)) }
    }

    /// Moves on from an answered card to the next one, or ends the session after the last.
    public func advance() async {
        guard result != nil else { return }
        await showNext()
    }

    // MARK: Hint

    /// An example sentence for the card (Story 9): one picked at random from the word's own good sentences and the
    /// bank's together, never the one on screen now (the card's own, or the last hint for this card) unless that is
    /// the only one left (the card's own passage comes back when it is the only other); nil when there
    /// is none. Nothing is recorded, so grading is unchanged. The lookup runs off the main actor.
    public func hint(for card: Card) async -> String? {
        let sentences = await hintCandidates(for: card)
        guard !sentences.isEmpty else { return nil }
        let chosen = sentences[pick(sentences.count)]
        lastHint = (card.id, chosen.text, chosen.sightingID)
        return chosen.text
    }

    /// Whether `hint(for:)` would give a sentence now; asking changes nothing, so a read card's first tap is kept.
    public func hintAvailable(for card: Card) async -> Bool {
        !(await hintCandidates(for: card)).isEmpty
    }

    private func hintCandidates(for card: Card) async -> [HintSentence] {
        let pool: [HintSentence]
        if let cached = hintPool, cached.card == card.id {
            pool = cached.sentences
        } else {
            pool = await store.hintSentences(for: card.word, language: language)
            hintPool = (card.id, pool)
        }
        let previous = lastHint?.card == card.id ? lastHint?.text : nil
        // Other than the card's own and the last hint; failing that, the card's own again (the one besides it was
        // just shown); failing that, the last hint, when it is the only one.
        return [pool.filter { $0.text != card.passage?.text && $0.text != previous },
                previous == nil ? [] : pool.filter { $0.text != previous },
                pool.filter { $0.text != card.passage?.text }].first { !$0.isEmpty } ?? []
    }

    // MARK: Delete a sentence (001 Story 12)

    /// Whether the last hint given for the card is a sentence of the owner's captures, which can be deleted.
    public func hintIsDeletable(for card: Card) -> Bool {
        lastHint?.card == card.id && lastHint?.sightingID != nil
    }

    /// Deletes the sighting the card's sentence comes from (the whole sighting, even if the card showed one sentence of
    /// it) and shows the word's next good sentence, or the library's. The card changes as soon as the next sentence is
    /// found, not after the write, and keeps its identity. False for a library sentence. Grading is untouched.
    @discardableResult
    public func deleteSentence(of card: Card) async -> Bool {
        guard let id = card.passage?.sightingID else { return false }
        return await delete(id, shownOn: card)
    }

    /// Deletes the sighting of the hint last shown for the card; the hint will not come back.
    @discardableResult
    public func deleteHint(for card: Card) async -> Bool {
        guard hintIsDeletable(for: card), let id = lastHint?.sightingID else { return false }
        lastHint = nil
        return await delete(id, shownOn: card.passage?.sightingID == id ? card : nil)
    }

    /// Removes the sighting; when `card` shows it, swaps the card's sentence while the write runs. If the write fails
    /// the card is put back.
    private func delete(_ id: UUID, shownOn card: Card?) async -> Bool {
        let write = Task { await removeSighting(id) }
        if let card, self.card?.id == card.id, let current = self.card {
            self.card = await withPassage(of: current, excluding: [id])
        }
        guard await write.value else {
            if let card, self.card?.id == card.id { self.card = card }
            return false
        }
        // Same-text sightings went with it: the new sentence may be one of them.
        if let current = self.card, current.passage?.sightingID.map(deleted.contains) == true {
            self.card = await withPassage(of: current, excluding: deleted)
        }
        return true
    }

    private func removeSighting(_ id: UUID) async -> Bool {
        do { deleted.formUnion(try await store.removeSighting(id)) } catch {
            report("deleteSentence", error)
            return false
        }
        await forgetDeleted()
        return true
    }

    /// Sentences removed from the session's choices: no hint, repeat or card shows a deleted sighting again.
    private func forgetDeleted() async {
        hintPool = nil
        // A wrong answer's repeat keeps its sentence; it must not be a deleted one.
        for index in repeats.indices where repeats[index].passage?.sightingID.map(deleted.contains) == true {
            repeats[index].passage = await store.passage(for: repeats[index].word, language: language, excluding: deleted)
        }
    }

    // MARK: Report a sentence (008 Story 2)

    /// The card's sentence as a word report needs it; nil for a library sentence, which has no sighting.
    public func reportSource(for card: Card) async -> ReportSighting? {
        guard let id = card.passage?.sightingID else { return nil }
        return await store.reportSighting(id)
    }

    /// The same for the hint last shown for the card; nil when it is a library sentence or none was shown.
    public func reportSource(forHintOf card: Card) async -> ReportSighting? {
        guard hintIsDeletable(for: card), let id = lastHint?.sightingID else { return nil }
        return await store.reportSighting(id)
    }

    /// A report changed or removed sighting `id` (anything but reading/meaning): it is never offered again this
    /// session, and the card shows the word's next sentence at once, as after a delete.
    public func sentenceReported(_ id: UUID, on card: Card) async {
        if lastHint?.sightingID == id { lastHint = nil }
        deleted.insert(id)
        await forgetDeleted()
        if let current = self.card, current.id == card.id, current.passage?.sightingID == id {
            self.card = await withPassage(of: current, excluding: deleted)
        }
    }

    /// `card` with the word's next sentence, other than the removed sightings.
    private func withPassage(of card: Card, excluding removed: Set<UUID>) async -> Card {
        let passage = await store.passage(for: card.word, language: language, excluding: removed)
        translate(passage)
        return Card(id: card.id, kind: card.kind, word: card.word, passage: passage, choices: card.choices,
                    rightChoice: card.rightChoice, isRepeat: card.isRepeat)
    }

    // MARK: Know this

    /// "I know this": the word is set to fully familiar without grading, and the next card is shown.
    public func knowThis() async {
        guard let card, let id = card.word.entryID, result == nil,
              let snapshot = try? await store.markKnown(card.word, at: clock.now) else { return }
        familiarities[id] = .fullyFamiliar
        lastKnown = (card.word, snapshot)
        canUndoKnown = true
        repeats.removeAll { $0.word.entryID == id }
        await showNext()
    }

    /// Brings back the word last set to known, and asks it again next.
    public func undoKnown() async {
        guard let (word, snapshot) = lastKnown, canUndoKnown else { return }
        guard (try? await store.restore(snapshot)) != nil else { return }
        lastKnown = nil
        canUndoKnown = false
        familiarities[snapshot.entryID] = snapshot.familiarity
        // The card on screen waits its turn again behind the word that came back.
        if let card, result == nil { front.append(card.word) }
        front.append(word)
        await showNext()
    }

    // MARK: Ending

    /// The user leaves. Every answer is already saved.
    public func leave() {
        prefetched?.cancel()
        prefetched = nil
        translating?.cancel()
        card = nil
        state = .finished
        canUndoKnown = false
    }

    public var summary: PracticeSummary {
        let changes = originals.compactMap { id, original -> PracticeSummary.Change? in
            guard let now = familiarities[id], now != original.familiarity else { return nil }
            return PracticeSummary.Change(text: original.text, before: original.familiarity, after: now)
        }.sorted { $0.text < $1.text }
        return PracticeSummary(answered: answers.count, right: answers.filter(\.correct).count, changes: changes)
    }

    // MARK: Cards

    private func showNext() async {
        result = nil
        isRevealed = false
        if let word = front.popLast(), let ready = await build(word, kind: nil, isRepeat: false) {
            present(ready)
            return
        }
        if let ready = await takePrefetched() {
            present(ready)
            return
        }
        card = nil
        state = .finished
    }

    private func present(_ next: Card) {
        card = next
        state = .asking
        asked += 1
        translate(next.passage)
        if prefetched == nil { prefetched = Task { [weak self] in await self?.buildNext() } }
    }

    /// Translates a sentence that has no stored translation, after the card is on screen. A missing pack or a failure
    /// leaves the translation out.
    private func translate(_ passage: PracticePassage?) {
        translating?.cancel()
        guard let passage, passage.translation == nil, translated[passage.text] == nil, let translator else { return }
        translating = Task { [weak self] in
            guard let text = try? await translator.translate(passage.text), !Task.isCancelled else { return }
            self?.translated[passage.text] = text
        }
    }

    /// A card built before a delete that shows the deleted sentence gets the word's next one.
    private func freshened(_ card: Card) async -> Card {
        guard card.passage?.sightingID.map(deleted.contains) == true else { return card }
        return await withPassage(of: card, excluding: deleted)
    }

    private func takePrefetched() async -> Card? {
        if let task = prefetched {
            prefetched = nil
            if let built = await task.value { return await freshened(built) }
        }
        return await buildNext()
    }

    /// The next card: the main words in order, then the repeats of wrong ones; words that were deleted or set by
    /// hand since the session began are skipped.
    private func buildNext() async -> Card? {
        while true {
            let word: PracticeWord
            var kind: CardKind?
            var isRepeat = false
            var repeated: PracticePassage?
            if cursor < pending.count {
                word = pending[cursor]
                cursor += 1
            } else if !repeats.isEmpty {
                let again = repeats.removeFirst()
                word = again.word
                kind = again.kind
                repeated = again.passage
                isRepeat = true
                planned += 1
            } else {
                return nil
            }
            if let id = word.entryID {
                guard let stored = try? await store.word(id: id), stored.familiarity == familiarities[id] else { continue }
                if stored.familiarity == .fullyFamiliar { continue }
            }
            if let built = await build(word, kind: kind, isRepeat: isRepeat, repeated: repeated) { return built }
        }
    }

    /// `repeated` is the sentence a wrong word's repeat keeps.
    private func build(_ word: PracticeWord, kind requested: CardKind?, isRepeat: Bool,
                       repeated: PracticePassage? = nil) async -> Card? {
        let kind = requested ?? nextKind(for: word)
        switch kind {
        case .read:
            let passage = isRepeat ? repeated : await store.passage(for: word, language: language)
            return Card(kind: .read, word: word, passage: passage, choices: [], rightChoice: nil, isRepeat: isRepeat)
        case .writeReading:
            return Card(kind: .writeReading, word: word, passage: nil, choices: [], rightChoice: nil, isRepeat: isRepeat)
        case .chooseMeaning:
            guard let right = word.readings.first?.definitions.first else {
                return Card(kind: .read, word: word, passage: await store.passage(for: word, language: language), choices: [],
                            rightChoice: nil, isRepeat: isRepeat)
            }
            let wrong = await wrongMeanings(for: word, right: right)
            return Card(kind: .chooseMeaning, word: word, passage: nil, choices: shuffle(wrong + [right]),
                        rightChoice: right, isRepeat: isRepeat)
        case .writeSentence, .writeSentenceReading, .translate, .fillGap:
            return nil // unit SP4; nextKind does not pick them yet
        }
    }

    /// The next enabled kind in rotation that this word can be asked as.
    private func nextKind(for word: PracticeWord) -> CardKind {
        let kinds = configuration.kinds.isEmpty ? [.read] : configuration.kinds
        for offset in 0..<kinds.count {
            let kind = kinds[(nextKindIndex + offset) % kinds.count]
            let hasReadingAid = !word.readings.isEmpty && language.checkReading("", readings: word.readings) != nil
            // Sentence cards are not built yet (Story 10, unit SP4 lifts this): the rotation passes them by.
            if kind.isSentence || !kind.canBeAsked(at: word.familiarity, hasReadingAid: hasReadingAid) { continue }
            nextKindIndex = (nextKindIndex + offset + 1) % kinds.count
            return kind
        }
        return .read
    }

    /// Other words' meanings from the list first, then the dictionary's common words; never the right one.
    private func wrongMeanings(for word: PracticeWord, right: String) async -> [String] {
        let wanted = max(1, configuration.meanings - 1)
        var meanings: [String] = []
        func add(_ candidates: [String]) {
            for candidate in candidates where candidate != right && !meanings.contains(candidate) && meanings.count < wanted {
                meanings.append(candidate)
            }
        }
        let pool = (try? await store.meaningPool(language: language.id, native: native, excluding: word.entryID, limit: 40)) ?? []
        add(shuffle(pool))
        if meanings.count < wanted {
            let common = language.commonWords(limit: 40, excluding: [word.text])
            add(shuffle(common.compactMap { $0.readings.first?.definitions.first }))
        }
        return meanings
    }
}
