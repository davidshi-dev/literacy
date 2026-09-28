import Foundation
import SwiftData

public enum PriorityTier: Int, Codable, CaseIterable, Sendable {
    case now, later, rarely
}

/// Owned by the learning phase; this feature only ever writes `.new`.
public enum LearningStatus: String, Codable, Sendable {
    case new
}

public enum CaptureOrigin: String, Codable, Sendable {
    case screenshot, keyboard
}

/// One word in the "To Learn" dictionary. Never deleted in feature 001.
@Model
public final class VocabEntry {
    @Attribute(.unique) public private(set) var simplified: String
    public private(set) var readings: [Reading]
    public private(set) var createdAt: Date
    private(set) var tierRaw: Int
    private var learningStatusRaw: String
    @Relationship(deleteRule: .cascade, inverse: \VocabSource.entry)
    public private(set) var sources: [VocabSource] = []

    public var tier: PriorityTier {
        get { PriorityTier(rawValue: tierRaw) ?? .now }
        set { tierRaw = newValue.rawValue }
    }

    public var learningStatus: LearningStatus {
        LearningStatus(rawValue: learningStatusRaw) ?? .new
    }

    init(simplified: String, readings: [Reading], createdAt: Date) {
        self.simplified = simplified
        self.readings = readings
        self.createdAt = createdAt
        self.tierRaw = PriorityTier.now.rawValue
        self.learningStatusRaw = LearningStatus.new.rawValue
    }
}

/// One occasion a word was saved: the sentence and a small crop of where it appeared.
@Model
public final class VocabSource {
    public private(set) var sentence: String
    @Attribute(.externalStorage) public private(set) var cropJPEG: Data
    private var originRaw: String
    public private(set) var capturedAt: Date
    public var entry: VocabEntry?

    public var origin: CaptureOrigin { CaptureOrigin(rawValue: originRaw) ?? .screenshot }

    init(sentence: String, cropJPEG: Data, origin: CaptureOrigin, capturedAt: Date) {
        self.sentence = sentence
        self.cropJPEG = cropJPEG
        self.originRaw = origin.rawValue
        self.capturedAt = capturedAt
    }
}

public struct NewSource: Sendable {
    public let sentence: String
    public let cropJPEG: Data
    public let origin: CaptureOrigin
    public let capturedAt: Date

    public init(sentence: String, cropJPEG: Data, origin: CaptureOrigin, capturedAt: Date = .now) {
        self.sentence = sentence
        self.cropJPEG = cropJPEG
        self.origin = origin
        self.capturedAt = capturedAt
    }
}
