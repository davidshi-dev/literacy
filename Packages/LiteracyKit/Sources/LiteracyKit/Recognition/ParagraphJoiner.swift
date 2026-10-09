import CoreGraphics
import Foundation

/// Joins the kept lines of one paragraph into one passage (008-recognition-quality FR-031–FR-034, research R11).
/// Pure: runs after the picture filter, on the recognizer's lines, so everything downstream sees paragraphs.
struct ParagraphJoiner: Sendable {
    /// Between two lines' text: empty for a language written without spaces (FR-032).
    let separator: String

    /// Starting values, in units of the smaller line height; tuned on the reference set (R11).
    static let heightRatio = 0.8...1.25
    static let edgeTolerance = 1.0
    static let gap = -0.2...0.6

    /// `passages` with each paragraph's lines replaced by one passage, in screen order. A rejected passage is never joined.
    func join(_ passages: [Passage]) -> [Passage] {
        let kept = passages.filter(\.isKept)
        // Each line's nearest follower; a follower with several predecessors keeps the nearest one.
        var next: [Int: Int] = [:]
        var previous: [Int: (index: Int, gap: Double)] = [:]
        for (a, upper) in kept.enumerated() {
            let candidates = kept.indices.compactMap { b -> (index: Int, gap: Double)? in
                Self.gap(from: upper.boundingBox, to: kept[b].boundingBox).map { (b, $0) }
            }
            guard let follower = candidates.min(by: { $0.gap < $1.gap }) else { continue }
            if let existing = previous[follower.index], existing.gap <= follower.gap { continue }
            if let existing = previous[follower.index] { next[existing.index] = nil }
            next[a] = follower.index
            previous[follower.index] = (a, follower.gap)
        }
        var joined: [Passage] = []
        for head in kept.indices where previous[head] == nil {
            var group = [kept[head]]
            var at = head
            while let following = next[at] { group.append(kept[following]); at = following }
            joined.append(merge(group))
        }
        return (joined + passages.filter { !$0.isKept })
            .sorted { ($0.boundingBox.minY, $0.boundingBox.minX) < ($1.boundingBox.minY, $1.boundingBox.minX) }
    }

    private func merge(_ group: [Passage]) -> Passage {
        guard group.count > 1 else { return group[0] }
        return Passage(id: group[0].id, text: group.map(\.text).joined(separator: separator),
                       boundingBox: group.dropFirst().reduce(group[0].boundingBox) { $0.union($1.boundingBox) },
                       confidence: group.map(\.confidence).min() ?? 1,
                       relativeHeight: group.map(\.relativeHeight).max() ?? 1)
    }

    /// The gap between `a`'s bottom and `b`'s top in line heights when `b` can follow `a`, else nil.
    private static func gap(from a: CGRect, to b: CGRect) -> Double? {
        guard a != b, b.midY > a.midY, a.height > 0, b.height > 0 else { return nil }
        let h = min(a.height, b.height)
        let ratio = b.height / a.height
        guard heightRatio.contains(ratio),
              min(a.maxX, b.maxX) > max(a.minX, b.minX),
              abs(a.minX - b.minX) <= edgeTolerance * h || abs(a.maxX - b.maxX) <= edgeTolerance * h else { return nil }
        let gap = (b.minY - a.maxY) / h
        return Self.gap.contains(gap) ? gap : nil
    }
}
