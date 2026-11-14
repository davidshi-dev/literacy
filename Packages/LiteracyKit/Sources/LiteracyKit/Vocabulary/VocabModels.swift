import Foundation
import SwiftData

/// How well the user knows a word. Set by hand until the learning phase's tests assess it.
public enum Familiarity: Int, CaseIterable, Codable, Sendable {
    case unfamiliar = 1, recognize, know, confident, fullyFamiliar
}

/// `.new` until the word's first practice answer, then `.learning`.
public enum LearningStatus: String, Codable, Sendable {
    case new, learning
}

/// How a practice card asks its word (011-word-practice).
public enum CardKind: String, CaseIterable, Codable, Sendable {
    case read, writeReading, chooseMeaning
    /// Story 10: the word used in a sentence, from familiarity 2.
    case writeSentence, writeSentenceReading, translate, fillGap

    public var isSentence: Bool {
        switch self {
        case .writeSentence, .writeSentenceReading, .translate, .fillGap: true
        case .read, .writeReading, .chooseMeaning: false
        }
    }

    /// The app checks the answer; routines offer only these.
    public var isChecked: Bool { self == .writeReading || self == .chooseMeaning || self == .fillGap }

    /// The kinds that type a reading need the language to have a reading aid.
    public var needsReadingAid: Bool { self == .writeReading || self == .writeSentenceReading }

    /// Sentence kinds start at familiarity 2.
    public func canBeAsked(at familiarity: Familiarity, hasReadingAid: Bool) -> Bool {
        if isSentence, familiarity == .unfamiliar { return false }
        if needsReadingAid { return hasReadingAid }
        return true
    }
}

/// Where a sighting came from. Stored values never change; `title` is what the app shows: screenshots
/// and shared text are Reading, the keyboard is Writing, photos and shared images and PDFs are Viewing.
public enum CaptureOrigin: String, Codable, Sendable {
    case screenshot, keyboard, viewing, wordOfTheHour

    public var title: String {
        switch self {
        case .screenshot: "Reading"
        case .keyboard: "Writing"
        case .viewing: "Viewing"
        case .wordOfTheHour: "Word of the Hour"
        }
    }

    /// SF Symbol name.
    public var symbol: String {
        switch self {
        case .screenshot: "text.viewfinder"
        case .keyboard: "keyboard"
        case .viewing: "camera"
        case .wordOfTheHour: "sun.max"
        }
    }
}

/// The persisted class is `WordEntry`, used everywhere as `VocabEntry`.
public typealias VocabEntry = SchemaV6.WordEntry
public typealias Occasion = SchemaV6.Occasion
public typealias PracticeAnswer = SchemaV6.PracticeAnswer
public typealias OwnSentence = SchemaV6.OwnSentence

public enum SchemaV6: VersionedSchema {
    public static let versionIdentifier = Schema.Version(6, 0, 0)
    public static var models: [any PersistentModel.Type] { [WordEntry.self, Occasion.self, PracticeAnswer.self, OwnSentence.self] }

    /// One word in the "To Learn" dictionary. Each linked occasion is one sighting.
    @Model
    public final class WordEntry {
        #Unique<WordEntry>([\.languageRaw, \.nativeRaw, \.text])
        #Index<WordEntry>([\.dueAt], [\.introducedAt])

        /// BCP-47 learning-language id (`LearningLanguage.id`).
        public private(set) var languageRaw: String
        /// BCP-47 native-language id: each (learning, native) pair is its own list.
        public private(set) var nativeRaw: String
        public private(set) var text: String
        public private(set) var readings: [Reading]
        /// First sighting.
        public private(set) var createdAt: Date
        private(set) var familiarityRaw: Int
        private var learningStatusRaw: String
        /// Always `occasions.count`; stored so the list can sort by it.
        public internal(set) var sightingCount: Int
        @Relationship(inverse: \Occasion.entries)
        public internal(set) var occasions: [Occasion] = []

        /// Days the word is expected to stay at 90% recall; nil until its first answer (research R1).
        public internal(set) var stability: Double?
        /// FSRS difficulty, 1-10; nil until its first answer.
        public internal(set) var difficulty: Double?
        /// Consecutive right answers; sets familiarity 1-4 (research R2).
        public internal(set) var run: Int = 0
        /// Next due time; nil = new or fully familiar.
        public internal(set) var dueAt: Date?
        public internal(set) var lastAnsweredAt: Date?
        /// Time of the first answer; counts new words per day.
        public internal(set) var introducedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \PracticeAnswer.entry)
        public internal(set) var answers: [PracticeAnswer] = []
        @Relationship(deleteRule: .cascade, inverse: \OwnSentence.entry)
        public internal(set) var ownSentences: [OwnSentence] = []

        public var language: String { languageRaw }
        public var native: String { nativeRaw }

        public var familiarity: Familiarity {
            get { Familiarity(rawValue: familiarityRaw) ?? .unfamiliar }
            set { familiarityRaw = newValue.rawValue }
        }

        public internal(set) var learningStatus: LearningStatus {
            get { LearningStatus(rawValue: learningStatusRaw) ?? .new }
            set { learningStatusRaw = newValue.rawValue }
        }

