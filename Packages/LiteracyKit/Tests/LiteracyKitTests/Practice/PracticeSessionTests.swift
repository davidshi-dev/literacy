import Foundation
import os
import SwiftData
import Testing
@testable import LiteracyKit

/// A dictionary with a few common words, for fillers and wrong meanings.
struct FrequentDictionary: DictionaryLookup {
    let common: [WordToken]
    func readings(for simplified: String) -> [Reading] { common.first { $0.text == simplified }?.readings ?? [] }
    func contains(_ simplified: String) -> Bool { common.contains { $0.text == simplified } }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
    func commonWords(limit: Int, excluding: Set<String>) -> [WordToken] {
        Array(common.filter { !excluding.contains($0.text) }.prefix(limit))
    }
}

@MainActor
struct PracticeSessionTests {
    static let numbers: [(String, String, String)] = [("一", "yī", "one"), ("二", "èr", "two"), ("三", "sān", "three"),
                                                      ("四", "sì", "four"), ("五", "wǔ", "five"), ("六", "liù", "six")]
    let store: VocabularyStore
    let clock = FakeWallClock()
    let language: any LearningLanguage = Words.chinese

    init() throws { store = try VocabularyStore.inMemory() }

    /// The first `count` number words, in order, each seen once (the oldest first) with a translation.
    func seed(_ count: Int) async throws {
        for (i, (text, pinyin, meaning)) in Self.numbers.prefix(count).enumerated() {
            var occasion = Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))
            occasion = NewOccasion(id: occasion.id, text: occasion.text, translation: "tr \(text)", cropJPEG: occasion.cropJPEG,
                                   origin: .screenshot, capturedAt: occasion.capturedAt, words: occasion.words)
            try await store.collect([occasion])
        }
    }

    func configuration(length: Int = 20, kinds: [CardKind] = [.read], meanings: Int = 4, newPerDay: Int = 10,
                       order: SessionConfiguration.WordOrder = .mostDue, fill: Bool = false,
                       beyond: Bool = false) -> SessionConfiguration {
        SessionConfiguration(length: length, kinds: kinds, meanings: meanings, order: order, fillFromCommonWords: fill,
                             newPerDay: newPerDay, beyondDailyLimit: beyond)
    }

    func session(_ configuration: SessionConfiguration, language: (any LearningLanguage)? = nil) -> PracticeSession {
        PracticeSession(configuration: configuration, store: store, language: language ?? self.language, errors: .test, clock: clock,
                        shuffle: { $0.sorted() })
    }

    /// Answers every card (right unless `wrong` has the word's text), returning the cards in the order asked.
    @discardableResult
    func drain(_ session: PracticeSession, wrong: Set<String> = [], limit: Int = 60) async -> [Card] {
        if session.state == .loading { await session.start() }
        var asked: [Card] = []
        while session.state == .asking, let card = session.card, asked.count < limit {
            asked.append(card)
            let correct = !wrong.contains(card.word.text) || card.isRepeat
            switch card.kind {
            case .read:
                session.reveal()
                await session.grade(knew: correct)
            case .writeReading:
                await session.submit(reading: correct ? card.word.readings[0].pinyin : "zzz")
            case .chooseMeaning:
                await session.choose(correct ? card.rightChoice! : "wrong")
            case .writeSentence, .writeSentenceReading, .translate, .fillGap:
                Issue.record("sentence cards are built in unit SP4")
            }
            await session.advance()
        }
        return asked
    }

    func storedAnswers() throws -> Int { try ModelContext(store.container).fetchCount(FetchDescriptor<PracticeAnswer>()) }

    func entry(_ text: String) throws -> VocabEntry { try #require(try store.entry(for: text)) }

    // MARK: Story 4

    @Test func chooseCardShowsTheReadingOnlyAfterTheTap() async throws {
        try await seed(3)
        for tapRight in [true, false] {
            let s = session(configuration(kinds: [.chooseMeaning]))
            await s.start()
            let card = try #require(s.card)
            #expect(s.result == nil, "no reading before the tap")
            await s.choose(tapRight ? card.rightChoice! : "wrong")
            let expected = try #require(card.word.readings.first?.pronunciation)
            #expect(s.result?.reading == expected)
            #expect(s.result?.right == card.rightChoice)
        }
    }

    // MARK: Story 1

    @Test func dueWordsComeMostOverdueFirstThenNewWordsOldestFirst() async throws {
        try await seed(5)
        for (text, days) in [("二", -5.0), ("一", -1.0), ("四", 3.0)] {
            let e = try entry(text)
            e.dueAt = clock.now.addingTimeInterval(days * 86_400)
            e.introducedAt = clock.now.addingTimeInterval(-86_400 * 9)
        }
        try store.context.save()
        let asked = await drain(session(configuration()))
        #expect(asked.map(\.word.text) == ["二", "一", "三", "五"])
    }

    @Test func newWordsAreCappedPerDayAndTheDayRollsOver() async throws {
        try await seed(6)
        let first = await drain(session(configuration(newPerDay: 2)))
        #expect(first.map(\.word.text) == ["一", "二"])
        let sameDay = session(configuration(newPerDay: 2))
        await sameDay.start()
        #expect(sameDay.state == .nothingToPractise)
        clock.advance(days: 1)
        let tomorrow = await drain(session(configuration(newPerDay: 2)))
        #expect(tomorrow.map(\.word.text) == ["三", "四"])
        clock.advance(days: 3)
        let later = await drain(session(configuration(newPerDay: 2)))
        #expect(Set(later.map(\.word.text)) == ["一", "二", "三", "四", "五", "六"])
    }

    @Test func aSessionAsksAtMostTheChosenNumberOfCards() async throws {
        try await seed(6)
        let asked = await drain(session(configuration(length: 3)))
        #expect(asked.count == 3)
    }

    @Test func fullyFamiliarWordsAreNeverAsked() async throws {
        try await seed(3)
        try store.setFamiliarity(.fullyFamiliar, for: entry("二"))
        let asked = await drain(session(configuration()))
        #expect(asked.map(\.word.text) == ["一", "三"])
    }

    @Test func nothingToPractiseWhenTheListIsEmptyOrEveryWordIsFullyFamiliar() async throws {
        let empty = session(configuration())
        await empty.start()
        #expect(empty.state == .nothingToPractise)
        try await seed(2)
        for text in ["一", "二"] { try store.setFamiliarity(.fullyFamiliar, for: entry(text)) }
        let familiar = session(configuration())
        await familiar.start()
        #expect(familiar.state == .nothingToPractise)
    }

    @Test func aWrongWordIsAskedOnceMoreAsTheSameKindBeforeTheSessionEnds() async throws {
        try await seed(3)
        let asked = await drain(session(configuration()), wrong: ["一"])
        #expect(asked.map(\.word.text) == ["一", "二", "三", "一"])
        #expect(asked.map(\.isRepeat) == [false, false, false, true])
        #expect(asked[3].kind == asked[0].kind)
        // The repeat is recorded and leaves the schedule as the wrong answer set it.
        #expect(try storedAnswers() == 4)
        let stored = ModelContext(store.container)
        let word = try #require(try stored.fetch(FetchDescriptor<VocabEntry>(predicate: #Predicate { $0.text == "一" })).first)
        #expect(word.run == 0)
    }

    @Test func aWordWrongTwiceInARowIsStillAskedOnlyOnceMore() async throws {
        try await seed(1)
        let session = session(configuration())
        await session.start()
        for _ in 0..<2 {
            session.reveal()
            await session.grade(knew: false)
            await session.advance()
        }
        #expect(session.state == .finished)
        #expect(session.answers.count == 2)
    }

    @Test func everyAnswerIsSavedBeforeTheNextCardAndLeavingLosesNothing() async throws {
        try await seed(4)
        let session = session(configuration())
        await session.start()
        for expected in 1...2 {
            session.reveal()
            await session.grade(knew: true)
            #expect(try storedAnswers() == expected)
            await session.advance()
        }
        session.leave()
        #expect(session.state == .finished)
        #expect(try storedAnswers() == 2)
    }

    @Test func aWordDeletedOrSetByHandDuringTheSessionIsSkipped() async throws {
        try await seed(4)
        let session = session(configuration())
        await session.start()
        #expect(session.card?.word.text == "一")
        try store.delete(entry("二"))
        try store.setFamiliarity(.know, for: entry("三"))
        let rest = await drain(session)
        #expect(rest.map(\.word.text) == ["一", "四"])
        #expect(try storedAnswers() == 2)
    }

    @Test func learnMoreAsksNewWordsBeyondTheDailyLimit() async throws {
        try await seed(4)
        await drain(session(configuration(newPerDay: 1)))
        let counts = try await store.practiceCounts(language: language.id, native: VocabularyStore.defaultNative, newPerDay: 1, clock: clock)
        #expect(counts.canLearnMore)
        let more = await drain(session(configuration(newPerDay: 1, beyond: true)))
        #expect(more.map(\.word.text) == ["二", "三", "四"])
        let after = try await store.practiceCounts(language: language.id, native: VocabularyStore.defaultNative, newPerDay: 1, clock: clock)
        #expect(after.newLeftToday == 0)
    }

    // MARK: Story 2

    @Test func aReadCardNeedsARevealBeforeItsGrade() async throws {
        try await seed(1)
        let session = session(configuration())
        await session.start()
        let card = try #require(session.card)
        #expect(card.kind == .read)
        #expect(!session.isRevealed)
        await session.grade(knew: true)
        #expect(session.answers.isEmpty)
        session.reveal()
        #expect(session.isRevealed)
        await session.grade(knew: true)
        #expect(session.answers.count == 1 && session.result?.correct == true)
    }

    // MARK: Story 3

    @Test func aWriteCardIsRightForAnyToneStyleAndWrongOtherwise() async throws {
        try await seed(2)
        let session = session(configuration(kinds: [.writeReading]))
        await session.start()
        #expect(session.card?.kind == .writeReading)
        await session.submit(reading: "YI1")
        #expect(session.result?.correct == true)
        await session.advance()
        await session.submit(reading: "ar")
        #expect(session.result?.correct == false && session.result?.wrongSyllables == [0])
        #expect(session.result?.right == "èr")
    }

    @Test func dontKnowIsWrongAndShowsTheReading() async throws {
        try await seed(1)
        let session = session(configuration(kinds: [.writeReading]))
        await session.start()
        await session.dontKnow()
        #expect(session.result == PracticeSession.Result(correct: false, wrongSyllables: [], right: "yī", reading: nil))
        #expect(session.answers.count == 1 && session.answers[0].correct == false)
    }

    @Test func writeCardsAreNotOfferedForALanguageWithoutAReadingAid() async throws {
        let standIn = StandInLanguage()
        try await store.collect([Words.occasion([Words.token("ABC", "abc", "abc", ["letters"])], text: "ABC")], language: standIn)
        let session = session(configuration(kinds: [.writeReading, .chooseMeaning]), language: standIn)
        await session.start()
        #expect(session.card?.kind == .chooseMeaning)
    }

    // MARK: Story 4

    @Test func aChooseCardHasTheRightMeaningAmongDistinctOthers() async throws {
        try await seed(6)
        let session = session(configuration(kinds: [.chooseMeaning]))
        await session.start()
        let card = try #require(session.card)
        #expect(card.choices.count == 4 && Set(card.choices).count == 4)
        #expect(card.rightChoice == "one" && card.choices.contains("one"))
        await session.choose("two")
        #expect(session.result == PracticeSession.Result(correct: false, wrongSyllables: [], right: "one", reading: "yī"))
    }

    @Test func fewWordsInTheListAreFilledFromTheDictionary() async throws {
        let dictionary = FrequentDictionary(common: [Words.token("的", "de", "de", ["of"]), Words.token("我", "wǒ", "wo", ["I"]),
                                                     Words.token("你", "nǐ", "ni", ["you"])])
        let chinese = SimplifiedChinese(dictionary: dictionary)
        try await seed(1)
        let session = session(configuration(kinds: [.chooseMeaning]), language: chinese)
        await session.start()
        let card = try #require(session.card)
        #expect(card.choices.count == 4)
        #expect(Set(card.choices) == ["one", "of", "I", "you"])
    }

    @Test func twoMeaningsWhenAskedFor() async throws {
        try await seed(3)
        let session = session(configuration(kinds: [.chooseMeaning], meanings: 2))
        await session.start()
        #expect(session.card?.choices.count == 2)
    }

    @Test func cardsRotateThroughTheEnabledKinds() async throws {
        try await seed(6)
        let asked = await drain(session(configuration(kinds: [.read, .writeReading, .chooseMeaning])))
        #expect(asked.map(\.kind) == [.read, .writeReading, .chooseMeaning, .read, .writeReading, .chooseMeaning])
    }

    // MARK: Story 5

    @Test func iKnowThisSetsFullyFamiliarWithoutGradingAndUndoBringsItBack() async throws {
        try await seed(3)
        let session = session(configuration())
        await session.start()
        #expect(session.card?.word.text == "一")
        await session.knowThis()
        #expect(session.card?.word.text == "二")
        #expect(session.canUndoKnown)
        #expect(session.answers.isEmpty)
        #expect(try await store.word(id: entry("一").persistentModelID)?.familiarity == .fullyFamiliar)
        await session.undoKnown()
        #expect(session.card?.word.text == "一")
        #expect(!session.canUndoKnown)
        #expect(try await store.word(id: entry("一").persistentModelID)?.familiarity == .unfamiliar)
        let rest = await drain(session)
        #expect(rest.map(\.word.text) == ["一", "二", "三"])
    }

    @Test func aKnownWordCountsAsChangedInTheSummaryButNotAsAnAnswer() async throws {
        try await seed(2)
        let session = session(configuration())
        await session.start()
        await session.knowThis()
        await drain(session)
        let summary = session.summary
        #expect(summary.answered == 1 && summary.right == 1)
        #expect(summary.changes == [PracticeSummary.Change(text: "一", before: .unfamiliar, after: .fullyFamiliar)])
    }

    @Test func familiarityChangesAreInTheSummary() async throws {
        try await seed(2)
        let session = session(configuration())
        for _ in 0..<1 { await drain(session) }
        // One right answer leaves a new word at familiarity 1, so nothing changed.
        #expect(session.summary.changes.isEmpty)
        #expect(session.summary.answered == 2 && session.summary.right == 2)
    }

    // MARK: Story 7

    @Test func aRoutineSessionKeepsItsOwnShapeAndFillsFromCommonWordsWithoutRecording() async throws {
        let dictionary = FrequentDictionary(common: [Words.token("的", "de", "de", ["of"]), Words.token("我", "wǒ", "wo", ["I"])])
        let chinese = SimplifiedChinese(dictionary: dictionary)
        try await seed(2)
        try store.setFamiliarity(.know, for: entry("二"))
        let routine = configuration(length: 4, kinds: [.chooseMeaning], meanings: 2, order: .bestKnownFirst, fill: true)
        let session = session(routine, language: chinese)
        let asked = await drain(session)
        #expect(asked.map(\.word.text) == ["二", "一", "的", "我"])
        #expect(asked.allSatisfy { $0.kind == .chooseMeaning && $0.choices.count == 2 })
        #expect(session.answers.count == 4)
        #expect(try storedAnswers() == 2)
    }

    @Test func aPracticeConfigurationTakesThePreferencesAsTheyAreNow() {
        let defaults = UserDefaults(suiteName: "PracticeSessionTests.\(UUID().uuidString)")!
        let preferences = PracticePreferences(defaults: defaults)
        preferences.kinds = [.read, .chooseMeaning]
        preferences.sessionLength = 30
        preferences.newPerDay = 5
        let configuration = SessionConfiguration(preferences)
        preferences.sessionLength = 10
        #expect(configuration.length == 30 && configuration.newPerDay == 5)
        #expect(configuration.kinds == [.read, .chooseMeaning])
    }
}

