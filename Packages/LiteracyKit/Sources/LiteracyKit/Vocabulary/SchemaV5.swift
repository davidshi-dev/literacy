import Foundation
import SwiftData

/// The stored-data shape with practice and `PracticeAnswer.isRepeat`, before own sentences. Frozen: only
/// `VocabularyMigration` and the migration tests use it. Never edit.
enum SchemaV5: VersionedSchema {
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
}
