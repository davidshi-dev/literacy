import CoreGraphics
import CoreText
import Foundation

/// Renders black text lines on white at given top-left points, for recognition tests.
enum TextImage {
    static func render(_ lines: [(String, CGPoint)], size: CGSize = CGSize(width: 1000, height: 1400),
                       fontSize: CGFloat = 48) -> CGImage {
        let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                            bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(origin: .zero, size: size))
        let font = CTFontCreateWithName("PingFang SC" as CFString, fontSize, nil)
        for (text, topLeft) in lines {
            let attributed = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
            ])
            let line = CTLineCreateWithAttributedString(attributed)
            // CoreGraphics origin is bottom-left; place the baseline one font-size below topLeft.
            ctx.textPosition = CGPoint(x: topLeft.x, y: size.height - topLeft.y - fontSize)
            CTLineDraw(line, ctx)
        }
        return ctx.makeImage()!
    }
}
