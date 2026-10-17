import CoreGraphics
import Foundation

/// Decides which recognized passages are glyphs in pictures rather than text. Vision's confidence is coarse (008-recognition-quality research R1), so isolation does most of the work
/// (R2, R13): a single-character passage with no similar-sized line near it, whatever its size or position, is
/// picture-like (a misread clock or battery) unless the reading is fully confident. A two-character passage must
/// also be much larger than the screen's median line (a logo), so small isolated labels are kept.
public struct PictureFilter: Sendable {
    let minimumConfidence: Float
    let maxCharacters = 2
    /// Relative height at which an isolated two-character passage counts as a logo.
    let logoRelativeHeight = 2.5
    /// Confidence at which a passage is kept whatever its size.
    let trustedConfidence: Float = 1

    public init(minimumConfidence: Float) {
        self.minimumConfidence = minimumConfidence
    }

    /// `lines`: the box of every recognized line on the screen, any language, normalized with a
    /// top-left origin like `Passage.boundingBox`. Returns the passages in the same order, each
    /// with its relative height and, if rejected, why.
    public func apply(to passages: [Passage], lines: [CGRect]) -> [Passage] {
        let median = Self.median(lines.map { Double($0.height) }) ?? 0
        return passages.map { passage in
            let box = passage.boundingBox
            let relativeHeight = median > 0 ? Double(box.height) / median : 1
            var rejection: PassageRejection?
            if passage.confidence < minimumConfidence {
                rejection = .lowConfidence
            } else if passage.confidence < trustedConfidence,
                      Self.isShortAndBigEnough(passage.text, relativeHeight: relativeHeight,
                                               maxCharacters: maxCharacters, logoRelativeHeight: logoRelativeHeight),
                      !lines.contains(where: { $0 != box && Self.isNeighbour($0, of: box) }) {
                rejection = .pictureLike
            }
            return Passage(id: passage.id, text: passage.text, boundingBox: box, translation: passage.translation,
                           confidence: passage.confidence, relativeHeight: relativeHeight, rejection: rejection)
        }
    }

    private static func isShortAndBigEnough(_ text: String, relativeHeight: Double, maxCharacters: Int,
                                            logoRelativeHeight: Double) -> Bool {
        let count = text.filter { !$0.isWhitespace }.count
        return count <= 1 || (count <= maxCharacters && relativeHeight >= logoRelativeHeight)
    }

    /// A line of similar height (0.5–2×) within one of `box`'s heights, in any direction.
    static func isNeighbour(_ line: CGRect, of box: CGRect) -> Bool {
        let ratio = line.height / box.height
        guard ratio >= 0.5, ratio <= 2 else { return false }
        let dx = max(0, max(line.minX - box.maxX, box.minX - line.maxX))
        let dy = max(0, max(line.minY - box.maxY, box.minY - line.maxY))
        return max(dx, dy) <= box.height
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}
