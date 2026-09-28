import CoreGraphics
import Foundation
import os
import Testing
@testable import LiteracyKit

struct FailingRecognizer: TextRecognizing {
    struct Failure: Error {}
    func passages(in image: CGImage) async throws -> [Passage] { throw Failure() }
}

struct FakeRecognizer: TextRecognizing {
    let result: [Passage]
    func passages(in image: CGImage) async throws -> [Passage] { result }
}

struct FakeTranslator: PassageTranslating {
    let status: TranslationAvailability
    func availability() async -> TranslationAvailability { status }
    func translations(for passages: [Passage]) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            for p in passages { continuation.yield((p.id, "EN:" + p.text)) }
            continuation.finish()
        }
    }
    func warmUp() async {}
}

struct CapturePipelineTests {
    let image = TextImage.render([], size: CGSize(width: 10, height: 10))
    let a = Passage(text: "你好", boundingBox: .zero)
    let b = Passage(text: "谢谢", boundingBox: .zero)

    func collect(_ pipeline: CapturePipeline) async throws -> [CapturePipeline.Result] {
        var states: [CapturePipeline.Result] = []
        for try await state in pipeline.updates(on: image) { states.append(state) }
        return states
    }

    func translated(_ p: Passage) -> Passage {
        Passage(id: p.id, text: p.text, boundingBox: p.boundingBox, translation: "EN:" + p.text)
    }

    @Test func showsPassagesFirstThenEachTranslationAsItArrives() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a, b]),
                                       translator: FakeTranslator(status: .installed))
        let states = try await collect(pipeline)
        #expect(states == [
            .ready([a, b], translationAvailability: .installed),
            .ready([translated(a), b], translationAvailability: .installed),
            .ready([translated(a), translated(b)], translationAvailability: .installed),
        ])
    }

    @Test func showsUntranslatedPassagesWhenPackMissing() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [a]),
                                       translator: FakeTranslator(status: .downloadable))
        #expect(try await collect(pipeline) == [.ready([a], translationAvailability: .downloadable)])
    }

    @Test func reportsNoLearnableText() async throws {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []),
                                       translator: FakeTranslator(status: .installed))
        #expect(try await collect(pipeline) == [.noLearnableText])
    }

    @Test func onErrorReportsTheStageInProgressBeforeRethrowing() async throws {
        let pipeline = CapturePipeline(recognizer: FailingRecognizer(),
                                       translator: FakeTranslator(status: .installed))
        let reported = OSAllocatedUnfairLock<(CapturePipeline.Stage?, Error)?>(initialState: nil)
        do {
            for try await _ in pipeline.updates(on: image, onError: { stage, error in
                reported.withLock { $0 = (stage, error) }
            }) {}
            Issue.record("expected the stream to throw")
        } catch {
            #expect(error is FailingRecognizer.Failure)
        }
        let (stage, error) = try #require(reported.withLock { $0 })
        #expect(stage == .recognize)
        #expect(error is FailingRecognizer.Failure)
    }
}
