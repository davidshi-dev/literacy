import CoreGraphics

/// The band along the top of a portrait screenshot where the system draws the clock, battery and banners such as "Back Tap detected".
/// Passages there are dropped before anything else sees them (008-recognition-quality Story 1, research R12).
struct StatusBarStrip: Sendable {
    /// Share of the screenshot's height. iPhone 17 Pro (62 of 874 pt) and Pro Max (62 of 956 pt) have status bars of 6.5–7.1%; older iPhones 5–6%.
    static let heightFraction = 0.07

    let imageSize: CGSize

    init(imageSize: CGSize) { self.imageSize = imageSize }

    /// Landscape (and square) screenshots have no status bar on iPhone, so nothing is dropped.
    var height: Double { imageSize.height > imageSize.width ? Self.heightFraction : 0 }

    /// A passage is in the strip when its centre is; one that straddles the edge goes the way most of it lies.
    func contains(_ box: CGRect) -> Bool { box.midY < height }

    /// `passages` without those in the strip, and how many were dropped.
    func removing(from passages: [Passage]) -> (kept: [Passage], dropped: Int) {
        let kept = passages.filter { !contains($0.boundingBox) }
        return (kept, passages.count - kept.count)
    }
}
