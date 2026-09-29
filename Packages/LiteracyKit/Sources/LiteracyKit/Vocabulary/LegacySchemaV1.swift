import Foundation
import SwiftData

/// Feature 001's store, frozen. Opened only to import it into `SchemaV2` (collection research R3).
/// Never edit these models: they must match files already on the owner's phone.
public enum LegacySchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] { [VocabEntry.self, VocabSource.self] }

    @Model
    public final class VocabEntry {
        @Attribute(.unique) public var simplified: String
        public var readings: [Reading]
        public var createdAt: Date
        public var tierRaw: Int
        public var learningStatusRaw: String
        @Relationship(deleteRule: .cascade, inverse: \VocabSource.entry)
        public var sources: [VocabSource] = []

        public init(simplified: String, readings: [Reading], createdAt: Date, tierRaw: Int = 0,
                    learningStatusRaw: String = "new") {
            self.simplified = simplified
            self.readings = readings
            self.createdAt = createdAt
            self.tierRaw = tierRaw
            self.learningStatusRaw = learningStatusRaw
        }
    }

    @Model
    public final class VocabSource {
        public var sentence: String
        @Attribute(.externalStorage) public var cropJPEG: Data
        public var originRaw: String
        public var capturedAt: Date
        public var entry: VocabEntry?

        public init(sentence: String, cropJPEG: Data, originRaw: String = "screenshot", capturedAt: Date) {
            self.sentence = sentence
            self.cropJPEG = cropJPEG
            self.originRaw = originRaw
            self.capturedAt = capturedAt
        }
    }
}
