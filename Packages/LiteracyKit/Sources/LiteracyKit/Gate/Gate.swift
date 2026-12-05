import Foundation
import SwiftData

/// A yes/no card prepared for the blocking screen: a word and one meaning, which is its own or a wrong one.
/// It is plain data, so the shield extensions read it from the App Group without the store.
public struct GateCard: Codable, Equatable, Sendable {
    public let word: String
    /// How the word is said, for the answer feedback.
    public let reading: String?
    /// The meaning asked about: `rightMeaning` or a wrong one.
    public let shown: String
    public let rightMeaning: String
    /// The wrong meanings prepared with the card. A card asked again can show another one without a store query.
    let wrongs: [String]
    /// The To Learn entry that records the answer. Nil for a word of the set or a common word.
    let entryID: PersistentIdentifier?

    /// Whether the answer Yes is the right one.
    var showsRightMeaning: Bool { Card.isRight(shown, rightChoice: rightMeaning) }

    /// Cards stored without `wrongs` still decode (they have no wrong meaning to choose from again).
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        word = try values.decode(String.self, forKey: .word)
        reading = try values.decodeIfPresent(String.self, forKey: .reading)
        shown = try values.decode(String.self, forKey: .shown)
        rightMeaning = try values.decode(String.self, forKey: .rightMeaning)
        wrongs = try values.decodeIfPresent([String].self, forKey: .wrongs) ?? []
        entryID = try values.decodeIfPresent(PersistentIdentifier.self, forKey: .entryID)
    }

    /// A card with the word's own meaning, or (`showingWrong`) the first wrong meaning of the choose-the-meaning
    /// card, which practice drew and shuffled. Nil if the card has no wrong meaning to show.
    init?(_ card: Card, showingWrong: Bool) {
        guard card.kind == .chooseMeaning, let right = card.rightChoice else { return nil }
        let shown = showingWrong ? card.choices.first { !Card.isRight($0, rightChoice: right) } : right
        guard let shown else { return nil }
        self.shown = shown
        rightMeaning = right
        wrongs = card.choices.filter { !Card.isRight($0, rightChoice: right) }
        word = card.word.text
        reading = card.word.readings.first?.pronunciation
        entryID = card.word.entryID
    }

    private init(_ card: GateCard, shown: String) {
        self.shown = shown
        rightMeaning = card.rightMeaning
        wrongs = card.wrongs
        word = card.word
        reading = card.reading
        entryID = card.entryID
    }

    /// The card as it comes back. It chooses again between its right meaning and a wrong one (the shuffle decides).
    /// A wrong meaning is never the meaning it showed before.
    func askedAgain(shuffle: ([GateCard]) -> [GateCard]) -> GateCard {
        let others = wrongs.filter { $0 != shown }
        guard !others.isEmpty else { return GateCard(self, shown: rightMeaning) }
        let wrong = shuffle(others.map { GateCard(self, shown: $0) }).first ?? self
        return shuffle([GateCard(self, shown: rightMeaning), wrong]).first ?? self
    }
}

/// What the blocking screen draws for an app.
public struct GateShield: Equatable, Sendable {
    public let card: GateCard
    /// The right answers that the app still needs to open.
    public let remaining: Int
    /// The right meaning of the word that the user just answered wrong.
    public let missed: String?
    /// The reading of that word.
    public let missedReading: String?
}

/// A graded answer that the app must record as practice (the shield extension has no store).
struct PendingGateAnswer: Codable, Equatable {
    let entryID: PersistentIdentifier
    let word: String
    let correct: Bool
    let at: Date
}

/// Serialises the changes to the deck, the counts and the waiting answers. The app and the shield action both
/// make these changes. It uses a lock file in the App Group across processes, and a lock in this process (also used if no group is entitled).
struct GateLock: Sendable {
    private static let inProcess = NSLock()
    let file: URL?

