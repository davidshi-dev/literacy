import Foundation
import SwiftData

/// How well the user knows a word. Set by hand until the learning phase's tests assess it.
public enum Familiarity: Int, CaseIterable, Codable, Sendable {
    case unfamiliar = 1, recognize, know, confident, fullyFamiliar
}

/// The two lists a word is in by familiarity: fully familiar words are Learned, all others To Learn (001 Story 4).
public enum WordList: Sendable {
    case toLearn, learned

    /// The familiarity levels the list holds.
    public var levels: ClosedRange<Int> {
        switch self {
        case .toLearn: Familiarity.unfamiliar.rawValue...Familiarity.confident.rawValue
        case .learned: Familiarity.fullyFamiliar.rawValue...Familiarity.fullyFamiliar.rawValue
        }
    }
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
    /// 021: the answer kind of re-reading a passage. Never a card in a session: it is left out of `allCases`.
    case reread

    public static var allCases: [CardKind] { [.read, .writeReading, .chooseMeaning, .writeSentence, .writeSentenceReading, .translate, .fillGap] }

    public var isSentence: Bool {
        switch self {
        case .writeSentence, .writeSentenceReading, .translate, .fillGap: true
        case .read, .writeReading, .chooseMeaning, .reread: false
        }
    }

    /// The app checks the answer; routines offer only these.
    public var isChecked: Bool { self == .writeReading || self == .chooseMeaning || self == .fillGap }

    public var needsReadingAid: Bool { self == .writeReading || self == .writeSentenceReading }

    /// Sentence kinds start at familiarity 2; the kinds that type a reading need the language to have a reading aid.
    public func canBeAsked(at familiarity: Familiarity, hasReadingAid: Bool) -> Bool {
        if isSentence, familiarity == .unfamiliar { return false }
        if needsReadingAid { return hasReadingAid }
        return true
    }
}

/// Where a sighting came from. Stored values never change. Screenshots and shared text are `screenshot`, photos and
/// shared images and PDFs are `viewing`.
public enum CaptureOrigin: String, Codable, Sendable {
    case screenshot, keyboard, viewing, wordOfTheHour, conversation
}

/// The persisted class is `WordEntry`, used everywhere as `VocabEntry`.
public typealias VocabEntry = SchemaV11.WordEntry
public typealias Occasion = SchemaV11.Occasion
public typealias PracticeAnswer = SchemaV11.PracticeAnswer
public typealias WeekSummary = SchemaV6.WeekSummary

public enum SchemaV5: VersionedSchema {
    public static let versionIdentifier = Schema.Version(5, 0, 0)
    public static var models: [any PersistentModel.Type] { [WordEntry.self, Occasion.self, PracticeAnswer.self] }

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

        /// Days the word is expected to stay at 90% recall. Nil until its first answer (research R1).
        public internal(set) var stability: Double?
        /// FSRS difficulty, 1-10. Nil until its first answer.
        public internal(set) var difficulty: Double?
        /// Consecutive right answers; sets familiarity 1-4 (research R2).
        public internal(set) var run: Int = 0
        /// Next due time. Nil means new or fully familiar.
        public internal(set) var dueAt: Date?
        public internal(set) var lastAnsweredAt: Date?
        /// Time of the first answer. It counts new words per day.
        public internal(set) var introducedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \PracticeAnswer.entry)
        public internal(set) var answers: [PracticeAnswer] = []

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
        /// How the passage is read (pinyin for Chinese), one group per segmented word. Nil for older sightings
        /// and for languages without a separate reading.
        public internal(set) var reading: String?
        /// The passage in the list's native language, recorded when translation finishes. For a keyboard
        /// sighting, the native-language text the user typed.
        public internal(set) var translation: String?
        /// Small crop of the passage area. Nil for keyboard occasions (004).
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
    /// The passage's picture-filter numbers. Nil outside a capture.
    public let numbers: PassageRecord?

    public init(id: UUID = UUID(), text: String, reading: String? = nil, translation: String? = nil, cropJPEG: Data?,
                origin: CaptureOrigin, capturedAt: Date = .now, words: [WordToken], numbers: PassageRecord? = nil) {
        self.numbers = numbers
        self.id = id
        self.text = text
        self.reading = reading
        self.translation = translation
        self.cropJPEG = cropJPEG
        self.origin = origin
        self.capturedAt = capturedAt
        self.words = words
    }

    /// The occasions collection stores, each with its learnable words. An occasion with none is never stored.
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

    /// Both collections' words together. A word in both counts once, and is new if either created it.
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

