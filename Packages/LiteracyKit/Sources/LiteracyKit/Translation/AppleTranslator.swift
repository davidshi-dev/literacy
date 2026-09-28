import Foundation
import Translation

/// Simplified Chinese → English with Apple's on-device Translation framework.
public struct AppleTranslator: PassageTranslating {
    static let source = Locale.Language(identifier: "zh-Hans")
    static let target = Locale.Language(identifier: "en")

    public init() {}

    public func availability() async -> TranslationAvailability {
        Self.availability(from: await LanguageAvailability().status(from: Self.source, to: Self.target))
    }

    public func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let session = TranslationSession(installedSource: Self.source, target: Self.target)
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
        _ = try? await TranslationSession(installedSource: Self.source, target: Self.target).translate("你好")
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
