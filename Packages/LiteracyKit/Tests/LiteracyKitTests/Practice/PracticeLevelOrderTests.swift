import Foundation
import Testing
@testable import LiteracyKit

/// A dictionary with a level list (024-word-levels): words absent from `levels` are beyond the list.
struct ListedLevelsDictionary: DictionaryLookup {
    let levels: [String: Int]
    func readings(for simplified: String) -> [Reading] { [] }
    func contains(_ simplified: String) -> Bool { false }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func levels(for words: [String]) -> [String: Int] { Dictionary(uniqueKeysWithValues: words.compactMap { w in levels[w].map { (w, $0) } }) }
}

/// New words enter practice easiest level first (024-word-levels, Story 2), through the session.
@MainActor
struct PracticeLevelOrderTests {
    let store: VocabularyStore
    let clock = FakeWallClock()

    init() throws { store = try VocabularyStore.inMemory() }

    func language(_ levels: [String: Int]) -> any LearningLanguage {
        SimplifiedChinese(dictionary: ListedLevelsDictionary(levels: levels))
    }

    /// `seen[i]` sightings of the word `texts[i]`; texts[0] is the oldest.
    func seed(_ texts: [String], seen: [Int]? = nil) async throws {
        for (i, text) in texts.enumerated() {
            for n in 0..<(seen?[i] ?? 1) {
                try await store.collect([Words.occasion([Words.token(text)], text: "p\(i)-\(n)", at: 1_000 + Double(i * 10 + n))])
            }
        }
    }

    func asked(_ language: any LearningLanguage, newPerDay: Int = 20, order: SessionConfiguration.WordOrder = .mostDue,
               beyond: Bool = false) async -> [String] {
        let session = PracticeSession(
            configuration: SessionConfiguration(length: 20, kinds: [.read], order: order, newPerDay: newPerDay, beyondDailyLimit: beyond),
            store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
        await session.start()
        var texts: [String] = []
        while session.state == .asking, let card = session.card, texts.count < 30 {
            texts.append(card.word.text)
            session.reveal()
            await session.grade(knew: true)
            await session.advance()
        }
        return texts
    }

    @Test func aLowerLevelNewWordAlwaysEntersBeforeAHigherOne() async throws {
        try await seed(["一", "二", "三", "四", "五"], seen: [9, 1, 1, 1, 1])
        let levels = ["一": 6, "二": 3, "三": 1, "四": 7, "五": 2]
        #expect(await asked(language(levels)) == ["三", "五", "二", "一", "四"])
    }

    @Test func tiesGoToMostSeenThenOldestAndWordsBeyondTheListComeAfterTheHighestLevel() async throws {
        try await seed(["一", "二", "三", "四", "五", "六"], seen: [1, 1, 1, 2, 1, 1])
        let levels = ["三": 7, "四": 2, "五": 2, "六": 2]
        #expect(await asked(language(levels)) == ["四", "五", "六", "三", "一", "二"])
    }

    @Test func theDailyLimitStillCapsNewWordsAndTakesTheEasiestOnes() async throws {
        try await seed(["一", "二", "三"])
        #expect(await asked(language(["一": 5, "二": 1, "三": 3]), newPerDay: 2) == ["二", "三"])
    }

    @Test func dueWordsStillComeBeforeNewWordsWhateverTheirLevel() async throws {
        try await seed(["一", "二", "三"])
        let due = try #require(try store.entry(for: "一"))
        due.dueAt = clock.now.addingTimeInterval(-86_400)
        due.introducedAt = clock.now.addingTimeInterval(-86_400 * 9)
        try store.context.save()
        #expect(await asked(language(["一": 6, "二": 1, "三": 2])) == ["一", "二", "三"])
    }

    @Test func routinesAskingBestKnownFirstIgnoreLevels() async throws {
        try await seed(["一", "二", "三"])
        #expect(await asked(language(["一": 6, "二": 1, "三": 2]), order: .bestKnownFirst) == ["一", "二", "三"])
    }

    @Test func aLanguageWithNoListOrdersAsBefore() async throws {
        try await seed(["一", "二", "三"], seen: [1, 1, 3])
        #expect(await asked(language([:])) == ["三", "一", "二"])
    }

    @Test func choosingCardsFromALeveledListOf5000WordsIsQuickAndOffTheMainThread() async throws {
        try store.seed(5_000, language: "zh-Hans", native: "en")
        let levels = Dictionary(uniqueKeysWithValues: (0..<5_000).map { ("测试\($0)", 1 + $0 % 7) })
        let lang = language(levels)
        let took = await bestTime(within: .milliseconds(500)) {
            let session = PracticeSession(configuration: SessionConfiguration(length: 20, kinds: [.read], newPerDay: 10),
                                          store: store, language: lang, errors: .test, clock: clock)
            await session.start()
            #expect(levels[session.card?.word.text ?? ""] == 1, "the first card is not of the lowest level")
        }
        #expect(took < .milliseconds(500), "first card took \(took)")
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func theCardsWordLevelIsAvailableForItsDetailAndNilBeyondTheList() async throws {
        try await seed(["一", "二"])
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], newPerDay: 5),
                                      store: store, language: language(["一": 3]), errors: .test, clock: clock, shuffle: { $0.sorted() })
        #expect(await session.currentLevel() == nil, "no card yet")
        await session.start()
        #expect(session.card?.word.text == "一")
        #expect(await session.currentLevel() == 3)
        session.reveal()
        await session.grade(knew: true)
        await session.advance()
        #expect(session.card?.word.text == "二")
        #expect(await session.currentLevel() == nil, "beyond the list")
    }
}
