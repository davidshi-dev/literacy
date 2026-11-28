import Foundation
import SwiftData

/// A word that practice can ask: a To Learn entry (`entryID` set) or, for a routine whose list is short, a
/// dictionary word that is not in the list. Its answer is never recorded.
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

/// The sentence that a read card shows: a sentence that had the word where the user met it.
public struct PracticePassage: Equatable, Sendable {
    public let text: String
    /// The stored translation. It is kept only if the sentence is the whole sighting.
    public let translation: String?
    /// The crop of the sighting. It is kept only if the sentence is the whole sighting.
    public let cropJPEG: Data?
    /// The sighting from the owner's captures that the sentence comes from. Nil for a bundled library sentence.
    public let sightingID: UUID?
}

/// A sighting as a word report needs it: its text, its words in passage order, its crop and its source.
public struct ReportSighting: Equatable, Sendable {
    public let id: UUID
    public let text: String
    public let words: [String]
    public let cropJPEG: Data?
    public let origin: CaptureOrigin
    /// The passage's picture-filter numbers. Nil for a sighting saved before they were kept, or not from a capture.
    public let numbers: PassageRecord?

    public init(_ occasion: Occasion) {
        numbers = occasion.numbers
        id = occasion.id
        text = occasion.text
        words = PassageOrder.words(occasion.entries.map(\.text), in: occasion.text)
        cropJPEG = occasion.cropJPEG
        origin = occasion.origin
    }
}

/// A sentence that a hint or a sentence card can use, and the sighting that it comes from (nil for the bundled library's).
/// `translation` is the sighting's stored translation. It is kept only if the sentence is the whole sighting.
struct HintSentence: Equatable, Sendable {
    let text: String
    let sightingID: UUID?
    var translation: String?
}

/// What the practice screen shows and whether "Learn more" is offered.
public struct PracticeCounts: Equatable, Sendable {
    public let dueNow: Int
    /// New words that can still enter practice today under the daily limit.
    public let newLeftToday: Int
    /// Words that were never answered and are not fully familiar, with no daily limit.
    public let newAvailable: Int
    public let practisedToday: Int
    /// The earliest due time after now. Nil if nothing is scheduled.
    public let nextDueAt: Date?

    /// Nothing is due and today's new words are used, but the user can learn more.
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
    /// False for the repeat of a word that was answered wrong. It is recorded, but its run and schedule do not change.
    public let updatesMemory: Bool
    /// Counts the word if this answer is its first, so it enters practice. Nil counts nothing.
    public let startLevel: StartLevel?

    public init(word: PracticeWord, kind: CardKind, correct: Bool, at: Date, updatesMemory: Bool = true,
                startLevel: StartLevel?) {
        self.word = word
        self.kind = kind
        self.correct = correct
        self.at = at
        self.updatesMemory = updatesMemory
        self.startLevel = startLevel
    }
}

public struct AnswerOutcome: Equatable, Sendable {
    public let before: Familiarity
    public let after: Familiarity
    public let memory: MemoryState
}

/// An entry's practice state before a change, so the user can undo "I know this".
public struct MemorySnapshot: Equatable, Sendable {
    public let entryID: PersistentIdentifier
    let memory: MemoryState
    public let familiarity: Familiarity
    let status: LearningStatus
    let introducedAt: Date?

    init(_ entry: VocabEntry) {
        entryID = entry.persistentModelID
        memory = entry.memory
        familiarity = entry.familiarity
        status = entry.learningStatus
        introducedAt = entry.introducedAt
    }

    /// Puts the whole saved state back on `entry`.
    func restore(to entry: VocabEntry) {
        entry.memory = memory
        entry.familiarity = familiarity
        entry.learningStatus = status
        entry.introducedAt = introducedAt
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
