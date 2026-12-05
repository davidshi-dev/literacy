import Foundation
import FoundationModels

/// The phone's tutor: one on-device `LanguageModelSession` per conversation, so the model keeps the talk in context.
/// Not run in tests (no model there); the phone measures it (probe 1: 2.2 s cold, 0.3 s per reply).
/// shortcut: no restart with a recap when the 8192-token context fills (R1), add it if a long talk fails on the phone.
public final class SystemTutorModel: TutorModel, @unchecked Sendable {
    private let session: LanguageModelSession

    /// `languageName` is the learning language in English, e.g. "Simplified Chinese".
    public init(languageName: String) {
        session = LanguageModelSession(instructions: """
            You are a friendly \(languageName) conversation tutor for a learner. Speak only short, simple \(languageName) \
            lines that fit the level you are given, and use the words you are given naturally. Say one line at a time \
            and ask a question to keep the talk going. Each turn, decide whether the learner's last turn was a reply \
            or a command: slower (speak slower), showText (show the text), end (end the talk), addThis (add a word to \
            their list, with the word if they named one). For each given word the learner used or missed in a reply, \
            give a judgement. To practise pronunciation, give a phrase to say again.
            """)
    }

    /// Loads the model before the first turn.
    public func prewarm() { session.prewarm() }

    public func turn(_ request: TutorRequest) async throws -> TutorTurn {
        let prompt = """
            Level: \(request.level.rawValue). Words to use: \(request.words.joined(separator: ", ")).
            \(request.topic.map { "Topic: \($0)" } ?? "Topic: choose one that suits the words.")
            \(request.userSaid.map { "The learner said: \($0)" } ?? "Start the conversation.")
            """
        return try await session.respond(to: prompt, generating: TutorTurn.self).content
    }
}
