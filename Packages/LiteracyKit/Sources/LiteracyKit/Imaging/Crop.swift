import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The small image kept with a saved word — the only part of a screenshot that is persisted.
public enum Crop {
    public enum Error: Swift.Error { case emptyRegion, encodingFailed }

    /// Pixels of context around the box (≈ 4 pt on a 3× screen).
    static let padding = 12
    static let maxLongSide = 600
    static let quality = 0.7

    /// Crops normalized top-left `box` from `image` with padding (clamped to the image),
    /// scales down to ≤ 600 px on the long side, and encodes JPEG.
    public static func jpeg(from image: CGImage, box: CGRect) throws -> Data {
        try encode(scaled(padded(image, box: box), maxLongSide: maxLongSide))
    }

    /// Normalized top-left `box` from `image` with padding (clamped to the image), at full
    /// resolution and not encoded.
    static func padded(_ image: CGImage, box: CGRect) throws -> CGImage {
        let region = paddedRegion(of: box, in: CGSize(width: image.width, height: image.height))
        guard !region.isNull, region.width >= 1, region.height >= 1,
              let cropped = image.cropping(to: region) else { throw Error.emptyRegion }
        return cropped
    }

    /// The pixel rect `padded` cuts: `box` (normalized, top-left) in `size` plus padding, clamped.
    static func paddedRegion(of box: CGRect, in size: CGSize) -> CGRect {
        Geometry.rect(box, in: size).integral
            .insetBy(dx: -CGFloat(padding), dy: -CGFloat(padding))
            .intersection(CGRect(origin: .zero, size: size))
    }

    /// `jpeg`, made smaller for a view that shows many at once (≤ `maxLongSide` px), or nil if
    /// it can't be decoded.
    public static func thumbnail(_ jpeg: Data, maxLongSide: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return try? encode(scaled(image, maxLongSide: maxLongSide))
    }

    /// Lossless PNG of `image`, for a word report's image (008-recognition-quality research R6): the backtest
    /// replays exactly what the recognizer saw.
    public static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Re-encodes any image data (e.g. a sighting's JPEG crop) as PNG, or nil if it can't be read.
    public static func png(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return png(image)
    }

    private static func encode(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Error.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Error.encodingFailed }
        return data as Data
    }

    private static func scaled(_ image: CGImage, maxLongSide: Int) throws -> CGImage {
        let longSide = max(image.width, image.height)
        guard longSide > maxLongSide else { return image }
        let scale = Double(maxLongSide) / Double(longSide)
        let width = Int((Double(image.width) * scale).rounded())
        let height = Int((Double(image.height) * scale).rounded())
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Error.encodingFailed }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let result = ctx.makeImage() else { throw Error.encodingFailed }
        return result
    }
}
