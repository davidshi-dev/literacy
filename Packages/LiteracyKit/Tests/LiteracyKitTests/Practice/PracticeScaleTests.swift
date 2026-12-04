import Foundation
import Testing
@testable import LiteracyKit

/// Held shape of Story 1's and Story 5's targets: cards are chosen off the main actor from indexed, limited
/// queries, and a month of daily practice does not pile up due words.
@MainActor
struct PracticeScaleTests {
    @Test func latencyTheFirstAndNextCardsAppearQuicklyOnA5000WordList() async throws {
        let store = try VocabularyStore.inMemory()
        try store.seed(5_000, language: "zh-Hans", native: "en")
        let language = SimplifiedChinese(dictionary: BreakdownDictionary())
        func newSession() -> PracticeSession {
            PracticeSession(configuration: SessionConfiguration(length: 20, kinds: [.read], newPerDay: 10),
                            store: store, language: language, errors: .test, clock: FakeWallClock())
        }
        let first = await bestTime(within: .milliseconds(500)) {
            let session = newSession()
            await session.start()
            #expect(session.card != nil)
        }
        // Each timed `advance` gets its own session, started and graded beforehand (the warm-up plus attempts).
        var ready: [PracticeSession] = []
        for _ in 0..<6 {
            let session = newSession()
            await session.start()
            session.reveal()
            await session.grade(knew: true)
            ready.append(session)
        }
        let next = await bestTime(within: .milliseconds(300)) { await ready.removeLast().advance() }
        #expect(first < .milliseconds(500), "first card took \(first)")
        #expect(next < .milliseconds(300), "next card took \(next)")
        #expect(await store.worker.mainThreadRuns == 0, "choosing cards ran store work on the main thread")
    }

    @Test func aMonthOfEightyPercentRightAnswersKeepsDueWordsUnderThreeTimesTheNewWordLimit() {
        let newPerDay = 10, perDay = 20
        var rng = SplitMix(seed: 7)
        var words = Array(repeating: MemoryState(), count: 400)
        var introduced = Set<Int>()
        var mostDue = 0
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        for day in 0..<30 {
            let now = start.addingTimeInterval(Double(day) * 86_400)
            let due = words.indices.filter { words[$0].dueAt.map { $0 <= now } == true }.sorted { words[$0].dueAt! < words[$1].dueAt! }
            mostDue = max(mostDue, due.count)
            var session = Array(due.prefix(perDay))
            let room = perDay - session.count
            var newWords: [Int] = []
            for i in words.indices where !introduced.contains(i) && newWords.count < min(newPerDay, room) { newWords.append(i) }
            introduced.formUnion(newWords)
            session += newWords
            for i in session {
                let correct = Double(rng.next() % 1000) / 1000 < 0.8
                words[i] = Scheduler.answer(words[i], correct: correct, at: now)
            }
        }
        #expect(mostDue < 3 * newPerDay, "most due in a day: \(mostDue)")
    }
}

/// A seeded generator so the simulated month is the same every run.
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Every Han character is built from two parts with glosses, so each session start has part cards to build.
struct BreakdownDictionary: DictionaryLookup {
    func readings(for simplified: String) -> [Reading] { [] }
    func contains(_ simplified: String) -> Bool { false }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func breakdown(ofCharacter character: String) -> CharacterBreakdown? {
        CharacterBreakdown(layout: .leftRight, parts: ["a", "b"].map { .init(part: $0 + character, role: .meaning, gloss: "gloss \($0)\(character)") })
    }
}
