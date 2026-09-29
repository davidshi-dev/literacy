import CoreGraphics
import Foundation

/// The passages after a re-read, and how many were re-read and changed (for telemetry, FR-027).
public struct RereadOutcome: Sendable, Equatable {
    public let passages: [Passage]
    public let attempted: Int
    public let changed: Int
}

/// Decides which passages to read again from a crop of their own box and whether the new reading
/// replaces the first (008-recognition-quality FR-023–FR-025, research R10). Pure: the crop and the read itself
/// are the recognizer's.
struct PassageReread: Sendable {
    struct Reading: Sendable, Equatable {
        let text: String
        let confidence: Float
    }

    /// A line read from a crop, its box normalized top-left within the crop.
    struct Line: Sendable {
        let text: String
        let box: CGRect
        let confidence: Float
    }

    let language: any LearningLanguage
    /// Confidence at which a first reading is trusted and never re-read.
    let trustedConfidence: Float = 1

    /// One reading from a crop's lines: those centred inside `region` (the passage's own box within
    /// the crop; the padding holds neighbours), joined top to bottom, left to right, at the lowest
    /// of their confidences. Nil when no line is inside.
    static func reading(from lines: [Line], inside region: CGRect) -> Reading? {
        let own = lines
            .filter { region.contains(CGPoint(x: $0.box.midX, y: $0.box.midY)) }
            .sorted { ($0.box.minY, $0.box.minX) < ($1.box.minY, $1.box.minX) }
        guard let lowest = own.map(\.confidence).min() else { return nil }
        return Reading(text: own.map(\.text).joined(separator: " "), confidence: lowest)
    }

    private static func length(_ text: String) -> Int { text.count { !$0.isWhitespace } }

    /// FR-023: kept, learnable and not fully confident.
    func wantsReread(_ passage: Passage) -> Bool {
        passage.isKept && passage.confidence < trustedConfidence && language.containsLearnableText(passage.text)
    }

    /// FR-024, FR-025: the passage with the re-read's text and confidence when it has learnable text,
    /// is at least as confident and no longer (a longer one took in a neighbour); otherwise
    /// unchanged. Position, size and order never change.
    func choose(_ passage: Passage, reading: Reading?) -> Passage {
        guard let reading, reading.confidence >= passage.confidence,
              language.containsLearnableText(reading.text),
              Self.length(reading.text) <= Self.length(passage.text) else { return passage }
        return Passage(id: passage.id, text: reading.text, boundingBox: passage.boundingBox,
                       translation: passage.translation, confidence: reading.confidence,
                       relativeHeight: passage.relativeHeight, rejection: passage.rejection)
    }

    /// Reads every passage `wantsReread` at once with `read`. A read that throws keeps its first text.
    func apply(to passages: [Passage],
               read: @escaping @Sendable (Passage) async throws -> Reading?) async -> RereadOutcome {
        let wanted = passages.filter(wantsReread)
        let readings = await withTaskGroup(of: (Passage.ID, Reading?).self) { group in
            for passage in wanted {
                group.addTask { (passage.id, try? await read(passage)) }
            }
            var result: [Passage.ID: Reading] = [:]
            for await (id, reading) in group { result[id] = reading }
            return result
        }
        let result = passages.map { passage in readings[passage.id].map { choose(passage, reading: $0) } ?? passage }
        return RereadOutcome(passages: result, attempted: wanted.count,
                       changed: zip(passages, result).count { $0.text != $1.text })
    }
}