/// SchemaV6 (020-progress-report) adds `WeekSummary` and `PracticeAnswer.familiarityAfterRaw`. SchemaV5 stays as it
/// was shipped so a V5 store opens; the three V5 models are copied here with that one field added.
public enum SchemaV6: VersionedSchema {
    public static let versionIdentifier = Schema.Version(6, 0, 0)
    public static var models: [any PersistentModel.Type] { [WordEntry.self, Occasion.self, PracticeAnswer.self, WeekSummary.self] }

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

        /// Days the word is expected to stay at 90% recall. Nil until its first answer (research R1).
        public internal(set) var stability: Double?
        /// FSRS difficulty, 1-10. Nil until its first answer.
        public internal(set) var difficulty: Double?
        /// Consecutive right answers; sets familiarity 1-4 (research R2).
        public internal(set) var run: Int = 0
        /// Next due time. Nil means new or fully familiar.
        public internal(set) var dueAt: Date?
        public internal(set) var lastAnsweredAt: Date?
        /// Time of the first answer. It counts new words per day.
        public internal(set) var introducedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \PracticeAnswer.entry)
        public internal(set) var answers: [PracticeAnswer] = []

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
        /// How the passage is read (pinyin for Chinese), one group per segmented word. Nil for older sightings
        /// and for languages without a separate reading.
        public internal(set) var reading: String?
        /// The passage in the list's native language, recorded when translation finishes. For a keyboard
        /// sighting, the native-language text the user typed.
        public internal(set) var translation: String?
        /// Small crop of the passage area. Nil for keyboard occasions (004).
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
        /// The word's familiarity (1-5) right after this answer. Nil for answers from before SchemaV6.
        private(set) var familiarityAfterRaw: Int?

        public var kind: CardKind { CardKind(rawValue: kindRaw) ?? .read }
        public var familiarityAfter: Familiarity? { familiarityAfterRaw.flatMap(Familiarity.init(rawValue:)) }

        init(id: UUID = UUID(), entry: WordEntry, answeredAt: Date, kind: CardKind, correct: Bool, isRepeat: Bool = false,
             familiarityAfter: Familiarity? = nil) {
            self.id = id
            self.entry = entry
            self.answeredAt = answeredAt
            self.kindRaw = kind.rawValue
            self.correct = correct
            self.isRepeat = isRepeat
            self.familiarityAfterRaw = familiarityAfter?.rawValue
        }
    }

    /// One finished week of one list, written once when the week has ended and never changed (data-model 020).
    @Model
    public final class WeekSummary {
        #Unique<WeekSummary>([\.languageRaw, \.nativeRaw, \.weekStart])

        public private(set) var languageRaw: String
        public private(set) var nativeRaw: String
        /// Monday 00:00 local.
        public private(set) var weekStart: Date
        /// Words at familiarity 1 to 5 at the end of the week.
        public private(set) var levelCounts: [Int]
        public private(set) var wordsMet: Int
        public private(set) var newWords: Int
        public private(set) var wordsPractised: Int
        public private(set) var answers: Int
        public private(set) var answersRight: Int
        /// No longer written or read (the coverage figure was dropped). Kept so the store needs no migration.
        public private(set) var coverage: Double?

        init(language: String, native: String, week: WeekReport) {
            languageRaw = language
            nativeRaw = native
            weekStart = week.weekStart
            levelCounts = week.levelCounts
            wordsMet = week.wordsMet
            newWords = week.newWords
            wordsPractised = week.wordsPractised
            answers = week.answers
            answersRight = week.answersRight
        }

        var report: WeekReport {
            WeekReport(weekStart: weekStart, levelCounts: levelCounts, wordsMet: wordsMet, newWords: newWords,
                       wordsPractised: wordsPractised, answers: answers, answersRight: answersRight)
        }
    }
}

/// SchemaV7 (022-character-breakdown) adds `CharacterHook`. The four V6 models are unchanged, so V7 lists them as
/// they are and SchemaV6 stays as shipped.
public enum SchemaV7: VersionedSchema {
    public static let versionIdentifier = Schema.Version(7, 0, 0)
    public static var models: [any PersistentModel.Type] {
        SchemaV6.models + [CharacterHook.self]
    }

    /// The one memory hook kept for a character in a learning and native language pair (022 data-model). The line from the parts is not
    /// stored. A hook the user wrote or edited is never replaced by a model hook.
    @Model
    public final class CharacterHook {
        #Unique<CharacterHook>([\.languageRaw, \.character, \.nativeRaw])

        /// BCP-47 learning-language id (`LearningLanguage.id`).
        public private(set) var languageRaw: String
        public private(set) var character: String
        /// BCP-47 native-language id: the hook is written in it.
        public private(set) var nativeRaw: String
        public internal(set) var text: String
        /// True once the user wrote or edited the text.
        public internal(set) var isEdited: Bool
        public internal(set) var updatedAt: Date

