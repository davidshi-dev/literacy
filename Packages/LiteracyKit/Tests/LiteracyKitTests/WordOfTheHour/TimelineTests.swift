import Foundation
import Testing
@testable import LiteracyKit

/// `count` distinct two-character Han words, standing in for a language's learning order.
enum HanWords {
    static func order(_ count: Int) -> [String] {
        (0..<count).map { String([Character(UnicodeScalar(0x4E00 + $0 / 100)!), Character(UnicodeScalar(0x4E00 + $0 % 100)!)]) }
    }
}

/// A sentence source that notes whether it was asked on the main thread.
final class RecordingSentences: SentenceSource, @unchecked Sendable {
    private let lock = NSLock()
    private var _askedOnMain = false
    var askedOnMain: Bool { lock.withLock { _askedOnMain } }
    func sentence(containing word: String) -> String? {
        if Thread.isMainThread { lock.withLock { _askedOnMain = true } }
        return "例\(word)"
    }
}

@MainActor
struct TimelineTests {
    static let day = Date(timeIntervalSince1970: 1_704_067_200) // 2024-01-01 00:00 UTC, a Monday
    let directory = FileManager.default.temporaryDirectory.appending(path: "timeline-\(UUID().uuidString)")
    let store: VocabularyStore
    let clock = FakeWallClock(TimelineTests.day.addingTimeInterval(12.5 * 3600))
    let hours = WordOfTheHourSettings(defaults: UserDefaults(suiteName: "timeline-\(UUID().uuidString)")!)
    let language: any LearningLanguage = SimplifiedChinese(dictionary: OrderedDictionary(order: HanWords.order(200)))

