import CoreGraphics

/// What a capture reads: a picture to recognize, or text that is already text (shared from another app).
public enum CaptureSource: Sendable {
    case image(CGImage)
    case text(String)

    public var image: CGImage? {
        if case .image(let image) = self { image } else { nil }
    }
}
