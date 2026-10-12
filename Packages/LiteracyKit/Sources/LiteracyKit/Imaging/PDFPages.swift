import CoreGraphics
import Foundation

/// A PDF read page by page as images (002-viewing-capture FR-016). Pages render on demand, on white, so a
/// long document never sits in memory whole.
public struct PDFPages: @unchecked Sendable {
    private let document: CGPDFDocument
    public let count: Int

    public init?(data: Data) {
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              document.numberOfPages > 0 else { return nil }
        self.document = document
        count = document.numberOfPages
    }

    /// Page `index` (from 0) at its size in points, reduced if its long side is over `maxLongSide` pixels.
    public func image(at index: Int, maxLongSide: Int = UprightImage.defaultLongSide) -> CGImage? {
        guard index >= 0, index < count, let page = document.page(at: index + 1) else { return nil }
        let box = page.getBoxRect(.cropBox)
        let rotated = page.rotationAngle % 180 != 0
        let size = CGSize(width: rotated ? box.height : box.width, height: rotated ? box.width : box.height)
        let scale = min(1, CGFloat(maxLongSide) / max(size.width, size.height))
        let (width, height) = (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(x: 0, y: 0, width: width, height: height),
                                                     rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        return context.makeImage()
    }
}
