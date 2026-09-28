import Foundation
import Translation

/// Learning language → native language with Apple's on-device Translation framework.
public struct AppleTranslator: PassageTranslating {
    let source: Locale.Language
    let target: Locale.Language
    /// Translated by `warmUp()`; in the source language.
    let sampleText: String

    public init(source: Locale.Language, target: Locale.Language, sampleText: String) {
        self.source = source
        self.target = target
        self.sampleText = sampleText
    }

    public func availability() async -> TranslationAvailability {
        Self.availability(from: await LanguageAvailability().status(from: source, to: target))
    }

    public func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let session = TranslationSession(installedSource: source, target: target)
                    let requests = passages.map {
                        TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id.uuidString)
                    }
                    for try await response in session.translate(batch: requests) {
                        if let id = response.clientIdentifier.flatMap(UUID.init(uuidString:)) {
                            continuation.yield((id, response.targetText))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func warmUp() async {
        guard await availability() == .installed else { return }
        _ = try? await TranslationSession(installedSource: source, target: target).translate(sampleText)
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
