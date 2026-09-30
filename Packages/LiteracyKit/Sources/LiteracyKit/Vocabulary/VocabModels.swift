import Foundation
import SwiftData

/// How well the user knows a word. Set by hand until the learning phase's tests assess it.
public enum Familiarity: Int, CaseIterable, Codable, Sendable {
    case unfamiliar = 1, recognize, know, confident, fullyFamiliar
}

/// Owned by the learning phase; this feature only ever writes `.new`.
public enum LearningStatus: String, Codable, Sendable {
    case new
}

/// Where a sighting came from. Stored values never change; `title` is what the app shows: screenshots
/// and shared text are Reading, the keyboard is Writing, photos and shared images and PDFs are Viewing.
public enum CaptureOrigin: String, Codable, Sendable {
    case screenshot, keyboard, viewing

    public var title: String {
        switch self {
        case .screenshot: "Reading"
        case .keyboard: "Writing"
        case .viewing: "Viewing"
        }
    }

    /// SF Symbol name.
    public var symbol: String {
        switch self {
        case .screenshot: "text.viewfinder"
        case .keyboard: "keyboard"
        case .viewing: "camera"
        }
    }
}

/// The persisted class is `WordEntry`, used everywhere as `VocabEntry`.
public typealias VocabEntry = SchemaV2.WordEntry
public typealias Occasion = SchemaV2.Occasion

public enum SchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)
    public static var models: [any PersistentModel.Type] { [WordEntry.self, Occasion.self] }

    /// One word in the "To Learn" dictionary. Each linked occasion is one sighting.
    @Model
    public final class WordEntry {
        #Unique<WordEntry>([\.languageRaw, \.nativeRaw, \.text])

        /// BCP-47 learning-language id (`LearningLanguage.id`).
        public private(set) var languageRaw: String
        /// BCP-47 native-language id: each (learning, native) pair is its own list (005-language-selection FR-007a).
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
    public final class Occasion {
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

/// One passage (or typed text) prepared for `VocabularyStore.collect`.
public struct NewOccasion: Sendable {
    public let id: UUID
    public let text: String
    public let reading: String?
    public let cropJPEG: Data?
    public let origin: CaptureOrigin
    public let capturedAt: Date
    public let words: [WordToken]

    public init(id: UUID = UUID(), text: String, reading: String? = nil, cropJPEG: Data?, origin: CaptureOrigin,
                capturedAt: Date = .now, words: [WordToken]) {
        self.id = id
        self.text = text
        self.reading = reading
        self.cropJPEG = cropJPEG
        self.origin = origin
        self.capturedAt = capturedAt
        self.words = words
    }
}

public struct CollectionSummary: Equatable, Sendable {
    /// Distinct words collected.
    public let words: Int
    /// Entries created.
    public let new: Int

    public init(words: Int, new: Int) {
        self.words = words
        self.new = new
    }
}

public enum EntrySort: Sendable {
    /// By first sighting, newest first.
    case newest
    /// By sighting count, highest first.
    case mostSeen
}