    init() throws {
        store = try VocabularyStore.inMemory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    var file: WordScheduleFile { WordScheduleFile(url: directory.appending(path: "wordofthehour.json")) }
    var pair: String { WordSchedule.key(language: "zh-Hans", native: "en") }

    /// Plays the set in its own order (no shuffle) unless a test gives a shuffle.
    func service(native: String = "en", sentences: (any SentenceSource)? = nil,
                 shuffle: @escaping @Sendable ([String]) -> [String] = { $0 }) -> WordOfTheHourService {
        WordOfTheHourService(file: file, store: store, language: language, native: native, clock: clock, hours: hours,
                             sentences: sentences, shuffle: shuffle)
    }

    /// Puts the first `count` words of the order in the To Learn list.
    func list(first count: Int) async throws {
        try await store.collect([Words.occasion(HanWords.order(200).prefix(count).map { Words.token($0) }, text: "listed")])
    }

    func at(_ hour: Double, day: Int = 0) -> Date { Self.day.addingTimeInterval((Double(day) * 24 + hour) * 3600) }
    func listed() async throws -> Set<String> { Set(try await store.entries(in: language, native: "en").map(\.text)) }

    @Test func theTimelineHoldsTheCurrentWordAndEachRemainingWakingHour() async throws {
        let timeline = try await service().timeline()
        #expect(timeline.map(\.date) == [clock.now] + (13...22).map { at(Double($0)) })
        let words = timeline.map(\.word.word)
        #expect(Set(words).count == words.count, "no word twice")
        #expect(words == Array(HanWords.order(200).prefix(11)), "the order, easiest first")
        let first = try #require(timeline.first)
        #expect(first.word.date == clock.now && first.word.reading == "p" && first.word.meaning == "d")
        // Asked again, or beside another timeline, it plans nothing new.
        async let a = service().timeline()
        async let b = service().timeline()
        let again = try await [a, b]
        #expect(again[0].map(\.word.id) == timeline.map(\.word.id) && again[1].map(\.word.id) == timeline.map(\.word.id))
        #expect(file.read().pairs[pair]?.entries.count == 11)
    }

    @Test func onceTodaysHoursAreOverTheTimelineHoldsTomorrowsFirstHour() async throws {
        clock.now = at(22.5)
        let timeline = try await service().timeline()
        #expect(timeline.map(\.date) == [clock.now, at(8, day: 1)])
    }

    @Test func exactlyOnTheLastHourThatHoursWordIsCurrentAndTomorrowsFirstFollows() async throws {
        clock.now = at(22)
        #expect(try await service().timeline().map(\.date) == [at(22), at(8, day: 1)])
    }

    @Test func outsideWakingHoursTheLastWordStaysAndNoEntryIsAdded() async throws {
        _ = try await service().timeline()
        clock.now = at(22.2)
        _ = try await service().timeline()
        let last = try #require(await service().current())
        let before = file.read().pairs[pair]?.entries.filter { $0.date <= at(22.2) }.count
        for hour in [23.5, 26.0, 31.5] { // 23:30, 02:00 and 07:30 the next day
            clock.now = at(hour)
            let timeline = try await service().timeline()
            #expect(timeline.first?.word.id == last.id && timeline.first?.date == clock.now)
            #expect(timeline.dropFirst().first?.date == at(8, day: 1), "the next word comes at the first waking hour")
            #expect(file.read().pairs[pair]?.entries.filter { $0.date <= clock.now }.count == before, "no entry for now")
        }
    }

    @Test func withNoWordShownYetOneIsMadeForNowEvenOutsideTheHours() async throws {
        clock.now = at(3)
        let timeline = try await service().timeline()
        #expect(timeline.map(\.date) == [at(3)] + (8...22).map { at(Double($0)) })
        #expect(timeline.first?.word.date == at(3))
    }

    @Test func nextCollectsWhatIsDueShowsADifferentWordAtOnceAndCollectsIt() async throws {
        let planned = try await service().timeline()
        clock.now = at(14.2)
        #expect(try await listed().isEmpty, "nothing is collected by planning")
        let shownNow = try #require(await service().current())
        let word = try #require(try await service().next())
        #expect(word.word != shownNow.word && word.date == clock.now)
        #expect(try await service().current()?.id == word.id)
        // The three words shown so far and the new one are in the list; the hours still to come are not.
        #expect(try await listed() == Set(planned.prefix(3).map(\.word.word) + [word.word]))
        // The hours planned later keep their words, and the next timeline carries on from the new word.
        let later = try await service().timeline()
        #expect(later.first?.word.id == word.id)
        #expect(later.dropFirst().map(\.word.id) == planned.dropFirst(3).map(\.word.id))
        #expect(file.read().pairs[pair]?.entries.filter { $0.date <= clock.now }.allSatisfy(\.collected) == true)
    }

    @Test func nextOnADayWithNoTimelineYetPlansOnlyThatWord() async throws {
        let word = try #require(try await service().next())
        #expect(word.collected == false && file.read().pairs[pair]?.entries.map(\.word) == [word.word])
        #expect(file.read().pairs[pair]?.entries.map(\.collected) == [true])
        #expect(try await listed() == [word.word])
    }

    @Test func nextWithNoWordLeftChangesNothing() async throws {
        let empty = WordOfTheHourService(file: file, store: store, language: SimplifiedChinese(dictionary: OrderedDictionary(order: [])),
                                         native: "en", clock: clock, hours: hours)
        #expect(try await empty.next() == nil)
        #expect(try await empty.timeline().isEmpty)
        #expect(file.read().pairs[pair]?.entries.isEmpty ?? true)
    }

    @Test func aChangeOfHoursDropsTheFutureAndTheNextTimelinePlansAgain() async throws {
        let planned = try await service().timeline()
        hours.lastHour = 18
        try await service().resetFuture()
        #expect(file.read().pairs[pair]?.entries.map(\.date) == [clock.now])
        let again = try await service().timeline()
        #expect(again.map(\.date) == [clock.now] + (13...18).map { at(Double($0)) })
        // The words never shown are chosen again, in the same order.
        #expect(again.map(\.word.word) == planned.prefix(7).map(\.word.word))
    }

    @Test func aChangeOfLanguagePairDropsTheFutureAndPlansForTheNewPair() async throws {
        let planned = try await service().timeline()
        try await service().resetFuture()
        let french = try await service(native: "fr").timeline()
        let other = WordSchedule.key(language: "zh-Hans", native: "fr")
        #expect(french.map(\.date) == planned.map(\.date), "planned afresh for the new pair, from now")
        #expect(file.read().pairs[pair]?.entries.map(\.date) == [clock.now], "the old pair keeps only what was shown")
        #expect(file.read().pairs[other]?.entries.count == french.count)
        #expect(file.read().pairs[other]?.set.count == 150 && file.read().pairs[pair]?.set.count == 150, "each pair has its own set")
        // Switching back plans the old pair's hours again.
        #expect(try await service().timeline().map(\.date) == planned.map(\.date))
    }

    @Test func collectingAloneNeverPlansAWord() async throws {
        try await service().collectDue()
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
    }

    @Test func theSentenceSourceFillsTheEntryAndRunsOffTheMainThread() async throws {
        let sentences = RecordingSentences()
        let word = try #require(try await service(sentences: sentences).next())
        #expect(word.sentence == "例\(word.word)")
        #expect(!sentences.askedOnMain)
        let sighting = try #require(try store.entry(for: word.word, language: "zh-Hans", native: "en")?.occasions.first)
        #expect(sighting.text == word.sentence)
    }

    @Test func theMonthsSetHoldsTheSettingsNumberOfUnlistedWordsInLevelOrder() async throws {
        hours.wordsPerMonth = 50
        try await list(first: 4)
        _ = try await service().timeline()
        let set = try #require(file.read().pairs[pair]).set.map(\.word)
        #expect(set == Array(HanWords.order(200)[4..<54]), "50 words, the order, none in the list")
        #expect(file.read().pairs[pair]?.month == "2024-1")
    }

    @Test func aSetMadeMidMonthIsCutToTheShareOfTheMonthLeftAndTheFirstTimelineOfAPairMakesIt() async throws {
        clock.now = at(12.5, day: 15) // 16 of January's 31 days are left, today included
        _ = try await service().timeline()
        #expect(file.read().pairs[pair]?.set.count == 78, "ceil(150 * 16 / 31)")
    }

    @Test func fewerWordsLeftThanTheSettingGivesWhatIsLeft() async throws {
        try await list(first: 190)
        _ = try await service().timeline()
        #expect(file.read().pairs[pair]?.set.map(\.word) == Array(HanWords.order(200)[190...]))
    }

    @Test func aChangedSettingAppliesFromTheNextMonth() async throws {
        _ = try await service().timeline()
        hours.wordsPerMonth = 50
        clock.now = at(12.5, day: 3)
        _ = try await service().timeline()
        #expect(file.read().pairs[pair]?.set.count == 150, "this month keeps its set")
        clock.now = at(12.5, day: 31) // 1 February
        _ = try await service().timeline()
        #expect(file.read().pairs[pair]?.set.count == 50 && file.read().pairs[pair]?.month == "2024-2")
    }

    @Test func theDeckPlaysEveryWordOnceBeforeAnyRepeatsThenShufflesAgainAndARepeatCollectsNothingNew() async throws {
        try await list(first: 150) // a set of 50
        let random = service(shuffle: { $0.shuffled() })
        var shown: [String] = []
        for _ in 0..<100 {
            clock.now += 60
            shown.append(try #require(try await random.next()).word)
        }
        let set = Set(try #require(file.read().pairs[pair]).set.map(\.word))
        #expect(set.count == 50 && Set(shown.prefix(50)) == set, "every word once before any repeat")
        #expect(Set(shown.suffix(50)) == set && Array(shown.suffix(50)) != Array(shown.prefix(50)), "shuffled again")
        #expect(zip(shown, shown.dropFirst()).allSatisfy { $0 != $1 }, "never the same word twice in a row")
        #expect(try await listed().count == 200, "the 150 listed and the set's 50, once each")
        #expect(try store.entry(for: shown[0], language: "zh-Hans", native: "en")?.occasions.count == 1, "a repeat adds no sighting")
    }

    @Test func aCollectedWordTheUserDeletesLeavesTheSetAndIsNotCollectedAgain() async throws {
        try await list(first: 150)
        let word = try #require(try await service(shuffle: { $0.shuffled() }).next())
        let sighting = try #require(try store.entry(for: word.word, language: "zh-Hans", native: "en")?.occasions.first)
        try store.removeOccasion(sighting.id)
        for _ in 0..<60 { // more than one pass of the 49 words left
            clock.now += 60
            #expect(try #require(try await service(shuffle: { $0.shuffled() }).next()).word != word.word)
        }
        #expect(try store.entry(for: word.word, language: "zh-Hans", native: "en") == nil)
        #expect(file.read().pairs[pair]?.set.count == 49)
    }

    @Test func aCollectedWordTheUserDeletesIsLeftOutOfLaterMonthsSets() async throws {
        hours.wordsPerMonth = 50
        let word = try #require(try await service().next())
        let sighting = try #require(try store.entry(for: word.word, language: "zh-Hans", native: "en")?.occasions.first)
        try store.removeOccasion(sighting.id)
        clock.now = at(12.5, day: 31) // 1 February
        _ = try await service().next()
        let pairSchedule = try #require(file.read().pairs[pair])
        #expect(pairSchedule.month == "2024-2" && pairSchedule.set.count == 50)
        #expect(!pairSchedule.set.contains { $0.word == word.word }, "not offered again")
        #expect(pairSchedule.deleted == [word.word])
    }

    @Test func aWordDeletedAfterTheNextMonthsSetWasMadeIsLeftOutOfTheMonthAfter() async throws {
        hours.wordsPerMonth = 50
        let word = try #require(try await service().next())
        clock.now = at(12.5, day: 31) // 1 February: its set is made while the word is still in the list
        _ = try await service().next()
        let sighting = try #require(try store.entry(for: word.word, language: "zh-Hans", native: "en")?.occasions.first)
        try store.removeOccasion(sighting.id)
        clock.now = at(12.5, day: 60) // 1 March
        _ = try await service().next()
        let pairSchedule = try #require(file.read().pairs[pair])
        #expect(pairSchedule.month == "2024-3" && !pairSchedule.set.contains { $0.word == word.word }, "not offered again")
        #expect(pairSchedule.deleted == [word.word])
    }

    /// The next control on a list of 5,000 words, in its worst case: the largest set (300) is made by the call, so
    /// every attempt starts from a schedule of an earlier month that lists all 5,000 words (so the deletion check
    /// looks every one up) and walks past the whole list; then collect, plan and collect again.
    @Test func latencyNextShowsItsWordWithinASecondOffTheMainThread() async throws {
        hours.wordsPerMonth = 300
        let real = try SimplifiedChinese.bundled()
        let first = real.learnableWords(after: 0, limit: 5_000, skipping: { _ in [] }).map(\.word)
        for chunk in stride(from: 0, to: first.count, by: 500) {
            try await store.collect([Words.occasion(Array(first[chunk..<chunk + 500]), text: "c\(chunk)")])
        }
        let seed = WordScheduleFile(url: directory.appending(path: "seed.json"))
        try seed.update { schedule in
            var pairSchedule = PairSchedule()
            let past = clock.now.addingTimeInterval(-40 * 86_400)
            let entries = first.map { ScheduledWord(id: UUID(), date: past, word: $0.text, reading: "", meaning: "", sentence: nil, collected: false) }
            for entry in entries { pairSchedule.plan(entry) }
            pairSchedule.markCollected(Set(entries.map(\.id)))
            schedule.pairs[pair] = pairSchedule
        }
        #expect(seed.read().pairs[pair]?.listed.count == first.count)
        let sentences = RecordingSentences()
        var shown: [String] = []
        let best = try await bestTime(within: .seconds(1)) {
            let url = directory.appending(path: "fresh-\(UUID().uuidString).json")
            try FileManager.default.copyItem(at: seed.url, to: url)
            let fresh = WordScheduleFile(url: url)
            let service = WordOfTheHourService(file: fresh, store: store, language: real, native: "en", clock: clock, hours: hours,
                                               sentences: sentences)
            shown.append(try #require(try await service.next()).word)
            #expect(fresh.read().pairs[WordSchedule.key(language: "zh-Hans", native: "en")]?.set.count == 300)
        }
        #expect(best < .seconds(1), "next took \(best)")
        #expect(Set(shown).count == shown.count && shown.allSatisfy { !first.map(\.text).contains($0) })
        #expect(await store.worker.mainThreadRuns == 0)
        #expect(!sentences.askedOnMain)
    }
}