        init(language: String, native: String, text: String, readings: [Reading], createdAt: Date,
             familiarity: Familiarity = .unfamiliar) {
            self.languageRaw = language
            self.nativeRaw = native
            self.text = text
            self.readings = readings
            self.createdAt = createdAt
            self.familiarityRaw = familiarity.rawValue
            self.learningStatusRaw = LearningStatus.new.rawValue
            self.sightingCount = 0
        }
    }

    /// One time something was seen (a passage) or typed; shared by every word in it.
    @Model
    public final class Occasion {
        #Index<Occasion>([\.text])

        @Attribute(.unique) public private(set) var id: UUID
        public internal(set) var text: String
        /// How the passage is read (pinyin for Chinese), one group per segmented word; nil for older sightings
        /// and for languages without a separate reading.
        public internal(set) var reading: String?
        /// The passage in the list's native language, recorded once translation finishes; for a keyboard
        /// sighting, the native-language text the user typed.
        public internal(set) var translation: String?
        /// Small crop of the passage area; nil for keyboard occasions (004-keyboard-translate-and-capture).
        @Attribute(.externalStorage) public private(set) var cropJPEG: Data?
        var originRaw: String
        public private(set) var capturedAt: Date
        public internal(set) var entries: [WordEntry] = []

        public var origin: CaptureOrigin { CaptureOrigin(rawValue: originRaw) ?? .screenshot }

        init(id: UUID, text: String, reading: String? = nil, translation: String? = nil, cropJPEG: Data?,
             origin: CaptureOrigin, capturedAt: Date) {
            self.id = id
            self.text = text
            self.reading = reading
            self.translation = translation
            self.cropJPEG = cropJPEG
            self.originRaw = origin.rawValue
            self.capturedAt = capturedAt
        }
    }

    /// One practice card answered (011-word-practice).
    @Model
    public final class PracticeAnswer {
        @Attribute(.unique) public private(set) var id: UUID
        public internal(set) var entry: WordEntry?
        public private(set) var answeredAt: Date
        private(set) var kindRaw: String
        public private(set) var correct: Bool
        /// The answer was a wrong word's repeat (`PracticeAnswerInput.updatesMemory == false`). Rows from before
        /// SchemaV5 are false.
        public private(set) var isRepeat: Bool = false

        public var kind: CardKind { CardKind(rawValue: kindRaw) ?? .read }

        init(id: UUID = UUID(), entry: WordEntry, answeredAt: Date, kind: CardKind, correct: Bool, isRepeat: Bool = false) {
            self.id = id
            self.entry = entry
            self.answeredAt = answeredAt
            self.kindRaw = kind.rawValue
            self.correct = correct
            self.isRepeat = isRepeat
        }
    }

    /// A sentence the user wrote or translated on a card, kept with its grade (011 Story 10). Only graded sentences exist.
    @Model
    public final class OwnSentence {
        @Attribute(.unique) public private(set) var id: UUID
        public internal(set) var entry: WordEntry?
        public private(set) var text: String
        /// Translate cards: the sentence that was translated.
        public private(set) var original: String?
        private(set) var kindRaw: String
        public private(set) var knew: Bool
        public private(set) var writtenAt: Date

        public var kind: CardKind { CardKind(rawValue: kindRaw) ?? .writeSentence }

        init(id: UUID = UUID(), entry: WordEntry, text: String, original: String?, kind: CardKind, knew: Bool, writtenAt: Date) {
            self.id = id
            self.entry = entry
            self.text = text
            self.original = original
            self.kindRaw = kind.rawValue
            self.knew = knew
            self.writtenAt = writtenAt
        }
    }
}

/// One passage (or typed text) prepared for `VocabularyStore.collect`.
public struct NewOccasion: Sendable {
    public let id: UUID
    public let text: String
    public let reading: String?
    public let translation: String?
    public let cropJPEG: Data?
    public let origin: CaptureOrigin
    public let capturedAt: Date
    public let words: [WordToken]

    public init(id: UUID = UUID(), text: String, reading: String? = nil, translation: String? = nil, cropJPEG: Data?,
                origin: CaptureOrigin, capturedAt: Date = .now, words: [WordToken]) {
        self.id = id
        self.text = text
        self.reading = reading
        self.translation = translation
        self.cropJPEG = cropJPEG
        self.origin = origin
        self.capturedAt = capturedAt
        self.words = words
    }

    /// The occasions collection stores, each with its learnable words: one with none is never stored.
    static func storable(_ occasions: [NewOccasion], in language: any LearningLanguage) -> [(NewOccasion, [WordToken])] {
        occasions.map { ($0, $0.words.filter(language.isLearnable)) }.filter { !$0.1.isEmpty }
    }
}

/// What a collection touched, as word texts so a list can be filtered to them. The counts
/// are derived, so merging two summaries by union never counts a word twice.
public struct CollectionSummary: Equatable, Sendable {
    /// Every distinct word the collection linked to a sighting.
    public let wordTexts: Set<String>
    /// The words of `wordTexts` that had no entry before.
    public let newTexts: Set<String>

    /// Distinct words collected.
    public var words: Int { wordTexts.count }
    /// Entries created.
    public var new: Int { newTexts.count }

    public init(wordTexts: Set<String>, newTexts: Set<String>) {
        self.wordTexts = wordTexts
        self.newTexts = newTexts
    }

    /// Both collections' words together; a word in both counts once, and is new if either created it.
    public func merged(with other: CollectionSummary) -> CollectionSummary {
        CollectionSummary(wordTexts: wordTexts.union(other.wordTexts), newTexts: newTexts.union(other.newTexts))
    }
}

public enum EntrySort: Sendable {
    /// By first sighting, newest first.
    case newest
    /// By sighting count, highest first.
    case mostSeen
}

/// V2 and V3 differ only by an index, which SwiftData does not tell apart, so one stage opens a store of either
/// and adds practice's fields (all optional or defaulted) and the answers model; a second adds
/// `PracticeAnswer.isRepeat`, false for every earlier answer; a third adds the own-sentence model (Story 10). Every entry, sighting and answer carries over untouched.
enum VocabularyMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV2.self, SchemaV4.self, SchemaV5.self, SchemaV6.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV4.self),
         .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
         .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self)]
    }
}
