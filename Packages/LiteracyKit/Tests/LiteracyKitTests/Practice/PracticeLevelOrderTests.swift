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
        // From level 3: the 5th and 10th new words are the lowest below, and the word beyond the list comes before the last below word.
        let got = await asked(language(levels), startLevel: startLevel(3))
        let above = texts.filter { levels[$0] == 3 } + texts.filter { levels[$0] == 4 }
        #expect(got == Array(above[..<4]) + ["低一"] + Array(above[4...]) + ["低三", "无", "低二"], "\(got)")
    }

    @Test func belowWordsFillInWhenNoneIsLeftAtOrAboveTheChosenLevel() async throws {
        try await seed(["一", "二", "三"])
        #expect(await asked(language(["一": 3, "二": 1, "三": 2]), startLevel: startLevel(6)) == ["二", "三", "一"])
    }

    /// Six words at level 3 and two below it (庚 lowest), all new.
    func seedWithTwoBelow() async throws -> [String: Int] {
        let above = ["甲", "乙", "丙", "丁", "戊", "己"]
        try await seed(above + ["庚", "辛"])
        var levels = ["庚": 1, "辛": 2]
        for t in above { levels[t] = 3 }
        return levels
    }

    @Test func theFifthNewWordOverallComesFromBelowWhateverEachCallsLimit() async throws {
        let lang = language(try await seedWithTwoBelow())
        let start = startLevel(3)
        var entered: [String] = []
        for length in [1, 2, 1, 1, 2, 1] {   // calls of limit 1 and 2: 8 words in all
            let session = PracticeSession(
                configuration: SessionConfiguration(length: length, kinds: [.read], newPerDay: length, beyondDailyLimit: true),
                store: store, language: lang, errors: .test, clock: clock, shuffle: { $0.sorted() }, startLevel: start)
            await session.start()
            while session.state == .asking, let card = session.card {
                entered.append(card.word.text)
                session.reveal()
                await session.grade(knew: true)
                await session.advance()
            }
        }
        #expect(entered == ["甲", "乙", "丙", "丁", "庚", "戊", "己", "辛"], "\(entered)")
        #expect(start.entered == 8)
    }

    @Test func choosingWithoutAnsweringLeavesTheCountAndAFirstAnswerRaisesItByOne() async throws {
        let lang = language(try await seedWithTwoBelow())
        let start = startLevel(3)
        let session = PracticeSession(
            configuration: SessionConfiguration(length: 3, kinds: [.read], newPerDay: 3, beyondDailyLimit: true),
            store: store, language: lang, errors: .test, clock: clock, shuffle: { $0.sorted() }, startLevel: start)
        await session.start()
        await session.start()
        let preparer = GatePreparer(store: store, language: lang, clock: clock, monthSet: [],
                                    errors: .test, shuffle: { $0.sorted() }, startLevel: start)
        _ = await preparer.cards(count: 3)
        _ = await preparer.cards(count: 3)
        #expect(start.entered == 0)
        session.reveal()
        await session.grade(knew: true)
        #expect(start.entered == 1)
        await session.advance()
        session.reveal()
        await session.grade(knew: true)
        #expect(start.entered == 2)
    }

    @Test func aBelowWordIsThe5thEnteredAcrossPracticeAndGateAnswers() async throws {
        let lang = language(try await seedWithTwoBelow())
        let start = startLevel(3)
        func practise(_ length: Int) async -> [String] {
            let session = PracticeSession(
                configuration: SessionConfiguration(length: length, kinds: [.read], newPerDay: length, beyondDailyLimit: true),
                store: store, language: lang, errors: .test, clock: clock, shuffle: { $0.sorted() }, startLevel: start)
            await session.start()
            var texts: [String] = []
            while session.state == .asking, let card = session.card {
                texts.append(card.word.text)
                session.reveal()
                await session.grade(knew: true)
                await session.advance()
            }
            return texts
        }
        var entered = await practise(2)
        let gate = Gate(defaults: UserDefaults(suiteName: "gate-\(UUID())")!, clock: clock, lockFile: nil)
        let preparer = GatePreparer(store: store, language: lang, clock: clock, monthSet: [],
                                    errors: .test, shuffle: { $0.sorted() }, startLevel: start)
        gate.refill(with: await preparer.cards(count: 2))
        gate.refill(with: await preparer.cards(count: 2))   // a refill counts nothing
        #expect(start.entered == 2)
        for _ in 0..<2 {
            let card = try #require(gate.shield(for: "a")?.card)
            if !entered.contains(card.word) { entered.append(card.word) }   // one word asked twice enters once
            _ = gate.answer(yes: card.showsRightMeaning, for: "a")
        }
        await gate.recordPractice(in: store, errors: .test, startLevel: start)
        #expect(start.entered == 3)   // 甲乙 and 丙, asked twice
        entered += await practise(2)
        #expect(entered.count == 5 && entered[4] == "庚", "\(entered)")
        #expect(start.entered == 5)
    }

    @Test func theGateChoosesItsNewWordsFromTheChosenLevelWithOneInFiveFromBelow() async throws {
        let lang = language(try await seedWithTwoBelow())
        let preparer = GatePreparer(store: store, language: lang, clock: clock, monthSet: [],
                                    errors: .test, shuffle: { $0.sorted() }, startLevel: startLevel(3))
        let cards = await preparer.cards(count: 5)
        // Cards need a meaning to ask about, so some words give none; the rest are from the chosen level and 庚 only.
        let words = Set(cards.map(\.word))
        #expect(words.contains("庚") && !words.contains("辛") && words.isSubset(of: ["甲", "乙", "丙", "丁", "庚"]), "\(words)")
    }

    @Test func theAlarmsSessionTakesNewWordsFromTheChosenLevel() async throws {
        let lang = language(try await seedWithTwoBelow())
        let challenge = AlarmChallenge(store: store, language: lang, errors: .test, clock: clock, shuffle: { $0.sorted() },
                                       startLevel: startLevel(3))
        await challenge.start()
        #expect(challenge.session.card?.word.text == "甲")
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

    // Story 4: themes take turns with the level order.

    func themed(_ levels: [String: Int], _ themes: [String: [String]]) -> any LearningLanguage {
        SimplifiedChinese(dictionary: StubDictionary(levelTable: levels, themeTable: themes))
    }

    func themedStart(_ themes: [String]) -> StartLevel {
        let start = startLevel(nil)
        start.themes = themes
        return start
    }

    @Test func everyThreeNewWordsInARowHoldOneFromEachSourceAndAWordIsPickedOnce() async throws {
        let texts = ["一", "二", "三", "四", "五", "六", "七", "八", "九"]
        try await seed(texts)
        // Level order: 一 二 三 ...; food: 七 八 (level 7 and 6); travel: 八 九 (八 is in both, taken once; food then passes).
        let levels = Dictionary(uniqueKeysWithValues: texts.enumerated().map { ($1, $0 + 1) })
        let lang = themed(levels, ["七": ["food"], "八": ["food", "travel"], "九": ["travel"]])
        let got = await asked(lang, startLevel: themedStart(["food", "travel"]))
        #expect(got == ["一", "七", "八", "二", "九", "三", "四", "五", "六"], "\(got)")
        #expect(Set(got).count == got.count)
    }

    @Test func aThemeWithNoWordWaitingPassesItsTurn() async throws {
        try await seed(["一", "二", "三", "四"])
        let lang = themed(["一": 1, "二": 2, "三": 3, "四": 4], ["四": ["food"]])
        let got = await asked(lang, startLevel: themedStart(["food", "travel"]))
        #expect(got == ["一", "四", "二", "三"], "\(got)")
    }

    @Test func withinAThemeWordsFollowTheLevelOrder() async throws {
        try await seed(["一", "二", "三", "四"])
        let lang = themed(["一": 1, "二": 2, "三": 3, "四": 4], ["四": ["food"], "三": ["food"]])
        let got = await asked(lang, startLevel: themedStart(["food"]))
        #expect(got.starts(with: ["一", "三", "二", "四"]), "\(got)")
    }

    @Test func aThemeStartsAtTheChosenLevelAndEveryFifthNewWordComesFromBelow() async throws {
        let texts = ["一", "二", "三", "四", "五", "六", "七", "八"]
        try await seed(texts)
        let levels = Dictionary(uniqueKeysWithValues: texts.enumerated().map { ($1, $0 + 1) })
        let lang = themed(levels, ["一": ["food"], "二": ["food"], "五": ["food"], "六": ["food"]])
        let start = themedStart(["food"])
        start.level = 4
        let got = await asked(lang, startLevel: start)
        // Level turn 四, food turn 五 (not 一), level 六?, ...: the 4th, then the 5th word entering is from below.
        #expect(got.prefix(3) == ["四", "五", "六"], "\(got)")
        #expect(got[3] == "一" && got[4] == "二", "the food turn has no word at 4+ left, so gives its lowest below; the 5th is from below: \(got)")
    }

    @Test func latencyFirstCardWithThemesOn5000WordsIsQuickAndOffTheMainThread() async throws {
        try store.seed(5_000, language: "zh-Hans", native: "en")
        let levels = Dictionary(uniqueKeysWithValues: (0..<5_000).map { ("测试\($0)", 1 + $0 % 7) })
        let themes = Dictionary(uniqueKeysWithValues: (0..<5_000).map { ("测试\($0)", ["t\($0 % 3)", "u"]) })
        let lang = themed(levels, themes)
        let took = await bestTime(within: .milliseconds(500)) {
            let session = PracticeSession(configuration: SessionConfiguration(length: 20, kinds: [.read], newPerDay: 10),
                                          store: store, language: lang, errors: .test, clock: clock,
                                          startLevel: themedStart(["t0", "t1", "u"]))
            await session.start()
            #expect(session.card != nil)
        }
        #expect(took < .milliseconds(500), "first card took \(took)")
        #expect(await store.worker.mainThreadRuns == 0)
    }
}
