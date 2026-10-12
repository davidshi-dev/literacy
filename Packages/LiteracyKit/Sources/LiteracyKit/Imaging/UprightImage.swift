import CoreGraphics
import Foundation
import ImageIO

/// Decodes image data the way the phone shows it: turned upright by its orientation tag, and reduced
/// so its long side is at most `maxLongSide` pixels (the share extension has ~120 MB, 002-viewing-capture research R4).
/// Every way an image enters the app goes through this, so a photo held sideways is read upright.
public enum UprightImage {
    public static let defaultLongSide = 3072

    /// With `fillingAspect` (width ÷ height) the image is also cropped around its centre to that shape: a photo
    /// shows what the camera preview showed, which filled a screen of that shape.
    public static func make(from data: Data, maxLongSide: Int = defaultLongSide, fillingAspect: CGFloat? = nil) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // Decoded here, not at first draw: the caller decodes off the main actor.
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxLongSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        guard let fillingAspect, fillingAspect > 0 else { return image }
        return image.cropping(to: centredRect(width: image.width, height: image.height, aspect: fillingAspect)) ?? image
    }

    private static func centredRect(width: Int, height: Int, aspect: CGFloat) -> CGRect {
        let (w, h) = (CGFloat(width), CGFloat(height))
        let size = w / h > aspect ? CGSize(width: (h * aspect).rounded(), height: h)
                                  : CGSize(width: w, height: (w / aspect).rounded())
        return CGRect(x: ((w - size.width) / 2).rounded(), y: ((h - size.height) / 2).rounded(),
                      width: size.width, height: size.height)
    }
}
