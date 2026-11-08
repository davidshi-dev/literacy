import Foundation

/// Whether the phone can comment on sentences in a language, and if not, why (011 Story 10).
public enum CommentAvailability: Equatable, Sendable {
    public enum Reason: Equatable, Sendable { case deviceNotEligible, notEnabled, notReady, languageUnsupported }
    case available
    case unavailable(Reason)
}

/// What the model is asked about: the user's sentence for a word. `original` is the sentence a translate card showed.
public struct SentenceToComment: Equatable, Sendable {
    public let word: String
    public let sentence: String
    public let kind: CardKind
    public let original: String?
    /// Language ids: the one being learned and the user's own.
    public let language: String
    public let native: String
    /// What the language calls its reading aid ("pinyin" for Chinese), for a sentence typed in it.
    public let readingAid: String?

    public init(word: String, sentence: String, kind: CardKind, original: String?, language: String, native: String,
                readingAid: String? = nil) {
        self.word = word
        self.sentence = sentence
        self.kind = kind
        self.original = original
        self.language = language
        self.native = native
        self.readingAid = readingAid
    }
}

/// Advice only: the user's own grade is what is recorded.
public struct SentenceComment: Equatable, Sendable {
    public let isRight: Bool
    /// One line on the main problem; nil when the sentence is right.
    public let problem: String?

    public init(isRight: Bool, problem: String?) {
        self.isRight = isRight
        self.problem = problem
    }
}

/// The model gave no comment (a refusal, a guardrail, an overflow, a timeout); grading goes on without it.
public struct SentenceCommentError: Error, Equatable, Sendable {
    public init() {}
}

/// The on-device language model behind a protocol, so the session and the simulator never touch it directly.
public protocol SentenceCommenting: Sendable {
    func availability(for language: String) async -> CommentAvailability
    func comment(on sentence: SentenceToComment) async throws -> SentenceComment
}

/// The words sent to the model: instructions and prompt, built from the sentence alone. Nothing leaves the phone.
enum CommentPrompt {
    static func instructions(for s: SentenceToComment) -> String {
        var text = """
        You check a learner's sentence in \(s.language) that should use the word "\(s.word)". \
        Say whether the sentence is right (grammar, word use and meaning) and, if not, the main problem in one short line \
        written in \(s.native). Leave the problem empty when it is right.
        """
        switch s.kind {
        case .writeSentenceReading:
            text += " The learner typed the sentence in the reading aid (\(s.readingAid ?? "its reading system")) instead of characters; tones are optional, so never count a missing tone as a problem."
        case .translate:
            text += " The learner translated this sentence into \(s.language): \"\(s.original ?? "")\". Check the meaning against it."
        default:
            break
        }
        return text
    }

    static func prompt(for s: SentenceToComment) -> String { s.sentence }
}
