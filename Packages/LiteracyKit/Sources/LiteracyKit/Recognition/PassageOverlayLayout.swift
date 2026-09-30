import CoreGraphics

/// Pure layout rules for the passages drawn over a capture (001-screenshot-translate-and-capture FR-057, FR-058).
public enum PassageOverlayLayout {
    /// Translated text never shrinks below this many points (FR-057).
    public static let minimumFontSize: CGFloat = 11

    /// The `minimumScaleFactor` that keeps text of `fontSize` points at or above `minimumFontSize`.
    /// `fontSize` is the size after the phone's text-size setting, so a larger setting allows less shrinking.
    public static func minimumScale(forFontSize fontSize: CGFloat) -> CGFloat {
        guard fontSize > 0 else { return 1 }
        return min(1, minimumFontSize / fontSize)
    }

    /// Passages in reading order: top to bottom, and left to right within a row (FR-058). A passage belongs to
    /// a row when its vertical centre lies within the row's first passage.
    public static func readingOrder(_ passages: [Passage]) -> [Passage] {
        var rows: [[Passage]] = []
        var anchor = CGRect.null
        for passage in passages.sorted(by: { ($0.boundingBox.minY, $0.boundingBox.minX) < ($1.boundingBox.minY, $1.boundingBox.minX) }) {
            if !rows.isEmpty, passage.boundingBox.midY >= anchor.minY, passage.boundingBox.midY <= anchor.maxY {
                rows[rows.count - 1].append(passage)
            } else {
                rows.append([passage])
                anchor = passage.boundingBox
            }
        }
        return rows.flatMap { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
    }
}
