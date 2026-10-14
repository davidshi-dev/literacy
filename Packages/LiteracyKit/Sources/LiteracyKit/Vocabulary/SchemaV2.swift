import Foundation
import SwiftData

/// The stored-data shape before practice. Frozen: only `VocabularyMigration` uses it, to open stores written
/// before SchemaV4 (V3 only added an index on `Occasion.text`, which SwiftData does not tell apart). Never edit.
enum SchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)
    public static var models: [any PersistentModel.Type] { [WordEntry.self, Occasion.self] }

    /// One word in the "To Learn" dictionary. Each linked occasion is one sighting.
    @Model
    final class WordEntry {
        #Unique<WordEntry>([\.languageRaw, \.nativeRaw, \.text])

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

        public var language: String { languageRaw }
        public var native: String { nativeRaw }

        public var familiarity: Familiarity {
            get { Familiarity(rawValue: familiarityRaw) ?? .unfamiliar }
            set { familiarityRaw = newValue.rawValue }
        }

        public var learningStatus: LearningStatus {
            LearningStatus(rawValue: learningStatusRaw) ?? .new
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
    final class Occasion {
        @Attribute(.unique) public private(set) var id: UUID
        public internal(set) var text: String
        /// How the passage is read (pinyin for Chinese), one group per segmented word; nil for older sightings
        /// and for languages without a separate reading.
        public internal(set) var reading: String?
        /// The passage in the list's native language, recorded once translation finishes.
        public internal(set) var translation: String?
        /// Small crop of the passage area; nil for keyboard occasions (004-keyboard-translate-and-capture).
        @Attribute(.externalStorage) public private(set) var cropJPEG: Data?
        private var originRaw: String
        public private(set) var capturedAt: Date
        public internal(set) var entries: [WordEntry] = []

        public var origin: CaptureOrigin { CaptureOrigin(rawValue: originRaw) ?? .screenshot }

        init(id: UUID, text: String, reading: String? = nil, cropJPEG: Data?, origin: CaptureOrigin,
             capturedAt: Date) {
            self.id = id
            self.text = text
            self.reading = reading
            self.cropJPEG = cropJPEG
            self.originRaw = origin.rawValue
            self.capturedAt = capturedAt
        }
    }
}
