import CoreGraphics
import Foundation

/// An image a report carries. It is kept as it was at the tap and encoded as PNG only when the report is saved, off the main actor.
public enum ReportImage: Sendable {
    /// Pixels kept as they were: a capture's screenshot or a snapshot of the screen.
    case pixels(CGImage)
    /// Already-encoded image data, e.g. a sighting's JPEG crop.
    case encoded(Data)

    /// Lossless PNG, encoded on a detached task. Nil if it cannot be encoded.
    public func png() async -> Data? {
        let image = self
        return await Task.detached(priority: .userInitiated) { image.encodePNG() }.value
    }

    func encodePNG() -> Data? {
        switch self {
        case .pixels(let image): Crop.png(image)
        case .encoded(let data): Crop.png(data)
        }
    }
}
