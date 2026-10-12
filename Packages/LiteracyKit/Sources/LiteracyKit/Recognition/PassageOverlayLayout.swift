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

    /// How many lines a translation may use in a box `height` points tall: as many as fit at `fontSize`,
    /// and at least two, so a longer passage still ends in "…" (001-screenshot-translate-and-capture FR-008).
    public static func lineLimit(forHeight height: CGFloat, fontSize: CGFloat) -> Int {
        guard fontSize > 0 else { return 2 }
        return max(2, Int(height / (fontSize * 1.25)))
    }

    /// Items in reading order: top to bottom, and left to right within a row (FR-058). An item belongs to
    /// a row when its vertical centre lies within the row's first item.
    /// Taking the box rather than a `Passage` lets the overlay order its per-passage models without reading them.
    public static func readingOrder<T>(_ items: [T], box: (T) -> CGRect) -> [T] {
        var rows: [[T]] = []
        var anchor = CGRect.null
        for item in items.sorted(by: { (box($0).minY, box($0).minX) < (box($1).minY, box($1).minX) }) {
            if !rows.isEmpty, box(item).midY >= anchor.minY, box(item).midY <= anchor.maxY {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
                anchor = box(item)
            }
        }
        return rows.flatMap { $0.sorted { box($0).minX < box($1).minX } }
    }
}
