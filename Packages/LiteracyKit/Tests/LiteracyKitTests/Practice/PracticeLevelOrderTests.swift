import Foundation
import Testing
@testable import LiteracyKit

/// New words enter practice easiest level first (024-word-levels, Story 2), through the session.
@MainActor
struct PracticeLevelOrderTests {
    let store: VocabularyStore
    let clock = FakeWallClock()

    init() throws { store = try VocabularyStore.inMemory() }

    func language(_ levels: [String: Int]) -> any LearningLanguage {
        SimplifiedChinese(dictionary: StubDictionary(levelTable: levels))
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
               beyond: Bool = false, startLevel: StartLevel? = nil) async -> [String] {
        let session = PracticeSession(
            configuration: SessionConfiguration(length: 20, kinds: [.read], order: order, newPerDay: newPerDay, beyondDailyLimit: beyond),
            store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() }, startLevel: startLevel)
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

    func startLevel(_ level: Int?) -> StartLevel {
        let defaults = UserDefaults(suiteName: "startLevel-\(UUID())")!
        let start = StartLevel(defaults: defaults)
        if let level { start.level = level }
        return start
    }

    @Test func noChosenLevelStartsAtLevelOne() async throws {
        #expect(startLevel(nil).level == 1)
        try await seed(["一", "二", "三"])
        #expect(await asked(language(["一": 3, "二": 1, "三": 2]), startLevel: startLevel(nil)) == ["二", "三", "一"])
    }

    @Test func newWordsStartAtTheChosenLevelWithOneInFiveFromBelowLowestFirst() async throws {
        let texts = ["一", "二", "三", "四", "五", "六", "七", "八"].map { "词" + $0 }
        try await seed(texts + ["低一", "低二", "低三", "无"])
        var levels = ["低一": 1, "低二": 2, "低三": 1]
        for (i, t) in texts.enumerated() { levels[t] = 3 + i % 2 }
        // From level 3: the 5th and 10th new words are the lowest below, and the word beyond the list is last.
        let got = await asked(language(levels), startLevel: startLevel(3))
        let above = texts.filter { levels[$0] == 3 } + texts.filter { levels[$0] == 4 }
        #expect(got == Array(above[..<4]) + ["低一"] + Array(above[4...]) + ["低三", "无", "低二"], "\(got)")
    }

    @Test func belowWordsFillInWhenNoneIsLeftAtOrAboveTheChosenLevel() async throws {
        try await seed(["一", "二", "三"])
        #expect(await asked(language(["一": 3, "二": 1, "三": 2]), startLevel: startLevel(6)) == ["二", "三", "一"])
    }

    @Test func theGateChoosesItsNewWordsFromTheChosenLevel() async throws {
        try await seed(["一", "二", "三"])
        let preparer = GatePreparer(store: store, language: language(["一": 1, "二": 2, "三": 3]), clock: clock, monthSet: [],
                                    errors: .test, shuffle: { $0.sorted() }, startLevel: startLevel(2))
        let cards = await preparer.cards(count: 1)
        #expect(cards.count == 1)
        #expect(cards.first?.word == "二" || cards.first?.word == "三")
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
                                          store: store, language: lang, errors: .test, clock: clock, startLevel: startLevel(4))
            await session.start()
            #expect(levels[session.card?.word.text ?? ""] == 4, "the first card is not of the chosen level")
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
