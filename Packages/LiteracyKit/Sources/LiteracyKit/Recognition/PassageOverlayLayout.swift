import CoreGraphics

/// Pure layout rules for the passages drawn over a capture.
public enum PassageOverlayLayout {
    /// Translated text never shrinks below this many points.
    public static let minimumFontSize: CGFloat = 11

    /// Where boxes may grow: the picture (`content`) cut at the bottom of what the reader sees, which is the
    /// `visibleHeight` of the scroll view (its safe areas already taken off) less `reservedBottom` for anything that
    /// overlays it. A picture shorter than that keeps its own bottom. Never less than 0 high.
    public static func growthBounds(content: CGSize, visibleHeight: CGFloat, reservedBottom: CGFloat) -> CGRect {
        CGRect(x: 0, y: 0, width: content.width,
               height: max(0, min(content.height, visibleHeight - reservedBottom)))
    }

    /// The room kept at the bottom for the summary chip: the largest height measured so far, never lowered when the chip
    /// hides, so boxes laid out with it do not change size as the chip comes and goes.
    public static func reserve(_ current: CGFloat, measured: CGFloat) -> CGFloat { max(current, measured) }

    /// How far each box may grow downward: up to the next box below that overlaps it horizontally, or the
    /// bottom of `bounds`, never less than 0. Depends on the boxes only, so work it out once per layout.
    public static func rooms(for boxes: [CGRect], in bounds: CGRect) -> [CGFloat] {
        boxes.enumerated().map { i, box in
            var limit = bounds.maxY
            for (j, other) in boxes.enumerated() where j != i && other.maxY > box.maxY
                && other.minX < box.maxX && other.maxX > box.minX {
                limit = min(limit, other.minY)
            }
            return max(0, limit - box.maxY)
        }
    }

    /// What one translation gets: the box's height and the text's size.
    public struct Fit: Equatable, Sendable {
        public let height: CGFloat
        public let fontSize: CGFloat
        /// The text still does not fit at the floor size, so it ends in "…".
        public let truncated: Bool
    }

    /// Grow the box into its `room` first, then shrink the text down to `minimumFontSize`, and only then
    /// truncate. `textHeight` measures the translation at a size (about six calls at most, one when it fits).
    /// A `fontSize` already under the floor is never scaled up.
    public static func fit(boxHeight: CGFloat, room: CGFloat, fontSize: CGFloat,
                           textHeight: (CGFloat) -> CGFloat) -> Fit {
        let natural = textHeight(fontSize)
        if natural <= boxHeight { return Fit(height: boxHeight, fontSize: fontSize, truncated: false) }
        let grown = boxHeight + max(0, room)
        if natural <= grown { return Fit(height: natural, fontSize: fontSize, truncated: false) }
        let floor = min(fontSize, minimumFontSize)
        if textHeight(floor) > grown { return Fit(height: grown, fontSize: floor, truncated: true) }
        var low = floor, high = fontSize   // low fits, high does not
        for _ in 0..<5 {
            let mid = (low + high) / 2
            if textHeight(mid) <= grown { low = mid } else { high = mid }
        }
        return Fit(height: grown, fontSize: low, truncated: false)
    }

    /// The width to measure a translation at in a box `boxWidth` wide: the box less its padding and a 4% safety margin,
    /// because SwiftUI wraps with its own metrics and may break a line earlier than UIKit does at the edge.
    public static func measuringWidth(forBoxWidth boxWidth: CGFloat) -> CGFloat {
        max(1, boxWidth * 0.96 - 4)
    }

    /// The lines a translation may use in a box `height` points tall, given the font's `lineHeight`: as many as fit,
    /// never more, and at least one, so a translation cut short always ends in "…" and no half line shows.
    /// A tiny tolerance keeps a box measured to exactly n lines at n.
    public static func lineLimit(forHeight height: CGFloat, lineHeight: CGFloat) -> Int {
        guard lineHeight > 0 else { return 1 }
        return max(1, Int((height / lineHeight + 0.01).rounded(.down)))
    }

    /// Items in reading order: top to bottom, and left to right within a row. An item belongs to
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
