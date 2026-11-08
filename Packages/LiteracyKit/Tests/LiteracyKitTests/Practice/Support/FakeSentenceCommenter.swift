import Foundation
@testable import LiteracyKit

/// A stand-in for the phone's language model (011 Story 10): answers at once, or when `release()` is called.
actor FakeSentenceCommenter: SentenceCommenting {
    private(set) var asked: [SentenceToComment] = []
    private let availability: CommentAvailability
    private let result: Result<SentenceComment, SentenceCommentError>
    private var held: CheckedContinuation<Void, Never>?
    private var holds: Bool

    init(availability: CommentAvailability = .available,
         result: Result<SentenceComment, SentenceCommentError> = .success(SentenceComment(isRight: true, problem: nil)),
         held: Bool = false) {
        self.availability = availability
        self.result = result
        self.holds = held
    }

    func availability(for language: String) async -> CommentAvailability { availability }

    func comment(on sentence: SentenceToComment) async throws -> SentenceComment {
        asked.append(sentence)
        if holds { await withCheckedContinuation { held = $0 } }
        return try result.get()
    }

    func release() {
        holds = false
        held?.resume()
        held = nil
    }
}
