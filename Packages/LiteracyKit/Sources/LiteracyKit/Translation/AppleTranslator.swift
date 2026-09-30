import Foundation
import Translation

/// One direction between two languages with Apple's on-device Translation framework: learning →
/// native for captures, native → learning for the keyboard.
/// Holds one session, made on first use and shared by `warmUp`, `translations` and `checkPack`,
/// so the model `warmUp` loads is the one a capture translates with (FR-043).
/// `@unchecked Sendable`: `TranslationSession` isn't Sendable; the lock guards the only mutable state.
public final class AppleTranslator: PassageTranslating, TextTranslating, @unchecked Sendable {
    let source: Locale.Language
    let target: Locale.Language
    /// Translated by `warmUp()`; in the source language.
    let sampleText: String
    private let lock = NSLock()
    private var cached: TranslationSession?

    private var session: TranslationSession {
        lock.withLock {
            if cached == nil { cached = TranslationSession(installedSource: source, target: target) }
            return cached!
        }
    }

    /// A pack downloaded after the session was made isn't seen by it: start a new one next time.
    private func dropSession() {
        lock.withLock { cached = nil }
    }

    public init(source: Locale.Language, target: Locale.Language, sampleText: String) {
        self.source = source
        self.target = target
        self.sampleText = sampleText
    }

    public func availability() async -> TranslationAvailability {
        Self.availability(from: await LanguageAvailability().status(from: source, to: target))
    }

    /// Whether the language pack actually works, proved by translating the sample text rather
    /// than trusting the availability check, which on device sometimes reports an installed pack
    /// as downloadable.
    public func checkPack() async -> PackCheck {
        let reported = await availability()
        guard reported != .unsupported else { return .unsupported }
        do {
            let response = try await session.translate(sampleText)
            return .working(sample: sampleText, translation: response.targetText)
        } catch where TranslationError.notInstalled ~= error {
            dropSession()
            return .missing
        } catch {
            // A pack that isn't there can fail in other ways; one that is there shouldn't.
            return reported == .installed ? .broken(error.localizedDescription) : .missing
        }
    }

    public func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let requests = passages.map {
                        TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id.uuidString)
                    }
                    for try await response in session.translate(batch: requests) {
                        if let id = response.clientIdentifier.flatMap(UUID.init(uuidString:)) {
                            continuation.yield((id, response.targetText))
                        }
                    }
                    continuation.finish()
                } catch where TranslationError.notInstalled ~= error {
                    dropSession()
                    continuation.finish(throwing: TranslationNotInstalled())
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func translate(_ text: String) async throws -> String {
        do {
            return try await session.translate(text).targetText
        } catch where TranslationError.notInstalled ~= error {
            dropSession()
            throw TranslationNotInstalled()
        }
    }

    /// Tried unless the pair is unsupported: the availability check can wrongly report an
    /// installed pack as downloadable, and a missing pack just fails quietly here.
    public func warmUp() async {
        guard await availability() != .unsupported else { return }
        _ = try? await session.translate(sampleText)
    }

    static func availability(from status: LanguageAvailability.Status) -> TranslationAvailability {
        switch status {
        case .installed: .installed
        case .supported: .downloadable
        case .unsupported: .unsupported
        @unknown default: .unsupported
        }
    }
}
