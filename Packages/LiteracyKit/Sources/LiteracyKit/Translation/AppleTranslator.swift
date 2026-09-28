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

    public func translate(_ passages: [Passage]) async throws -> [Passage] {
        guard !passages.isEmpty else { return passages }
        let session = TranslationSession(installedSource: Self.source, target: Self.target)
        let requests = passages.map {
            TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id.uuidString)
        }
        let responses = try await session.translations(from: requests)
        let byID = Dictionary(responses.compactMap { r in r.clientIdentifier.map { ($0, r.targetText) } },
                              uniquingKeysWith: { first, _ in first })
        return Self.apply(byID, to: passages)
    }

    static func apply(_ translations: [String: String], to passages: [Passage]) -> [Passage] {
        passages.map { passage in
            var p = passage
            p.translation = translations[passage.id.uuidString]
            return p
        }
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