        init(language: String, character: String, native: String, text: String, isEdited: Bool, updatedAt: Date) {
            languageRaw = language
            self.character = character
            nativeRaw = native
            self.text = text
            self.isEdited = isEdited
            self.updatedAt = updatedAt
        }
    }
}

public typealias CharacterHook = SchemaV7.CharacterHook

/// SchemaV8 (022-character-breakdown) adds `PartProgress`. The V7 models are unchanged.
public enum SchemaV8: VersionedSchema {
    public static let versionIdentifier = Schema.Version(8, 0, 0)
    public static var models: [any PersistentModel.Type] {
        SchemaV7.models + [PartProgress.self]
    }

    /// Memory state of one character part (radical or component) in a language pair, scheduled like a word card (022 data-model).
    @Model
    public final class PartProgress {
        #Unique<PartProgress>([\.languageRaw, \.part, \.nativeRaw])
        #Index<PartProgress>([\.dueAt])

        public private(set) var languageRaw: String
        public private(set) var part: String
        public private(set) var nativeRaw: String
        /// Days the part is expected to stay at 90% recall. Nil until its first answer.
        public internal(set) var stability: Double?
        /// FSRS difficulty, 1-10. Nil until its first answer.
        public internal(set) var difficulty: Double?
        /// Consecutive right answers.
        public internal(set) var run: Int = 0
        public internal(set) var dueAt: Date?
        public internal(set) var lastAnsweredAt: Date?

        init(language: String, part: String, native: String) {
            languageRaw = language
            self.part = part
            nativeRaw = native
        }
    }
}

/// SchemaV9 (008-recognition-quality) adds `Occasion.numbers`. The other V6 models that point at `Occasion` are copied
/// here unchanged, so SchemaV6 stays as shipped; `WeekSummary`, `CharacterHook` and `PartProgress` are as they were.
public enum SchemaV9: VersionedSchema {
    public static let versionIdentifier = Schema.Version(9, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [WordEntry.self, Occasion.self, PracticeAnswer.self, WeekSummary.self, CharacterHook.self, SchemaV8.PartProgress.self]
    }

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

        /// Days the word is expected to stay at 90% recall. Nil until its first answer (research R1).
        public internal(set) var stability: Double?
        /// FSRS difficulty, 1-10. Nil until its first answer.
        public internal(set) var difficulty: Double?
        /// Consecutive right answers; sets familiarity 1-4 (research R2).
        public internal(set) var run: Int = 0
        /// Next due time. Nil means new or fully familiar.
        public internal(set) var dueAt: Date?
        public internal(set) var lastAnsweredAt: Date?
        /// Time of the first answer. It counts new words per day.
        public internal(set) var introducedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \PracticeAnswer.entry)
        public internal(set) var answers: [PracticeAnswer] = []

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
        /// How the passage is read (pinyin for Chinese), one group per segmented word. Nil for older sightings
        /// and for languages without a separate reading.
        public internal(set) var reading: String?
        /// The passage in the list's native language, recorded when translation finishes. For a keyboard
        /// sighting, the native-language text the user typed.
        public internal(set) var translation: String?
        /// Small crop of the passage area. Nil for keyboard occasions (004).
        @Attribute(.externalStorage) public private(set) var cropJPEG: Data?
        var originRaw: String
        public private(set) var capturedAt: Date
        /// The passage's picture-filter numbers, kept so a word report filed later carries them (008 Story 2). Nil for
        /// older sightings, keyboard, shared text and word-of-the-hour sightings.
        public private(set) var numbers: PassageRecord?
        public internal(set) var entries: [WordEntry] = []

        public var origin: CaptureOrigin { CaptureOrigin(rawValue: originRaw) ?? .screenshot }

        init(id: UUID, text: String, reading: String? = nil, translation: String? = nil, cropJPEG: Data?,
             origin: CaptureOrigin, capturedAt: Date, numbers: PassageRecord? = nil) {
            self.numbers = numbers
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
        /// The word's familiarity (1-5) right after this answer. Nil for answers from before SchemaV6.
        private(set) var familiarityAfterRaw: Int?

        public var kind: CardKind { CardKind(rawValue: kindRaw) ?? .read }
        public var familiarityAfter: Familiarity? { familiarityAfterRaw.flatMap(Familiarity.init(rawValue:)) }

        init(id: UUID = UUID(), entry: WordEntry, answeredAt: Date, kind: CardKind, correct: Bool, isRepeat: Bool = false,
             familiarityAfter: Familiarity? = nil) {
            self.id = id
            self.entry = entry
            self.answeredAt = answeredAt
            self.kindRaw = kind.rawValue
            self.correct = correct
            self.isRepeat = isRepeat
            self.familiarityAfterRaw = familiarityAfter?.rawValue
        }
    }

}

