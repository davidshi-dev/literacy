import Foundation

/// One question in a session: a word that is asked as one kind of card.
public struct Card: Identifiable, Equatable, Sendable {
    /// It stays when a delete replaces the sentence, so the card on screen is the same card with a new sentence.
    public private(set) var id = UUID()
    public let kind: CardKind
    public let word: PracticeWord
    /// Read cards: where the user met the word. Nil shows the word alone.
    public let passage: PracticePassage?
    /// Choose-meaning cards: the meanings to choose from, with the right meaning among them.
    public let choices: [String]
    public let rightChoice: String?
    /// The word asked again after a wrong answer.
    public let isRepeat: Bool
    /// Fill-gap and translate cards: the sentence of the card.
    public private(set) var sentence: SentencePrompt?
    /// Fill-gap and translate cards: the sighting of the sentence. Nil for a bundled library sentence.
    public private(set) var sentenceSightingID: UUID?

    /// The sighting of the sentence on screen: the read card's passage, or the fill-gap or translate card's sentence.
    public var shownSightingID: UUID? { passage?.sightingID ?? sentenceSightingID }

    /// The sentence on screen: the read card's passage text, or the fill-gap or translate card's sentence.
    public var shownText: String? { passage?.text ?? sentenceText }

    /// The sentence of a fill-gap or translate card as one text. Nil for other cards.
    public var sentenceText: String? {
        switch sentence {
        case .gap(let pieces, _): pieces.joined(separator: word.text)
        case .translate(_, let original): original
        case nil: nil
        }
    }

    /// The same card under another identity (a rebuilt card that replaces the one on screen).
    func keeping(id: UUID) -> Card { var copy = self; copy.id = id; return copy }

    /// Whether `meaning` is the right meaning on a choose-meaning card. Practice and the app gate use this one grading.
    public static func isRight(_ meaning: String, rightChoice: String?) -> Bool { meaning == rightChoice }

    /// What a revealed card shows for the word: each reading with its definitions.
    public var readings: [Reading] { word.readings }
}

/// The sentence that a fill-gap or translate card shows.
public enum SentencePrompt: Equatable, Sendable {
    /// A good sentence cut at each occurrence of the word. A blank goes between neighbouring pieces.
    case gap(pieces: [String], translation: String)
    /// The native-language translation of a good sentence, and the sentence itself. They show after the answer.
    case translate(translation: String, original: String)

    /// The gap sentence with `blank` in place of each occurrence of the word.
    public func joined(blank: String) -> String? {
        if case .gap(let pieces, _) = self { pieces.joined(separator: blank) } else { nil }
    }
}

/// How a session is built. A routine (alarm, gate, watch) gives its own. Practice uses the user's preferences.
public struct SessionConfiguration: Equatable, Sendable {
    public enum WordOrder: Sendable { case mostDue, bestKnownFirst }

    public var length: Int
    /// Kinds in rotation order.
    public var kinds: [CardKind]
    /// Meanings to choose from on a choose-meaning card: 2 or 4.
    public var meanings: Int
    public var order: WordOrder
    /// Fill a short session with the dictionary's most common words. The answers to those words are not recorded.
    public var fillFromCommonWords: Bool
    /// Words that fill a short session before the common words (a routine's own set). They are not in the list and are never recorded.
    public var fillWords: [PracticeWord]
    public var newPerDay: Int
    /// "Learn more new words": new words can enter beyond the daily limit.
    public var beyondDailyLimit: Bool

    public init(length: Int, kinds: [CardKind], meanings: Int = 4, order: WordOrder = .mostDue,
                fillFromCommonWords: Bool = false, fillWords: [PracticeWord] = [], newPerDay: Int,
                beyondDailyLimit: Bool = false) {
        self.length = length
        self.kinds = kinds
        self.meanings = meanings
        self.order = order
        self.fillFromCommonWords = fillFromCommonWords
        self.fillWords = fillWords
        self.newPerDay = newPerDay
        self.beyondDailyLimit = beyondDailyLimit
    }

    /// A practice session as the user set it up. Later changes to the preferences apply to the next session.
    public init(_ preferences: PracticePreferences, beyondDailyLimit: Bool = false) {
        self.init(length: preferences.sessionLength, kinds: CardKind.allCases.filter(preferences.kinds.contains),
                  newPerDay: preferences.newPerDay, beyondDailyLimit: beyondDailyLimit)
    }
}

/// A card that was answered, as a routine or the summary sees it.
public struct GivenAnswer: Equatable, Sendable {
    public let card: Card
    public let correct: Bool
    public let at: Date
}

/// What a session did, for the summary after it.
public struct PracticeSummary: Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        public let text: String
        public let before: Familiarity
        public let after: Familiarity
    }

    public let answered: Int
    public let right: Int
    /// Words whose familiarity is different from when the session began.
    public let changes: [Change]
}
