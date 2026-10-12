import CoreGraphics
import Foundation
import ImageIO

/// Decodes image data the way the phone shows it: turned upright by its orientation tag, and reduced
/// so its long side is at most `maxLongSide` pixels (the share extension has ~120 MB, 002-viewing-capture research R4).
/// Every way an image enters the app goes through this, so a photo held sideways is read upright (FR-005).
public enum UprightImage {
    public static let defaultLongSide = 3072

    public static func make(from data: Data, maxLongSide: Int = defaultLongSide) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxLongSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return image
    }
}