    func run<T>(_ body: () throws -> T) rethrows -> T {
        Self.inProcess.lock()
        defer { Self.inProcess.unlock() }
        guard let file else { return try body() }
        let descriptor = open(file.path, O_CREAT | O_RDWR, 0o644)
        guard descriptor >= 0 else { return try body() }
        flock(descriptor, LOCK_EX)
        defer {
            flock(descriptor, LOCK_UN)
            close(descriptor)
        }
        return try body()
    }
}

/// The app gate as the shield extensions and the app see it: the prepared cards, the count of each app and the answers
/// that wait to become practice, all in the shared defaults. It makes no store query.
public struct Gate: @unchecked Sendable {
    public static let cardsKey = "gate.cards"
    public static let pendingKey = "gate.pending"
    public static let askedKey = "gate.asked"
    public static let missedKey = "gate.missed"
    static let pendingLimit = 500

    private let defaults: UserDefaults
    private let clock: any WallClock
    private let lock: GateLock
    private let shuffle: @Sendable ([GateCard]) -> [GateCard]
    public let ledger: GateLedger

    public init(defaults: UserDefaults, clock: any WallClock = SystemWallClock(),
                lockFile: URL? = AppGroup.container?.appending(path: "gate.lock"),
                shuffle: @escaping @Sendable ([GateCard]) -> [GateCard] = { $0.shuffled() }) {
        self.shuffle = shuffle
        self.defaults = defaults
        self.clock = clock
        lock = GateLock(file: lockFile)
        ledger = GateLedger(defaults: defaults, clock: clock)
    }

    public func isOpen(_ app: String) -> Bool { ledger.isOpen(app) }