/// SchemaV11 (021-rereading-practice) adds `Occasion.rereadAt`. The three models that point at `Occasion` are copied here
/// unchanged otherwise, so SchemaV9 stays as shipped; `WeekSummary` and `CharacterHook` are as they were.
public enum SchemaV11: VersionedSchema {
    public static let versionIdentifier = Schema.Version(11, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [WordEntry.self, Occasion.self, PracticeAnswer.self, WeekSummary.self, CharacterHook.self]
    }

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

        /// Days the word is expected to stay at 90% recall. Nil until its first answer (research R1).
        public internal(set) var stability: Double?
        /// FSRS difficulty, 1-10. Nil until its first answer.
        public internal(set) var difficulty: Double?
        /// Consecutive right answers; sets familiarity 1-4 (research R2).
        public internal(set) var run: Int = 0
        /// Next due time. Nil means new or fully familiar.
        public internal(set) var dueAt: Date?
        public internal(set) var lastAnsweredAt: Date?
        /// Time of the first answer. It counts new words per day.
        public internal(set) var introducedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \PracticeAnswer.entry)
        public internal(set) var answers: [PracticeAnswer] = []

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
        #Index<Occasion>([\.text], [\.rereadAt])

        @Attribute(.unique) public private(set) var id: UUID
        public internal(set) var text: String
        /// How the passage is read (pinyin for Chinese), one group per segmented word. Nil for older sightings
        /// and for languages without a separate reading.
        public internal(set) var reading: String?
        /// The passage in the list's native language, recorded when translation finishes. For a keyboard
        /// sighting, the native-language text the user typed.
        public internal(set) var translation: String?
        /// Small crop of the passage area. Nil for keyboard occasions (004).
        @Attribute(.externalStorage) public private(set) var cropJPEG: Data?
        var originRaw: String
        public private(set) var capturedAt: Date
        /// The passage's picture-filter numbers, kept so a word report filed later carries them (008 Story 2). Nil for
        /// older sightings, keyboard, shared text and word-of-the-hour sightings.
        public private(set) var numbers: PassageRecord?
        /// When the passage was last re-read (021-rereading-practice). Nil if never; it rests for 30 days after.
        public internal(set) var rereadAt: Date?
        public internal(set) var entries: [WordEntry] = []

        public var origin: CaptureOrigin { CaptureOrigin(rawValue: originRaw) ?? .screenshot }

        init(id: UUID, text: String, reading: String? = nil, translation: String? = nil, cropJPEG: Data?,
             origin: CaptureOrigin, capturedAt: Date, numbers: PassageRecord? = nil) {
            self.numbers = numbers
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
        /// The word's familiarity (1-5) right after this answer. Nil for answers from before SchemaV6.
        private(set) var familiarityAfterRaw: Int?

        public var kind: CardKind { CardKind(rawValue: kindRaw) ?? .read }
        public var familiarityAfter: Familiarity? { familiarityAfterRaw.flatMap(Familiarity.init(rawValue:)) }

        init(id: UUID = UUID(), entry: WordEntry, answeredAt: Date, kind: CardKind, correct: Bool, isRepeat: Bool = false,
             familiarityAfter: Familiarity? = nil) {
            self.id = id
            self.entry = entry
            self.answeredAt = answeredAt
            self.kindRaw = kind.rawValue
            self.correct = correct
            self.isRepeat = isRepeat
            self.familiarityAfterRaw = familiarityAfter?.rawValue
        }
    }
}

/// SchemaV10 (022-character-breakdown) drops `PartProgress`: part cards are cut. The V9 models are unchanged.
public enum SchemaV10: VersionedSchema {
    public static let versionIdentifier = Schema.Version(10, 0, 0)
    public static var models: [any PersistentModel.Type] {
        SchemaV9.models.filter { $0 != SchemaV8.PartProgress.self }
    }
}

/// The plan for the live store. V5 to V6 adds a model and an optional field, V6 to V7 and V7 to V8 add a model, V8 to V9 adds an optional field,
/// V9 to V10 removes a model, V10 to V11 adds an optional field: all lightweight.
enum VocabularyMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV5.self, SchemaV6.self, SchemaV7.self, SchemaV8.self, SchemaV9.self, SchemaV10.self, SchemaV11.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
         .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
         .lightweight(fromVersion: SchemaV7.self, toVersion: SchemaV8.self),
         .lightweight(fromVersion: SchemaV8.self, toVersion: SchemaV9.self),
         .lightweight(fromVersion: SchemaV9.self, toVersion: SchemaV10.self),
         .lightweight(fromVersion: SchemaV10.self, toVersion: SchemaV11.self)]
    }
}
