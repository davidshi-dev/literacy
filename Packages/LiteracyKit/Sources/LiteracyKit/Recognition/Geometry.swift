import CoreGraphics

public enum Geometry {
    /// Vision boxes are normalized with a bottom-left origin; the app works top-left.
    public static func topLeft(fromVision box: CGRect) -> CGRect {
        CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
    }

    /// Normalized (0…1, top-left) box → rect in a space of `size`.
    public static func rect(_ normalized: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: normalized.minX * size.width, y: normalized.minY * size.height,
               width: normalized.width * size.width, height: normalized.height * size.height)
    }
}
