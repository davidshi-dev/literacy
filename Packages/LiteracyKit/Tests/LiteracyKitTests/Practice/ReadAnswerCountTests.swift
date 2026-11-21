import Foundation
import Testing
@testable import LiteracyKit

/// A word's turn in its sentence rotation counts its answered read cards, not a wrong answer's repeat and not
/// other kinds of card (011-word-practice, Story 2).
@MainActor
struct ReadAnswerCountTests {
    let store: VocabularyStore
    let clock = FakeWallClock()

    init() throws { store = try VocabularyStore.inMemory() }

    @Test func theCountIgnoresRepeatsAndOtherCardKinds() async throws {
        try await store.collect([Words.occasion([Words.weather, Words.today])])
        let weather = try #require(try store.entry(for: "天气"))
        let id = weather.persistentModelID
        let word = try #require(try await store.word(id: id))
        #expect(try await store.worker.readAnswerCount(for: id) == 0)

        let answers: [(CardKind, Bool, Bool)] = [(.read, true, true), (.read, false, true), (.read, true, false),
                                                 (.writeReading, true, true), (.chooseMeaning, true, true)]
        for (kind, correct, updatesMemory) in answers {
            try await store.record(PracticeAnswerInput(word: word, kind: kind, correct: correct, at: clock.now,
                                                        updatesMemory: updatesMemory, startLevel: nil))
        }
        #expect(try await store.worker.readAnswerCount(for: id) == 2)

        let other = try #require(try store.entry(for: "今天"))
        #expect(try await store.worker.readAnswerCount(for: other.persistentModelID) == 0)
    }
}
