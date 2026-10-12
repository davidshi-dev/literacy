import CoreGraphics
import Foundation

/// What the re-read did with one passage (008-recognition-quality FR-025, 007-telemetry-logging FR-025): the numbers for
/// telemetry, and the passage with its new text when it took the re-read.
public struct RereadResult: Sendable, Equatable {
    public let id: Passage.ID
    public let record: RereadRecord
    /// The passage as it now reads; nil unless its text changed.
    public let changed: Passage?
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
    /// of their confidences, with `separator` between them (the language's `lineSeparator`, as the first read
    /// joined them). Nil when no line is inside.
    static func reading(from lines: [Line], inside region: CGRect, separator: String = " ") -> Reading? {
        let own = lines
            .filter { region.contains(CGPoint(x: $0.box.midX, y: $0.box.midY)) }
            .sorted { ($0.box.minY, $0.box.minX) < ($1.box.minY, $1.box.minX) }
        guard let lowest = own.map(\.confidence).min() else { return nil }
        return Reading(text: own.map(\.text).joined(separator: separator), confidence: lowest)
    }

    private static func length(_ text: String) -> Int { text.count { !$0.isWhitespace } }

    /// FR-023: why a passage is not read again (kept, learnable and not fully confident are read),
    /// as the `RereadRecord` reason; nil when it is.
    func skipReason(_ passage: Passage) -> String? {
        if !passage.isKept { return "rejected" }
        if !language.containsLearnableText(passage.text) { return "noLearnableText" }
        if passage.confidence >= trustedConfidence { return "confident" }
        return nil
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

    /// What the re-read did with `passage`, given the `reading` of its crop (nil: nothing read).
    func result(for passage: Passage, reading: Reading?) -> RereadResult {
        let chosen = choose(passage, reading: reading)
        let outcome: RereadRecord.Outcome = chosen.text != passage.text ? .changed
            : reading == nil || reading?.text == passage.text ? .unchanged : .keptFirst
        let record = RereadRecord(outcome: outcome, reason: nil, confidenceBefore: passage.confidence,
                                  charactersBefore: Self.length(passage.text),
                                  confidenceAfter: reading?.confidence,
                                  charactersAfter: reading.map { Self.length($0.text) })
        return RereadResult(id: passage.id, record: record, changed: outcome == .changed ? chosen : nil)
    }

    /// Hands `each` a result for every passage: at once for those not read again, then one per read as
    /// it finishes, with at most `limit` reads running at a time (FR-027). A read that throws keeps
    /// its first text.
    func run(_ passages: [Passage], limit: Int = 4,
             read: @escaping @Sendable (Passage) async throws -> Reading?,
             each: (RereadResult) async -> Void) async {
        var wanted: [Passage] = []
        for passage in passages {
            if let reason = skipReason(passage) {
                await each(RereadResult(id: passage.id, record: .notAttempted(
                    reason: reason, confidence: passage.confidence, characters: Self.length(passage.text)), changed: nil))
            } else {
                wanted.append(passage)
            }
        }
        let reread = self
        await BoundedConcurrency.run(wanted, limit: limit, { passage in
            reread.result(for: passage, reading: try? await read(passage))
        }, each: each)
    }
}
