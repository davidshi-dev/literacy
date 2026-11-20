import Foundation

public enum TranslationAvailability: String, Sendable, Equatable {
    /// Language pack on device; translation works offline.
    case installed
    /// Supported but not downloaded; the app must prompt a download.
    case downloadable
    case unsupported
}

/// Thrown by `PassageTranslating.translations(for:)` when the language pack is not
/// on the phone. The availability check alone is not reliable: on device it sometimes reports an
/// installed pack as downloadable. So the pipeline tries translating and relies on this error.
public struct TranslationNotInstalled: Error, Equatable {
    public init() {}
}

/// The result of test-translating with a language pack (`AppleTranslator.checkPack`).
public enum PackCheck: Equatable, Sendable {
    /// Translated the sample: the pack is installed and working.
    case working(sample: String, translation: String)
    case missing
    case unsupported
    /// Reported installed, but the test translation failed.
    case broken(String)
}

public protocol PassageTranslating: Sendable {
    func availability() async -> TranslationAvailability
    /// The native-language translation of each passage, yielded as soon as each is ready, in the passages' order.
    /// On device each line costs about 300 ms, so streaming lets the first lines show early.
    /// Throws `TranslationNotInstalled` if the language pack is missing.
    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error>
    /// Loads the model ahead of use (about 1 s on the first call after launch). Does nothing if unavailable.
    func warmUp() async
    /// Translations found without the engine, by passage id. The pipeline shows these at once
    /// and sends the engine only the other passages.
    func localTranslations(for passages: [Passage]) async -> [UUID: String]
}

extension PassageTranslating {
    public func localTranslations(for passages: [Passage]) async -> [UUID: String] { [:] }
}
