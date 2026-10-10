import Foundation

/// The engine plus translations that need no engine: a translation already stored in the list
/// (FR-041) and a dictionary gloss for a single word (FR-042). Only the engine calls are
/// forwarded; `CapturePipeline` asks `localTranslations` first and sends the engine the rest.
public struct LocalTranslations: PassageTranslating {
    private let engine: PassageTranslating
    private let stored: @Sendable ([String]) async -> [String: String]
    private let gloss: @Sendable (String) -> String?
    private let sentences: @Sendable (String) -> [String]

    /// - Parameters:
    ///   - stored: stored translations by passage text, from the current list.
    ///   - gloss: `LearningLanguage.gloss(for:native:)` for the current pair.
    ///   - sentences: `LearningLanguage.sentences(in:)`: a paragraph whose sentences are all stored is
    ///     translated by joining them (008-recognition-quality FR-035).
    public init(engine: PassageTranslating,
                stored: @escaping @Sendable ([String]) async -> [String: String],
                gloss: @escaping @Sendable (String) -> String?,
                sentences: @escaping @Sendable (String) -> [String] = { [$0] }) {
        self.engine = engine
        self.stored = stored
        self.gloss = gloss
        self.sentences = sentences
    }

    public func localTranslations(for passages: [Passage]) async -> [UUID: String] {
        let parts = passages.map { sentences($0.text) }
        // One query for the passages and the sentences of the paragraphs among them.
        let known = await stored(passages.map(\.text) + parts.filter { $0.count > 1 }.flatMap { $0 })
        return Dictionary(zip(passages, parts).compactMap { passage, parts in
            let whole = known[passage.text] ?? gloss(passage.text)
            let joined = parts.count > 1 && parts.allSatisfy { known[$0] != nil }
                ? parts.compactMap { known[$0] }.joined(separator: " ") : nil
            return (whole ?? joined).map { (passage.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    public func availability() async -> TranslationAvailability { await engine.availability() }
    public func warmUp() async { await engine.warmUp() }
    public func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        engine.translations(for: passages)
    }
}
