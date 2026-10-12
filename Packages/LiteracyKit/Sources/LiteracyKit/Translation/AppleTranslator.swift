import Foundation
import os
import Translation

/// What one translator knows about its engine for the rest of the session (001-screenshot-translate-and-capture
/// FR-047): warmed once, and the availability check's "installed" answer reused, until a translation
/// finds the pack missing.
final class TranslatorReadiness: Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: (warm: false, installed: false))
    var isWarm: Bool { lock.withLock { $0.warm } }
    var knownInstalled: Bool { lock.withLock { $0.installed } }
    func markWarm() { lock.withLock { $0.warm = true } }
    func markInstalled() { lock.withLock { $0.installed = true } }
    func reset() { lock.withLock { $0 = (false, false) } }
}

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
    private let readiness = TranslatorReadiness()

    private var session: TranslationSession {
        lock.withLock {
            if cached == nil { cached = TranslationSession(installedSource: source, target: target) }
            return cached!
        }
    }

    /// A pack downloaded after the session was made isn't seen by it: start a new one next time.
    private func dropSession() {
        lock.withLock { cached = nil }
        readiness.reset()
    }

    public init(source: Locale.Language, target: Locale.Language, sampleText: String) {
        self.source = source
        self.target = target
        self.sampleText = sampleText
    }

    /// The availability check (~200 ms), not repeated once it has said "installed" (FR-047).
    public func availability() async -> TranslationAvailability {
        if readiness.knownInstalled { return .installed }
        let reported = await reportedAvailability()
        if reported == .installed { readiness.markInstalled() }
        return reported
    }

    private func reportedAvailability() async -> TranslationAvailability {
        Self.availability(from: await LanguageAvailability().status(from: source, to: target))
    }

    /// Whether the language pack actually works, proved by translating the sample text rather
    /// than trusting the availability check, which on device sometimes reports an installed pack
    /// as downloadable.
    public func checkPack() async -> PackCheck {
        let reported = await reportedAvailability()
        guard reported != .unsupported else { return .unsupported }
        do {
            let response = try await session.translate(sampleText)
            readiness.markWarm()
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
                        readiness.markWarm()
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
    /// installed pack as downloadable, and a missing pack just fails quietly here. Once per pair
    /// per session: later calls return at once (FR-047).
    public func warmUp() async {
        guard !readiness.isWarm, await availability() != .unsupported else { return }
        if (try? await session.translate(sampleText)) != nil { readiness.markWarm() }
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
