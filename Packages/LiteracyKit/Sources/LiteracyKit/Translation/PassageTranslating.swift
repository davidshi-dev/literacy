public enum TranslationAvailability: Sendable, Equatable {
    /// Language pack on device; translation works offline.
    case installed
    /// Supported but not downloaded; the app must prompt a download.
    case downloadable
    case unsupported
}

public protocol PassageTranslating: Sendable {
    func availability() async -> TranslationAvailability
    /// Returns the passages with `translation` filled where the engine produced one.
    func translate(_ passages: [Passage]) async throws -> [Passage]
}
