import Foundation
import SwiftData

/// A word practice can ask: a To Learn entry (`entryID` set) or, for a routine whose list is short, a
/// dictionary word that is not in the list and is never recorded.
public struct PracticeWord: Equatable, Sendable {
    public let entryID: PersistentIdentifier?
    public let text: String
    public let readings: [Reading]
    public let familiarity: Familiarity
    public let memory: MemoryState

    public init(entryID: PersistentIdentifier?, text: String, readings: [Reading], familiarity: Familiarity = .unfamiliar,
                memory: MemoryState = MemoryState()) {
        self.entryID = entryID
        self.text = text
        self.readings = readings
        self.familiarity = familiarity
        self.memory = memory
    }

    init(_ entry: VocabEntry) {
        self.init(entryID: entry.persistentModelID, text: entry.text, readings: entry.readings,
                  familiarity: entry.familiarity, memory: entry.memory)
    }
}

/// The sentence a read card shows: one that held the word where the user met it.
public struct PracticePassage: Equatable, Sendable {
    public let text: String
    /// The stored translation, kept only when the sentence is the whole sighting.
    public let translation: String?
    /// The crop of the sighting, kept only when the sentence is the whole sighting.
    public let cropJPEG: Data?
    /// The sighting of the owner's captures the sentence comes from; nil for a bundled library sentence (001 Story 12).
    public let sightingID: UUID?
}

/// A sighting as a word report needs it (008 Story 2): its text, its words in passage order, its crop and where it came from.
public struct ReportSighting: Equatable, Sendable {
    public let id: UUID
    public let text: String
    public let words: [String]
    public let cropJPEG: Data?
    public let origin: CaptureOrigin

    public init(_ occasion: Occasion) {
        id = occasion.id
        text = occasion.text
        words = PassageOrder.words(occasion.entries.map(\.text), in: occasion.text)
        cropJPEG = occasion.cropJPEG
        origin = occasion.origin
    }
}

/// A sentence a hint or a sentence card can use, and the sighting it comes from (nil for the bundled library's).
/// `translation` is the sighting's stored one, kept only when the sentence is the whole sighting.
struct HintSentence: Equatable, Sendable {
    let text: String
    let sightingID: UUID?
    var translation: String?
}

/// What the practice screen shows (Story 8) and whether "Learn more" is offered (Story 1).
public struct PracticeCounts: Equatable, Sendable {
    public let dueNow: Int
    /// New words that may still enter practice today under the daily limit.
    public let newLeftToday: Int
    /// Words never answered and not fully familiar, whatever the daily limit.
    public let newAvailable: Int
    public let practisedToday: Int
    /// The earliest due time after now; nil when nothing is scheduled.
    public let nextDueAt: Date?

    /// Nothing is due and today's new words are used up, but more could be learned.
    public var canLearnMore: Bool { dueNow == 0 && newLeftToday == 0 && newAvailable > 0 }
    /// Nothing at all to practise.
    public var isEmpty: Bool { dueNow == 0 && newAvailable == 0 }
}

/// One answer to record.
public struct PracticeAnswerInput: Sendable {
    public let word: PracticeWord
    public let kind: CardKind
    public let correct: Bool
    public let at: Date
    /// False for the repeat of a word answered wrong: recorded, but its run and schedule stay as they were.
    public let updatesMemory: Bool

    public init(word: PracticeWord, kind: CardKind, correct: Bool, at: Date, updatesMemory: Bool = true) {
        self.word = word
        self.kind = kind
        self.correct = correct
        self.at = at
        self.updatesMemory = updatesMemory
    }
}

public struct AnswerOutcome: Equatable, Sendable {
    public let before: Familiarity
    public let after: Familiarity
    public let memory: MemoryState
}

/// An entry's practice state before a change, so "I know this" can be undone.
public struct MemorySnapshot: Equatable, Sendable {
    let entryID: PersistentIdentifier
    let memory: MemoryState
    let familiarity: Familiarity
    let status: LearningStatus
    let introducedAt: Date?

    init(_ entry: VocabEntry) {
        entryID = entry.persistentModelID
        memory = entry.memory
        familiarity = entry.familiarity
        status = entry.learningStatus
        introducedAt = entry.introducedAt
    }
}

extension VocabEntry {
    /// The practice fields as one value.
    var memory: MemoryState {
        get {
            MemoryState(stability: stability, difficulty: difficulty, run: run, dueAt: dueAt, lastAnsweredAt: lastAnsweredAt)
        }
        set {
            stability = newValue.stability
            difficulty = newValue.difficulty
            run = newValue.run
            dueAt = newValue.dueAt
            lastAnsweredAt = newValue.lastAnsweredAt
        }
    }
}

/// A sentence to keep with the answer that graded it (Story 10).
public struct OwnSentenceInput: Sendable {
    public let text: String
    public let original: String?
    public let kind: CardKind
    public let knew: Bool
    public let writtenAt: Date

    public init(text: String, original: String?, kind: CardKind, knew: Bool, writtenAt: Date) {
        self.text = text
        self.original = original
        self.kind = kind
        self.knew = knew
        self.writtenAt = writtenAt
    }
}

/// A kept sentence as the word's detail lists it.
public struct OwnSentenceItem: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let text: String
    public let original: String?
    public let kind: CardKind
    public let knew: Bool
    public let writtenAt: Date
}

/// The newest of a word's kept sentences and how many it has in all.
public struct OwnSentenceList: Equatable, Sendable {
    public let sentences: [OwnSentenceItem]
    public let total: Int
}
