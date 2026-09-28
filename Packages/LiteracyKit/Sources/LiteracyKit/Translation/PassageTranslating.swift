import Foundation

public enum TranslationAvailability: Sendable, Equatable {
    /// Language pack on device; translation works offline.
    case installed
    /// Supported but not downloaded; the app must prompt a download.
    case downloadable
    case unsupported
}

public protocol PassageTranslating: Sendable {
    func availability() async -> TranslationAvailability
    /// The native-language translation of each passage, yielded as soon as each is ready, in the passages' order.
    /// On device each line costs ~300 ms, so streaming lets the first lines show early.
    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error>
    /// Loads the model ahead of use (~1 s on first call after launch). No-op if unavailable.
    func warmUp() async
}
