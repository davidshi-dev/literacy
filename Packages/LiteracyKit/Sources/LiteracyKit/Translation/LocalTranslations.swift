import Foundation

/// The engine plus translations that need no engine: a translation already stored in the list
/// (FR-041) and a dictionary gloss for a single word (FR-042). Only the engine calls are
/// forwarded; `CapturePipeline` asks `localTranslations` first and sends the engine the rest.
public struct LocalTranslations: PassageTranslating {
    private let engine: PassageTranslating
    private let stored: @Sendable ([String]) async -> [String: String]
    private let gloss: @Sendable (String) -> String?

    /// - Parameters:
    ///   - stored: stored translations by passage text, from the current list.
    ///   - gloss: `LearningLanguage.gloss(for:native:)` for the current pair.
    public init(engine: PassageTranslating,
                stored: @escaping @Sendable ([String]) async -> [String: String],
                gloss: @escaping @Sendable (String) -> String?) {
        self.engine = engine
        self.stored = stored
        self.gloss = gloss
    }

    public func localTranslations(for passages: [Passage]) async -> [UUID: String] {
        let known = await stored(passages.map(\.text))
        return Dictionary(passages.compactMap { passage in
            (known[passage.text] ?? gloss(passage.text)).map { (passage.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    public func availability() async -> TranslationAvailability { await engine.availability() }
    public func warmUp() async { await engine.warmUp() }
    public func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        engine.translations(for: passages)
    }
}
