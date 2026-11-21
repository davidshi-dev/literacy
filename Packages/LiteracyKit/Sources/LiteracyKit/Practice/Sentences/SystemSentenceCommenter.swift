import Foundation
import FoundationModels

/// The structure the model fills in. `problem` is empty when the sentence is right.
@Generable
private struct SentenceVerdict {
    @Guide(description: "True when the sentence is right.")
    var isRight: Bool
    @Guide(description: "One short line on the main problem, or empty when right.")
    var problem: String
}

/// The phone's on-device language model (FoundationModels, iOS 26). Each comment uses a new session: one word and one
/// sentence, no tools, no history. The unit tests do not run it (the Mac runner has no model). `UITestSentenceCommenter`
/// replaces it in tests.
public struct SystemSentenceCommenter: SentenceCommenting {
    public init() {}

    static func availability(of model: SystemLanguageModel.Availability, languageSupported: Bool) -> CommentAvailability {
        switch model {
        case .available: languageSupported ? .available : .unavailable(.languageUnsupported)
        case .unavailable(.deviceNotEligible): .unavailable(.deviceNotEligible)
        case .unavailable(.appleIntelligenceNotEnabled): .unavailable(.notEnabled)
        case .unavailable(.modelNotReady): .unavailable(.notReady)
        @unknown default: .unavailable(.notReady)
        }
    }

    public func availability(for language: String) async -> CommentAvailability {
        let model = SystemLanguageModel.default
        return Self.availability(of: model.availability, languageSupported: model.supportsLocale(Locale(identifier: language)))
    }

    /// Runs off the main actor for any caller.
    @concurrent
    public func comment(on sentence: SentenceToComment) async throws -> SentenceComment {
        let session = LanguageModelSession(model: .default, instructions: CommentPrompt.instructions(for: sentence))
        do {
            let verdict = try await session.respond(to: CommentPrompt.prompt(for: sentence), generating: SentenceVerdict.self).content
            let problem = verdict.problem.trimmingCharacters(in: .whitespacesAndNewlines)
            return SentenceComment(isRight: verdict.isRight, problem: problem.isEmpty ? nil : problem)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SentenceCommentError()
        }
    }
}
