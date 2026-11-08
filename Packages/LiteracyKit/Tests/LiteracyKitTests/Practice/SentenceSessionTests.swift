import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 011 Story 10: the session flow of the sentence cards. Grading never waits for the comment.
@MainActor
struct SentenceSessionTests {
    let fixture: SentenceFixture
    init() throws { fixture = try SentenceFixture() }

    /// Records the thread it was asked on and whether it was cancelled while waiting.
    final class Spy: SentenceCommenting, @unchecked Sendable {
        private let lock = NSLock()
        private var onMain: [Bool] = []
        private var cancelled = false
        var askedOnMain: [Bool] { lock.withLock { onMain } }
        var wasCancelled: Bool { lock.withLock { cancelled } }
        func availability(for language: String) async -> CommentAvailability { .available }
        func comment(on sentence: SentenceToComment) async throws -> SentenceComment {
            lock.withLock { onMain.append(Thread.isMainThread) }
            do { try await Task.sleep(for: .seconds(30)) } catch {
                lock.withLock { cancelled = true }
                throw error
            }
            return SentenceComment(isRight: true, problem: nil)
        }
    }

    /// Bounded: polls up to two seconds for `condition`.
    func eventually(_ what: String, _ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    func write(_ kind: CardKind = .writeSentence, commenter: any SentenceCommenting, translation: String? = nil) async throws -> PracticeSession {
        try await fixture.sight("天气很好。", translation: translation)
        let session = await fixture.session([kind], language: try fixture.language(), commenter: commenter)
        #expect(session.card?.kind == kind)
        return session
    }

    func answers() throws -> [PracticeAnswer] { try fixture.store.container.mainContext.fetch(FetchDescriptor<PracticeAnswer>()) }

    @Test func gradingIsAcceptedWhileTheCommentIsStillBeingMade() async throws {
        let commenter = FakeSentenceCommenter(result: .success(SentenceComment(isRight: false, problem: "Wrong measure word.")), held: true)
        let session = try await write(commenter: commenter)
        await session.submit(sentence: "今天天气很好。")
        #expect(session.comment == .checking && session.submitted?.typed == "今天天气很好。")
        await session.grade(knew: true)
        #expect(session.result?.correct == true, "graded although the commenter is still suspended")
        #expect(session.comment == .checking)
        await commenter.release()
        #expect(await eventually("the comment arrives") { session.comment != .checking })
        #expect(session.comment == .ready(SentenceComment(isRight: false, problem: "Wrong measure word.")))
        #expect(session.result?.correct == true, "the comment is advice; the grade is the user's")
    }

    @Test func aSentenceIsGradedOnlyAfterItIsSubmitted() async throws {
        let session = try await write(commenter: FakeSentenceCommenter())
        await session.grade(knew: true)
        #expect(session.result == nil)
        #expect(try answers().isEmpty)
    }

    @Test func anUnavailableCommenterLeavesGradingWorking() async throws {
        let session = try await write(.writeSentenceReading, commenter: FakeSentenceCommenter(availability: .unavailable(.notEnabled)))
        await session.submit(sentence: "jintian tianqi hen hao")
        #expect(await eventually("the reason") { session.comment != .checking })
        #expect(session.comment == .unavailable(.notEnabled))
        await session.grade(knew: false)
        #expect(session.result?.correct == false)
    }

    @Test func aFailingCommenterSetsTheStateAndLeavesGradingWorking() async throws {
        let session = try await write(commenter: FakeSentenceCommenter(result: .failure(SentenceCommentError())))
        await session.submit(sentence: "天气很好。")
        #expect(await eventually("the failure") { session.comment != .checking })
        #expect(session.comment == .failed)
        await session.grade(knew: true)
        #expect(session.result?.correct == true)
    }

    @Test func theCommenterIsAskedOffTheMainActorAboutTheWordTheSentenceAndTheOriginal() async throws {
        let commenter = FakeSentenceCommenter()
        let session = try await write(.translate, commenter: commenter, translation: "The weather is nice.")
        await session.submit(sentence: "The weather is nice")
        #expect(await eventually("the comment") { session.comment != .checking })
        let asked = try #require(await commenter.asked.first)
        #expect(asked.word == "天气" && asked.sentence == "The weather is nice" && asked.kind == .translate)
        #expect(asked.original == "天气很好。" && asked.language == "zh-Hans")
        let spy = Spy()
        let other = try SentenceFixture()
        try await other.sight("天气很好。")
        let second = await other.session([.writeSentence], language: try other.language(), commenter: spy)
        await second.submit(sentence: "天气很好。")
        #expect(await eventually("the spy is asked") { !spy.askedOnMain.isEmpty })
        #expect(spy.askedOnMain == [false])
        second.leave()
    }

    @Test func theAnswerIsRecordedAndScheduledLikeAnyOtherAndTheSentenceIsKeptWithItsKindAndGrade() async throws {
        let session = try await write(.translate, commenter: FakeSentenceCommenter(), translation: "The weather is nice.")
        let word = try #require(session.card?.word)
        await session.submit(sentence: "天气很好")
        await session.grade(knew: true)
        let recorded = try #require(try answers().first)
        #expect(recorded.kind == .translate && recorded.correct)
        let id = try #require(word.entryID)
        let stored = try #require(try await fixture.store.word(id: id))
        #expect(stored.memory.run == Scheduler.startingRun(of: .recognize) + 1 && stored.memory.lastAnsweredAt == fixture.clock.now)
        #expect((stored.memory.dueAt ?? .distantPast) > fixture.clock.now)
        let kept = try await fixture.store.ownSentences(of: id)
        #expect(kept.sentences.map(\.text) == ["天气很好"] && kept.sentences.first?.original == "天气很好。")
        #expect(kept.sentences.first?.kind == .translate && kept.sentences.first?.knew == true)
    }

    @Test func aSentenceGradedForgotIsKeptWithThatGradeAndOneNeverGradedIsNot() async throws {
        let session = try await write(commenter: FakeSentenceCommenter())
        let id = try #require(session.card?.word.entryID)
        await session.submit(sentence: "天气")
        await session.grade(knew: false)
        #expect(try await fixture.store.ownSentences(of: id).sentences.map(\.knew) == [false])
        let leaving = try SentenceFixture()
        try await leaving.sight("天气很好。")
        let left = await leaving.session([.writeSentence], language: try leaving.language(), commenter: FakeSentenceCommenter())
        await left.submit(sentence: "天气很好。")
        left.leave()
        let leftEntry = try #require(try leaving.store.entry(for: "天气"))
        let leftID = leftEntry.persistentModelID
        #expect(try await leaving.store.ownSentences(of: leftID).total == 0)
    }

    @Test func aWrongSentenceCardIsRepeatedAsTheSameKind() async throws {
        let session = try await write(.writeSentenceReading, commenter: FakeSentenceCommenter())
        await session.submit(sentence: "x")
        await session.grade(knew: false)
        await session.advance()
        let again = try #require(session.card)
        #expect(again.kind == .writeSentenceReading && again.isRepeat)
    }

    @Test func fillGapIsRightOrWrongAtOnceAndAWrongOneIsRepeated() async throws {
        try await fixture.sight("天气很好。")
        let session = await fixture.session([.fillGap], language: try fixture.language())
        await session.submit(gap: "天 气")
        #expect(session.result?.correct == true && session.result?.right == "天气")
        let wrong = try SentenceFixture()
        try await wrong.sight("天气很好。")
        let other = await wrong.session([.fillGap], language: try wrong.language())
        await other.submit(gap: "tianqi")
        #expect(other.result?.correct == false)
        await other.advance()
        #expect(other.card?.kind == .fillGap && other.card?.isRepeat == true)
        #expect(try wrong.store.container.mainContext.fetch(FetchDescriptor<PracticeAnswer>()).first?.kind == .fillGap)
    }

    @Test func leavingWhileTheCommentIsBeingMadeCancelsIt() async throws {
        let spy = Spy()
        let session = try await write(commenter: spy)
        await session.submit(sentence: "天气很好。")
        #expect(await eventually("the spy is asked") { !spy.askedOnMain.isEmpty })
        session.leave()
        #expect(await eventually("the spy is cancelled") { spy.wasCancelled })
        #expect(session.comment == .checking, "a cancelled comment does not arrive")
    }

    @Test func latencyOfTheCommentIsMeasuredFromSubmittingWithTheSessionsClock() async throws {
        let commenter = FakeSentenceCommenter(held: true)
        let session = try await write(commenter: commenter)
        await session.submit(sentence: "天气很好。")
        #expect(session.commentLatency == nil)
        fixture.clock.now = fixture.clock.now.addingTimeInterval(3)
        await commenter.release()
        #expect(await eventually("the comment") { session.commentLatency != nil })
        #expect(session.commentLatency == .seconds(3))
    }
}
