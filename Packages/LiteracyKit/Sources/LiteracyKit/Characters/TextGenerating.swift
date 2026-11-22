import Foundation
import FoundationModels

/// What a text generator gave back. A refusal and an unavailable model are different outcomes (022 Story 2: both lead
/// to "Write your own", but only the first says the model was there and declined).
public enum TextGeneration: Sendable, Equatable {
    case text(String)
    case refused
    case unavailable
}

/// A short piece of text written on the device. The phone's model is `SystemTextGenerator`; tests use a fake.
public protocol TextGenerating: Sendable {
    /// Never returns an error for a refusal or a missing model. Throws only `CancellationError`.
    func generate(instructions: String, prompt: String) async throws -> TextGeneration
}

/// The phone's on-device language model (FoundationModels). Each call uses a new session: no tools, no history.
/// Not run by the unit tests (HookTrialTests runs it on request).
public struct SystemTextGenerator: TextGenerating {
    public init() {}

    /// iOS 26 throws `GenerationError`; iOS 27 throws `LanguageModelError`. A guardrail or a refusal is `.refused`;
    /// anything else (assets, language, rate, context, a timeout) means the model cannot answer now.
    static func outcome(of error: any Error) -> TextGeneration {
        if #available(iOS 27, macOS 27, *), let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal: return .refused
            default: return .unavailable
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal: return .refused
            default: return .unavailable
            }
        }
        return .unavailable
    }

    /// Runs off the main actor for any caller.
    @concurrent
    public func generate(instructions: String, prompt: String) async throws -> TextGeneration {
        guard case .available = SystemLanguageModel.default.availability else { return .unavailable }
        let session = LanguageModelSession(model: .default, instructions: instructions)
        do {
            return .text(try await session.respond(to: prompt).content)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Self.outcome(of: error)
        }
    }
}