    private var cards: [GateCard] {
        get { defaults.data(forKey: Self.cardsKey).flatMap { try? JSONDecoder().decode([GateCard].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.cardsKey) }
    }

    /// The cards answered right. They come again after the missed cards when the prepared cards end.
    private var asked: [GateCard] {
        get { defaults.data(forKey: Self.askedKey).flatMap { try? JSONDecoder().decode([GateCard].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.askedKey) }
    }

    /// The cards answered wrong. They come again first.
    private var missed: [GateCard] {
        get { defaults.data(forKey: Self.missedKey).flatMap { try? JSONDecoder().decode([GateCard].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.missedKey) }
    }

    private var pending: [PendingGateAnswer] {
        get { defaults.data(forKey: Self.pendingKey).flatMap { try? JSONDecoder().decode([PendingGateAnswer].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.pendingKey) }
    }

    /// The cards that the apps still need today: for each app, the open in progress and the next two opens
    /// (5, 10, 15 at the start of the day). It reads the counts only, with no store query.
    public func cardsWanted(for apps: [String]) -> Int {
        apps.reduce(0) { total, app in
            let state = ledger.state(for: app)
            return total + state.remaining + (state.needed + GateAppState.stepCount) + (state.needed + 2 * GateAppState.stepCount)
        }
    }

    /// Fewer cards are prepared than the apps need. The app must prepare more.
    public func needsCards(for apps: [String]) -> Bool { cards.count < cardsWanted(for: apps) }

    /// Puts new cards behind the card on the screen, each word once (a word asked before counts). It keeps the last card
    /// if no more cards come. A word outside `toLearn` (deleted or learned since) leaves the asked and missed cards, so they
    /// do not grow beyond the list. Nil keeps all of them.
    public func refill(with new: [GateCard], toLearn: Set<String>? = nil) {
        lock.run {
            let current = cards.first
            if let toLearn {
                asked = asked.filter { toLearn.contains($0.word) }
                missed = missed.filter { toLearn.contains($0.word) }
            }
            var seen = Set(([current].compactMap { $0 } + missed + asked).map(\.word))
            cards = (current.map { [$0] } ?? []) + new.filter { seen.insert($0.word).inserted }
        }
    }

    /// The word was asked elsewhere (the alarm). Its prepared cards are removed, except the card on the screen.
    public func removeCards(for word: String) {
        lock.run {
            cards = cards.enumerated().filter { $0.offset == 0 || $0.element.word != word }.map(\.element)
            asked = asked.filter { $0.word != word }
            missed = missed.filter { $0.word != word }
        }
    }

    /// What the blocking screen draws for the app: a card, or why there is no card.
    public func content(for app: String) -> GateShieldContent {
        GateShieldContent(shield(for: app), unlockFailed: ledger.state(for: app).liftFailed, lockedUntil: ledger.lockedUntil(for: app))
    }

    /// When the app's lock for guessing ends. Nil if it is not locked (the blocking screen asks no card until then).
    public func lockedUntil(for app: String) -> Date? { ledger.lockedUntil(for: app) }

    /// The card to draw and the count left. Nil if no card is prepared.
    public func shield(for app: String) -> GateShield? {
        cards.first.map { GateShield(card: $0, remaining: ledger.state(for: app).remaining, missed: ledger.state(for: app).missed,
                                  missedReading: ledger.state(for: app).missedReading) }
    }

    /// The cards that the app needs at its next open, from the front of the deck (setup shows them). Fewer if the deck is short.
    public func upcoming(for app: String) -> [GateCard] {
        Array(cards.prefix(ledger.state(for: app).remaining))
    }

    /// Grades Yes (`yes`) or No on the current card, counts it for the app and moves to the next card
    /// (the asked cards come again in a new order when the prepared cards end, never the same card twice in a row).
    /// Nil if there is no card, if the app could not be opened, or if it is locked for guessing.
    @discardableResult
    public func answer(yes: Bool, for app: String) -> GateOutcome? {
        lock.run {
            guard !ledger.state(for: app).liftFailed, ledger.lockedUntil(for: app) == nil, let card = cards.first else { return nil }
            let correct = yes == card.showsRightMeaning
            let outcome = ledger.record(correct: correct, rightMeaning: card.rightMeaning, reading: card.reading,
                                       lockoutMinutes: GateSettings(defaults: defaults).lockoutMinutes, for: app)
            if let id = card.entryID {
                pending = Array((pending + [PendingGateAnswer(entryID: id, word: card.word, correct: correct, at: clock.now)])
                    .suffix(Self.pendingLimit))
            }
            advance(past: card, correct: correct)
            return outcome
        }
    }

    /// Moves the answered card to the right cards or the missed cards. When no card is left to ask, they come again: the missed
    /// cards in a new order, then the right cards in a new order. Each card chooses its meaning again, and another card is first.
    private func advance(past card: GateCard, correct: Bool) {
        var left = Array(cards.dropFirst())
        var right = asked + (correct ? [card] : [])
        var wrong = missed + (correct ? [] : [card])
        if left.isEmpty {
            left = (shuffle(wrong) + shuffle(right)).map { $0.askedAgain(shuffle: shuffle) }
            if let first = left.first, first.word == card.word, let other = left.firstIndex(where: { $0.word != card.word }) {
                left.swapAt(0, other)
            }
            right = []
            wrong = []
        }
        cards = left
        asked = right
        missed = wrong
    }

    /// Answers with a tap. If the answer passes the app, it calls `lift` with the allowed minutes of use to open it. If lifting
    /// fails, the answers still count, the error is recorded, and no more cards are asked until `retryUnlock` works.
    @discardableResult
    public func tap(_ tap: GateTap, for app: String, errors: ErrorReporter, lift: (Int) throws -> Void) -> GateOutcome? {
        let outcome = answer(yes: tap == .yes, for: app)
        guard case .passed? = outcome else { return outcome }
        return lifting(app, errors: errors, lift: lift) ? outcome : .unlockFailed
    }

    /// Tries again to open an app whose last pass could not lift the block (the app calls it when it opens).
    public func retryUnlock(for app: String, errors: ErrorReporter, lift: (Int) throws -> Void) {
        guard ledger.state(for: app).liftFailed else { return }
        _ = lifting(app, errors: errors, lift: lift)
    }

    public func unlockFailed(for app: String) -> Bool { ledger.state(for: app).liftFailed }

    /// The allowed time of use ended while the app was in use, or its watch ended. The app is closed. To enter again,
    /// the user must open it again (the count increased at the pass).
    public func timeUp(for app: String) { lock.run { ledger.timeUp(for: app) } }

    private func lifting(_ app: String, errors: ErrorReporter, lift: (Int) throws -> Void) -> Bool {
        do {
            try lift(GateSettings(defaults: defaults).allowedMinutes)
            lock.run { ledger.liftSucceeded(for: app) }
            return true
        } catch {
            errors.record(error, stage: "gateLift")
            lock.run { ledger.failLift(for: app) }
            return false
        }
    }

    /// Records the waiting answers as practice for their words. It drops an answer for a word deleted since. An answer that the store
    /// cannot record stays waiting, and the error is recorded. A run that finds that another run took the answers
    /// records nothing.
    public func recordPractice(in store: VocabularyStore, errors: ErrorReporter, startLevel: StartLevel?) async {
        let waiting = lock.run { () -> [PendingGateAnswer] in
            let taken = pending
            pending = []
            return taken
        }
        guard !waiting.isEmpty else { return }
        var failed: [PendingGateAnswer] = []
        for answer in waiting {
            if !failed.isEmpty { failed.append(answer); continue }
            let word = PracticeWord(entryID: answer.entryID, text: answer.word, readings: [])
            do {
                _ = try await store.record(PracticeAnswerInput(word: word, kind: .chooseMeaning, correct: answer.correct, at: answer.at,
                                                         startLevel: startLevel))
            } catch PracticeError.wordGone {
                continue
            } catch {
                errors.record(error, stage: "gatePractice")
                failed.append(answer)
            }
        }
        guard !failed.isEmpty else { return }
        lock.run { pending = Array((failed + pending).suffix(Self.pendingLimit)) }
    }
}

/// Prepares the cards in advance, with the store, off the main actor. The order is To Learn words, then the month's word-of-the-hour
/// set, then common words.
@MainActor
public struct GatePreparer {
    let store: VocabularyStore
    let language: any LearningLanguage
    let native: String
    let clock: any WallClock
    let monthSet: [SetWord]
    let errors: ErrorReporter
    let shuffle: @Sendable ([String]) -> [String]
    let startLevel: StartLevel?

    public init(store: VocabularyStore, language: any LearningLanguage, native: String = VocabularyStore.defaultNative,
                clock: any WallClock = SystemWallClock(), monthSet: [SetWord], errors: ErrorReporter,
                shuffle: @escaping @Sendable ([String]) -> [String] = { $0.shuffled() },
                startLevel: StartLevel? = nil) {
        self.startLevel = startLevel
        self.store = store
        self.language = language
        self.native = native
        self.clock = clock
        self.monthSet = monthSet
        self.errors = errors
        self.shuffle = shuffle
    }

    /// The words that are still in To Learn (one query off the main actor). Nil if the store fails, so nothing is dropped.
    public func toLearnWords() async -> Set<String>? {
        do { return try await store.toLearnWords(language: language.id, native: native) } catch { errors.record(error, stage: "gateToLearn"); return nil }
    }

    /// Half of the cards show the word's own meaning and half show a wrong meaning, in an order that the shuffle decides.
    public func cards(count: Int) async -> [GateCard] {
        let fill = monthSet.map {
            PracticeWord(entryID: nil, text: $0.word, readings: [Reading(pinyin: $0.reading, pinyinPlain: "", definitions: [$0.meaning])])
        }
        let configuration = SessionConfiguration(length: count, kinds: [.chooseMeaning], meanings: 4, fillFromCommonWords: true,
                                                 fillWords: fill, newPerDay: count, beyondDailyLimit: true)
        let session = PracticeSession(configuration: configuration, store: store, language: language, errors: errors, native: native,
                                      clock: clock, shuffle: shuffle, startLevel: startLevel)
        let prepared = await session.prepare()
        // The shuffled order of the cards decides which cards show a wrong meaning: the odd places.
        let order = shuffle(prepared.indices.map(String.init)).compactMap { Int($0) }
        let showsWrong = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0 % 2 == 1) })
        return prepared.enumerated().compactMap { GateCard($1, showingWrong: showsWrong[$0] ?? false) }
    }
}
