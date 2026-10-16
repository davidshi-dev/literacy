import CoreGraphics
import Foundation

/// The simulator's stand-in for the second read (`-uitest-reread changes`, docs/testing.md): recognizes
/// like `base`, then "re-reads" the first kept passage that has learnable text as its text reversed, so a flow
/// can watch a passage change in place. The choice goes through the same `PassageReread` rules as the real
/// re-read; the other passages are reported as not read.
public struct ChangingRereadRecognizer: TextRecognizing {
    private let base: any TextRecognizing
    private let language: any LearningLanguage

    public init(base: any TextRecognizing, language: any LearningLanguage) {
        self.base = base
        self.language = language
    }

    public func passages(in image: CGImage) async throws -> [Passage] {
        try await base.passages(in: image)
    }

    public func passages(in image: CGImage, ignoringStatusBar: Bool) async throws -> (passages: [Passage], dropped: Int) {
        try await base.passages(in: image, ignoringStatusBar: ignoringStatusBar)
    }

    public func reread(_ passages: [Passage], in image: CGImage, each: (RereadResult) async -> Void) async {
        let reread = PassageReread(language: language)
        var changed = false
        for passage in passages {
            if !changed, passage.isKept, language.containsLearnableText(passage.text) {
                changed = true
                let reading = PassageReread.Reading(text: String(passage.text.reversed()), confidence: 1)
                await each(reread.result(for: passage, reading: reading))
            } else {
                await each(RereadResult(id: passage.id, record: .notAttempted(
                    reason: reread.skipReason(passage) ?? "standIn", confidence: passage.confidence,
                    characters: passage.text.count { !$0.isWhitespace }), changed: nil))
            }
        }
    }
}
