import Foundation
import SwiftData

/// A choose-the-meaning card prepared ahead for the blocking screen. Plain data, so the shield extensions read it
/// from the App Group without the store.
public struct GateCard: Codable, Equatable, Sendable {
    public let word: String
    /// How the word is said, for the answer feedback.
    public let reading: String?
    /// 4 meanings. The first is the shield's primary button, the rest sit behind "More".
    public let meanings: [String]
    public let rightIndex: Int
    /// The To Learn entry the answer is recorded for; nil for a word of the set or a common word.
    let entryID: PersistentIdentifier?

    var rightMeaning: String { meanings[rightIndex] }

    init?(_ card: Card) {
        guard card.kind == .chooseMeaning, let right = card.rightChoice,
              let index = card.choices.firstIndex(where: { Card.isRight($0, rightChoice: right) }) else { return nil }
        word = card.word.text
        reading = card.word.readings.first?.pronunciation
        meanings = card.choices
        rightIndex = index
        entryID = card.word.entryID
    }
}

/// What the blocking screen draws for an app.
public struct GateShield: Equatable, Sendable {
    public let card: GateCard
    /// Right answers still needed to open the app.
    public let remaining: Int
    /// The right meaning of the word just answered wrong.
    public let missed: String?
}

/// A graded answer waiting to be recorded as practice by the app (the shield extension has no store).
struct PendingGateAnswer: Codable, Equatable {
    let entryID: PersistentIdentifier
    let word: String
    let correct: Bool
    let at: Date
}

/// The app gate as the shield extensions and the app see it: the prepared cards, each app's count and the answers
/// waiting to become practice, all in the shared defaults. No store query happens here.
public struct Gate: @unchecked Sendable {
    public static let cardsKey = "gate.cards"
    public static let pendingKey = "gate.pending"
    /// The deck is refilled when this few cards are left.
    public static let lowWater = 3
    static let pendingLimit = 500

    private let defaults: UserDefaults
    private let clock: any WallClock
    public let ledger: GateLedger

    public init(defaults: UserDefaults, clock: any WallClock = SystemWallClock()) {
        self.defaults = defaults
        self.clock = clock
        ledger = GateLedger(defaults: defaults, clock: clock)
    }

    public func isOpen(_ app: String) -> Bool { ledger.isOpen(app) }

    private var cards: [GateCard] {
        get { defaults.data(forKey: Self.cardsKey).flatMap { try? JSONDecoder().decode([GateCard].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.cardsKey) }
    }

    private var pending: [PendingGateAnswer] {
        get { defaults.data(forKey: Self.pendingKey).flatMap { try? JSONDecoder().decode([PendingGateAnswer].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.pendingKey) }
    }

    /// Few cards are left: the app should prepare more.
    public var needsCards: Bool { cards.count < Self.lowWater }

    /// Puts new cards behind the one on the screen. The last card is kept when no more come.
    public func refill(with new: [GateCard]) {
        let current = cards.first
        cards = (current.map { [$0] } ?? []) + new.filter { $0.word != current?.word }
    }

    /// The card to draw and the count left; nil while no card was prepared.
    public func shield(for app: String) -> GateShield? {
        cards.first.map { GateShield(card: $0, remaining: ledger.state(for: app).remaining, missed: ledger.state(for: app).missed) }
    }

    /// The cards the app needs at its next open, from the front of the deck (setup shows them); fewer when the deck is short.
    public func upcoming(for app: String) -> [GateCard] {
        Array(cards.prefix(ledger.state(for: app).remaining))
    }

    /// Grades the tap on meaning `choice` of the current card, counts it for the app and moves to the next card
    /// (the last one stays when no more are prepared). nil without a card.
    @discardableResult
    public func answer(choice: Int, for app: String) -> GateOutcome? {
        guard let card = cards.first, card.meanings.indices.contains(choice) else { return nil }
        let correct = Card.isRight(card.meanings[choice], rightChoice: card.rightMeaning)
        let outcome = ledger.record(correct: correct, rightMeaning: card.rightMeaning, for: app)
        if let id = card.entryID {
            pending = Array((pending + [PendingGateAnswer(entryID: id, word: card.word, correct: correct, at: clock.now)])
                .suffix(Self.pendingLimit))
        }
        if cards.count > 1 { cards.removeFirst() }
        return outcome
    }

    /// Records the waiting answers as practice for their words. A word deleted since is dropped.
    public func recordPractice(in store: VocabularyStore) async {
        let waiting = pending
        guard !waiting.isEmpty else { return }
        pending = pending.filter { answer in !waiting.contains(answer) }
        for answer in waiting {
            let word = PracticeWord(entryID: answer.entryID, text: answer.word, readings: [])
            _ = try? await store.record(PracticeAnswerInput(word: word, kind: .chooseMeaning, correct: answer.correct, at: answer.at))
        }
    }
}

/// Prepares the cards ahead, with the store, off the main actor: To Learn words first, then the month's word-of-the-hour
/// set, then common words.
@MainActor
public struct GatePreparer {
    /// Cards kept ahead: three opens' worth (5, 10, 15).
    public static let deckSize = 30

    let store: VocabularyStore
    let language: any LearningLanguage
    let native: String
    let clock: any WallClock
    let monthSet: [SetWord]
    let errors: ErrorReporter
    let shuffle: @Sendable ([String]) -> [String]

    public init(store: VocabularyStore, language: any LearningLanguage, native: String = VocabularyStore.defaultNative,
                clock: any WallClock = SystemWallClock(), monthSet: [SetWord], errors: ErrorReporter,
                shuffle: @escaping @Sendable ([String]) -> [String] = { $0.shuffled() }) {
        self.store = store
        self.language = language
        self.native = native
        self.clock = clock
        self.monthSet = monthSet
        self.errors = errors
        self.shuffle = shuffle
    }

    public func cards(count: Int = deckSize) async -> [GateCard] {
        let fill = monthSet.map {
            PracticeWord(entryID: nil, text: $0.word, readings: [Reading(pinyin: $0.reading, pinyinPlain: "", definitions: [$0.meaning])])
        }
        let configuration = SessionConfiguration(length: count, kinds: [.chooseMeaning], meanings: 4, fillFromCommonWords: true,
                                                 fillWords: fill, newPerDay: count, beyondDailyLimit: true)
        let session = PracticeSession(configuration: configuration, store: store, language: language, errors: errors, native: native,
                                      clock: clock, shuffle: shuffle)
        return await session.prepare().compactMap(GateCard.init)
    }
}
