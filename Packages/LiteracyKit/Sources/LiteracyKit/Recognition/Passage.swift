import CoreGraphics
import Foundation

/// A line of recognized text containing the learning language, or the joined lines of one paragraph. Transient: lives only while a capture is shown.
public struct Passage: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let text: String
    /// Normalized 0…1, top-left origin.
    public let boundingBox: CGRect
    public var translation: String?
    /// The recognizer's confidence in its reading.
    public let confidence: Float
    /// Box height ÷ the median height of every line on the screen (008-recognition-quality research R2).
    public let relativeHeight: Double
    /// Why the passage looks like a picture; nil = kept. Cleared when the owner taps its outline.
    public var rejection: PassageRejection?

    public var isKept: Bool { rejection == nil }

    public init(id: UUID = UUID(), text: String, boundingBox: CGRect, translation: String? = nil,
                confidence: Float = 1, relativeHeight: Double = 1, rejection: PassageRejection? = nil) {
        self.id = id
        self.text = text
        self.boundingBox = boundingBox
        self.translation = translation
        self.confidence = confidence
        self.relativeHeight = relativeHeight
        self.rejection = rejection
    }
}

/// Why a recognized passage isn't treated as text (008-recognition-quality). Raw values are telemetry reasons.
public enum PassageRejection: String, Codable, Sendable {
    /// Below the learning language's confidence threshold.
    case lowConfidence
    /// Short, oversized and isolated, like a glyph in a logo.
    case pictureLike
}

public protocol TextRecognizing: Sendable {
    /// Passages containing learnable text, top-to-bottom, including ones rejected as pictures
    /// (008-recognition-quality), which carry their `rejection`.
    func passages(in image: CGImage) async throws -> [Passage]

    /// The same, but with text in the status-bar strip left out before anything else looks at it, and how many passages
    /// that dropped (`ignoringStatusBar`: literacy's own screenshots only, `StatusBarStrip`). The default drops them
    /// after `passages(in:)`; a recognizer that groups lines overrides it to drop them first.
    func passages(in image: CGImage, ignoringStatusBar: Bool) async throws -> (passages: [Passage], dropped: Int)

    /// Reads each passage that might be misread again from a crop of its own box, at most 4 at a
    /// time, handing `each` a result per passage as it is known: at once for ones not read again,
    /// then each read as it finishes. Positions never change. Returns when all are done.
    func reread(_ passages: [Passage], in image: CGImage, each: (RereadResult) async -> Void) async
}

extension TextRecognizing {
    public func passages(in image: CGImage, ignoringStatusBar: Bool) async throws -> (passages: [Passage], dropped: Int) {
        let found = try await passages(in: image)
        guard ignoringStatusBar else { return (found, 0) }
        let (kept, dropped) = StatusBarStrip(imageSize: CGSize(width: image.width, height: image.height)).removing(from: found)
        return (kept, dropped)
    }

    public func reread(_ passages: [Passage], in image: CGImage, each: (RereadResult) async -> Void) async {}
}

enum Han {
    static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2EBEF: true
        default: false
        }
    }

    static func contains(_ text: some StringProtocol) -> Bool {
        text.unicodeScalars.contains(where: isHan)
    }

    static func isAllHan(_ text: some StringProtocol) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy(isHan)
    }
}
