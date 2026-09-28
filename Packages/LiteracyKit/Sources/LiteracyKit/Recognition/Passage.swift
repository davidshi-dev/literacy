import CoreGraphics
import Foundation

/// A line of recognized text containing the learning language. Transient: lives only while a capture is shown.
public struct Passage: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let text: String
    /// Normalized 0…1, top-left origin.
    public let boundingBox: CGRect
    public var translation: String?

    public init(id: UUID = UUID(), text: String, boundingBox: CGRect, translation: String? = nil) {
        self.id = id
        self.text = text
        self.boundingBox = boundingBox
        self.translation = translation
    }
}

public protocol TextRecognizing: Sendable {
    /// Passages containing learnable text, top-to-bottom.
    func passages(in image: CGImage) async throws -> [Passage]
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
