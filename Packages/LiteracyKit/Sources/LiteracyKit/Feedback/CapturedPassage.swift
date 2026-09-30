import Foundation

/// One recognized passage as a report carries it (006-error-and-feature-reports FR-014): its text and translation, whether the
/// picture filter kept it, and for a kept passage its words with reading aid and definitions.
public struct CapturedPassage: Codable, Hashable, Sendable {
    public let text: String
    public let translation: String?
    /// `PassageRejection` raw value, nil when kept.
    public let rejection: String?
    /// Nil for a rejected passage or one whose words weren't ready when Report was tapped.
    public let words: [CapturedWord]?

    public init(text: String, translation: String?, rejection: String?, words: [CapturedWord]?) {
        self.text = text
        self.translation = translation
        self.rejection = rejection
        self.words = words
    }
}

public struct CapturedWord: Codable, Hashable, Sendable {
    public let text: String
    public let readings: [Reading]

    public init(text: String, readings: [Reading]) {
        self.text = text
        self.readings = readings
    }
}

/// The capture-derived part of a report (006-error-and-feature-reports FR-005): the passages and the original screenshot.
public struct ReportCapture: Sendable {
    public let passages: [CapturedPassage]
    public let original: ReportImage?

    public init(passages: [CapturedPassage], original: ReportImage?) {
        self.passages = passages
        self.original = original
    }
}
