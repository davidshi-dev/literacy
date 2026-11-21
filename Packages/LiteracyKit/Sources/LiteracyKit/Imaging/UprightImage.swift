import CoreGraphics
import Foundation
import ImageIO

/// Decodes image data as the phone shows it: upright by its orientation tag, with the long side at most
/// `maxLongSide` pixels (the share extension has about 120 MB, 002 research R4).
/// Every image that enters the app goes through this, so a sideways photo is read upright.
public enum UprightImage {
    public static let defaultLongSide = 3072

    /// With `fillingAspect` (width ÷ height) the image is also cropped around its centre to that shape.
    /// A photo then shows what the camera preview showed, which filled a screen of that shape.
    public static func make(from data: Data, maxLongSide: Int = defaultLongSide, fillingAspect: CGFloat? = nil) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // Decoded here, not at first draw, because the caller decodes off the main actor.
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
