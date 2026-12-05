import Foundation
import FoundationModels

/// What the user's last turn was, as the model tells it (013: spoken commands are told from replies by the model).
@Generable
public enum UserTurn: String, Sendable, Equatable {
    case reply, slower, showText, end, addThis
}

/// The model's verdict on one due word the user used or missed in their turn.
@Generable
public struct Judgement: Sendable, Equatable {
    public var word: String
    public var right: Bool
    public init(word: String, right: Bool) { self.word = word; self.right = right }
}

/// One turn from the tutor: its line, what the user's turn was, and the words it judged.
@Generable
public struct TutorTurn: Sendable, Equatable {
    public var line: String
    public var userTurn: UserTurn
    /// With `addThis`: the word the user named, if any.
    public var addWord: String?
    public var judgements: [Judgement]
    /// A phrase the user is asked to say again.
    public var repeatPhrase: String?
    public init(line: String, userTurn: UserTurn = .reply, addWord: String? = nil, judgements: [Judgement] = [],
                repeatPhrase: String? = nil) {
        self.line = line; self.userTurn = userTurn; self.addWord = addWord
        self.judgements = judgements; self.repeatPhrase = repeatPhrase
    }
}

public enum TutorLevel: String, Sendable { case beginner, intermediate, advanced }

public struct TutorRequest: Sendable, Equatable {
    /// Nil on the first turn: the tutor speaks first.
    public let userSaid: String?
    public let words: [String]
    public let level: TutorLevel
    /// What the user asked to talk about; nil lets the tutor choose.
    public let topic: String?
}

/// The tutor's brain. The phone's is one `LanguageModelSession` per conversation (Unit 2); tests use `FakeTutorModel`.
public protocol TutorModel: Sendable {
    func turn(_ request: TutorRequest) async throws -> TutorTurn
}

#if DEBUG
/// Scripted tutor: turn i of the conversation returns `script[i]` (the last one repeats). Records every request and
/// whether it ran on the main thread.
public final class FakeTutorModel: TutorModel, @unchecked Sendable {
    private let lock = NSLock()
    private let script: [TutorTurn]
    private var _requests: [TutorRequest] = []
    private var _ranOnMain: [Bool] = []
    public var failure: (any Error)?
    /// Awaited inside every turn before it answers: lets a test hold a turn in flight.
    public var hold: (@Sendable () async -> Void)?

    public init(_ script: [TutorTurn]) { self.script = script }
    public var requests: [TutorRequest] { lock.withLock { _requests } }
    public var ranOnMain: [Bool] { lock.withLock { _ranOnMain } }

    public func turn(_ request: TutorRequest) async throws -> TutorTurn {
        let index: Int = lock.withLock {
            _requests.append(request)
            _ranOnMain.append(Thread.isMainThread)
            return _requests.count - 1
        }
        await hold?()
        if let failure { throw failure }
        return script[min(index, script.count - 1)]
    }
}
#endif