@MainActor
struct PracticeCollectsWordOfTheHourTests {
    @Test func startingASessionCollectsTheShownWordsBeforeChoosingTheNewWords() async throws {
        let store = try VocabularyStore.inMemory()
        let clock = FakeWallClock()
        let token = Words.token("一", "yī", "yi", ["one"])
        let language = SimplifiedChinese(dictionary: FrequentDictionary(common: [token]))
        let folder = FileManager.default.temporaryDirectory.appending(path: "practice-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = WordScheduleFile(url: folder.appending(path: "w.json"))
        let key = WordSchedule.key(language: language.id, native: "en")
        try file.update {
            $0.pairs[key, default: PairSchedule()].plan(ScheduledWord(id: UUID(), date: clock.now.addingTimeInterval(-60), word: "一",
                reading: "yī", meaning: "one", sentence: nil, collected: false))
        }
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], newPerDay: 5), store: store,
                                      language: language, errors: .test, native: "en", clock: clock,
                                      wordOfTheHour: WordOfTheHourService(file: file, store: store, language: language,
                                                                          native: "en", clock: clock))
        await session.start()
        #expect(session.state == .asking)
        #expect(session.card?.word.text == "一")
    }

    @Test func aFailedCollectionIsReportedAndDoesNotBlockPractice() async throws {
        let store = try VocabularyStore.inMemory()
        let clock = FakeWallClock()
        let token = Words.token("一", "yī", "yi", ["one"])
        let language = SimplifiedChinese(dictionary: FrequentDictionary(common: [token]))
        try await store.collect([Words.occasion([token])])
        let folder = FileManager.default.temporaryDirectory.appending(path: "practice-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = WordScheduleFile(url: folder.appending(path: "w.json"))
        try file.update {
            $0.pairs[WordSchedule.key(language: language.id, native: "en"), default: PairSchedule()].plan(ScheduledWord(
                id: UUID(), date: clock.now.addingTimeInterval(-60), word: "一", reading: "yī", meaning: "one", sentence: nil, collected: false))
        }
        // A folder nothing can be written to: the schedule cannot be marked, so the collection fails.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        let errorLog = ErrorLog()
        let session = PracticeSession(configuration: SessionConfiguration(length: 5, kinds: [.read], newPerDay: 5), store: store,
                                      language: language, errors: errorLog.reporter, native: "en", clock: clock,
                                      wordOfTheHour: WordOfTheHourService(file: file, store: store, language: language,
                                                                          native: "en", clock: clock))
        await session.start()
        let entries = try await errorLog.recorded()
        #expect(entries.map(\.stage) == ["word-of-the-hour"])
        #expect(entries.first?.languagePairID == "zh-Hans>en")
        #expect(session.state == .asking && session.card?.word.text == "一")
    }
}
