import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

@MainActor
struct AlarmChallengeTests {
    let store: VocabularyStore
    let clock = FakeWallClock()
    let dictionary = FrequentDictionary(common: PracticeSessionTests.numbers.map { Words.token($0.0, $0.1, $0.1, [$0.2]) })

    var language: any LearningLanguage { SimplifiedChinese(dictionary: dictionary) }

    init() throws { store = try VocabularyStore.inMemory() }

    func challenge(seed: Int = 6) async throws -> AlarmChallenge {
        for (i, (text, pinyin, meaning)) in PracticeSessionTests.numbers.prefix(seed).enumerated() {
            try await store.collect([Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))])
        }
        let challenge = AlarmChallenge(store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
        await challenge.start()
        return challenge
    }

    /// Issue #67: Answer, a launch and the scene becoming active can all ask for the start at once; the first card
    /// must be shown once and stay.
    @Test func concurrentStartsShowTheFirstCardOnce() async throws {
        for (i, (text, pinyin, meaning)) in PracticeSessionTests.numbers.prefix(6).enumerated() {
            try await store.collect([Words.occasion([Words.token(text, pinyin, pinyin, [meaning])], text: "passage \(text)", at: 1_000 + Double(i))])
        }
        let challenge = AlarmChallenge(store: store, language: language, errors: .test, clock: clock, shuffle: { $0.sorted() })
        let changes = Changes()
        changes.watch(challenge)
        async let first: Void = challenge.start()
        async let second: Void = challenge.start()
        _ = await (first, second)
        await Task.yield()
        #expect(challenge.session.card != nil)
        #expect(changes.count == 1)
    }

    @MainActor final class Changes {
        var count = 0
        func watch(_ challenge: AlarmChallenge) {
            withObservationTracking({ _ = challenge.session.card }, onChange: { [self] in
                Task { @MainActor in count += 1; watch(challenge) }
            })
        }
    }

    /// Answers the card on screen right or wrong, then moves on.
    func answer(_ challenge: AlarmChallenge, right: Bool) async {
        guard let card = challenge.session.card else { Issue.record("no card on screen"); return }
        switch card.kind {
        case .writeReading: await challenge.submit(reading: right ? card.word.readings[0].pinyin : "zzz")
        case .chooseMeaning: await challenge.choose(right ? card.rightChoice! : "wrong")
        case .read, .writeSentence, .writeSentenceReading, .translate:
            Issue.record("an alarm never asks a \(card.kind) card")
        case .fillGap: await challenge.submit(gap: right ? card.word.text : "zzz")
        }
        await challenge.advance()
    }

    @Test func needsFiveRightAnswersAndAWrongOneDoesNotCount() async throws {
        let challenge = try await challenge()
        #expect(challenge.needed == 5)
        await answer(challenge, right: false)
        #expect(challenge.needed == 5)
        for expected in [4, 3, 2, 1, 0] {
            await answer(challenge, right: true)
            #expect(challenge.needed == expected)
        }
        #expect(challenge.isMet)
        #expect(challenge.answered == 6 && challenge.right == 5)
    }

    /// Three words at familiarity 2 met in one good sentence, so step 0's rotation (write, choose, fill the gap) reaches a gap card.
    func gapChallenge() async throws -> (AlarmChallenge, SentenceFixture) {
        let fixture = try SentenceFixture()
        let tokens = [Words.today, Words.weather, Words.token("好", "hǎo", "hao", ["good"])]
        let text = "今天天气好。"
        let sighting = Words.occasion(tokens, text: text, at: 10)
        try await fixture.store.collect([NewOccasion(id: sighting.id, text: text, translation: nil, cropJPEG: nil, origin: .screenshot,
                                                     capturedAt: sighting.capturedAt, words: tokens)])
        for token in tokens { try fixture.store.setFamiliarity(.recognize, for: try #require(try fixture.store.entry(for: token.text))) }
        let challenge = AlarmChallenge(store: fixture.store, language: try fixture.language(), errors: .test, clock: fixture.clock,
                                       shuffle: { $0.sorted() })
        await challenge.start()
        return (challenge, fixture)
    }

    /// Answers right until the card on screen is a fill the gap; false when none came in the first six cards.
    func reachGap(_ challenge: AlarmChallenge) async -> Bool {
        for _ in 0..<6 {
            if challenge.session.card?.kind == .fillGap { return true }
            await answer(challenge, right: true)
        }
        return challenge.session.card?.kind == .fillGap
    }

    @Test func aRightGapAnswerCountsTowardTheChallenge() async throws {
        let (challenge, _) = try await gapChallenge()
        #expect(await reachGap(challenge), "step 0 asks a fill the gap")
        let (needed, answered, right) = (challenge.needed, challenge.answered, challenge.right)
        let card = try #require(challenge.session.card)
        await challenge.submit(gap: card.word.text)
        #expect(challenge.needed == needed - 1 && challenge.answered == answered + 1 && challenge.right == right + 1)
    }

    @Test func aWrongGapAnswerIsAnsweredButDoesNotCount() async throws {
        let (challenge, _) = try await gapChallenge()
        #expect(await reachGap(challenge))
        let (needed, answered, right) = (challenge.needed, challenge.answered, challenge.right)
        await challenge.submit(gap: "zzz")
        #expect(challenge.needed == needed && challenge.answered == answered + 1 && challenge.right == right)
    }

    @Test func eachSnoozeAdds5Cards() async throws {
        let challenge = try await challenge()
        challenge.snooze()
        challenge.snooze()
        #expect(challenge.needed == 15 && challenge.snoozes == 2 && challenge.added == 10)
        for _ in 0..<15 { await answer(challenge, right: true) }
        #expect(challenge.isMet)
    }

    @Test func answersAreRecordedThroughTheSession() async throws {
        let challenge = try await challenge()
        await answer(challenge, right: true)
        await answer(challenge, right: false)
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<PracticeAnswer>()) == 2)
    }

    @Test func aChosenMeaningShowsTheWordsReadingInTheAlarmToo() async throws {
        let challenge = try await challenge()
        var card = try #require(challenge.session.card)
        while card.kind != .chooseMeaning { await answer(challenge, right: true); card = try #require(challenge.session.card) }
        #expect(challenge.session.result == nil)
        await challenge.choose(card.rightChoice!)
        #expect(challenge.session.result?.reading == card.word.readings.first?.pronunciation)
        #expect(challenge.session.result?.reading != nil)
    }

    @Test func onlyCheckedCardsAreAsked() async throws {
        let challenge = try await challenge()
        var kinds = Set<CardKind>()
        for _ in 0..<8 {
            kinds.insert(challenge.session.card!.kind)
            await answer(challenge, right: true)
            if challenge.isMet { break }
        }
        #expect(!kinds.contains(.read) && !kinds.isEmpty)
    }

    @Test func threeWrongInARowMakeCardsEasierOneStepAtATime() async throws {
        let challenge = try await challenge()
        for _ in 0..<2 { await answer(challenge, right: false) }
        await answer(challenge, right: true)
        await answer(challenge, right: false)
        #expect(challenge.step == 0, "a right answer resets the streak")
        for _ in 0..<2 { await answer(challenge, right: false) }
        #expect(challenge.step == 1)
        #expect(challenge.session.card?.kind == .chooseMeaning)
        await answer(challenge, right: true)
        #expect(challenge.step == 1, "a right answer keeps the step")
        for _ in 0..<3 { await answer(challenge, right: false) }
        #expect(challenge.step == 2)
        for _ in 0..<3 { await answer(challenge, right: false) }
        #expect(challenge.step == 3)
        #expect(challenge.session.card?.choices.count == 2)
        for _ in 0..<3 { await answer(challenge, right: false) }
        #expect(challenge.step == 3, "there is no step past the easiest")
    }

    @Test func eachStepIsAConfigurationOfCheckedKindsFilledFromCommonWords() {
        let steps = (0...3).map(AlarmChallenge.configuration(step:))
        #expect(steps.allSatisfy { !$0.kinds.contains(.read) && $0.fillFromCommonWords })
        #expect(steps.map(\.kinds) == [[.writeReading, .chooseMeaning, .fillGap], [.chooseMeaning], [.chooseMeaning], [.chooseMeaning]])
        #expect(steps.allSatisfy { $0.kinds.allSatisfy(\.isChecked) }, "no self-graded sentence kind in a routine")
        #expect(steps.map(\.order) == [.mostDue, .mostDue, .bestKnownFirst, .bestKnownFirst])
        #expect(steps.map(\.meanings) == [4, 4, 4, 2])
    }

    @Test func aShortListIsFilledFromCommonWords() async throws {
        let challenge = AlarmChallenge(store: store, language: language, errors: .test, clock: clock,
                                       shuffle: { $0.sorted() })
        await challenge.start()
        #expect(challenge.session.state == .asking)
        #expect(challenge.session.card?.word.entryID == nil)
    }

    @Test func aSessionThatRunsOutIsReplacedUntilMet() async throws {
        // 1 word of the list + 5 common words make 6 cards; 1 snooze needs 10 right answers.
        let challenge = try await challenge(seed: 1)
        challenge.snooze()
        let first = challenge.session
        for _ in 0..<10 { await answer(challenge, right: true) }
        #expect(challenge.isMet && challenge.right == 10)
        #expect(challenge.session !== first, "the first session ran out and a new one was started")
    }

    // MARK: Story 2 target

    @Test func theFirstCardIsReadyWithinASecondAndChoosingItNeverRunsOnTheMainThread() async throws {
        let challenge = try await challenge(seed: 6)
        let ms = try #require(challenge.firstCardMs, "start reports how long the first card took")
        #expect(challenge.session.card != nil && ms < 1_000, "the first card took \(ms) ms")
        await answer(challenge, right: true)
        #expect(await store.worker.mainThreadRuns == 0, "the challenge ran store work on the main thread")
    }

    // MARK: Story 4 target

    /// Chance that a random answer is right on a step: write cards are never right, choose cards 1 in `meanings`.
    func chance(step: Int) -> Double {
        let configuration = AlarmChallenge.configuration(step: step)
        let each = configuration.kinds.map { $0 == .chooseMeaning ? 1.0 / Double(configuration.meanings) : 0 }
        return each.reduce(0, +) / Double(each.count)
    }

    @Test func aRandomAnswererMeetsTheChallengeWithin30AnswersInNinetyFivePercentOfRuns() {
        var generator = SplitMix(seed: 12)
        var within = 0
        for _ in 0..<1_000 {
            var progress = ChallengeProgress()
            var answers = 0
            while !progress.isMet, answers < 30 {
                progress.record(correct: Double.random(in: 0..<1, using: &generator) < chance(step: progress.step))
                answers += 1
            }
            if progress.isMet { within += 1 }
        }
        #expect(within >= 950, "\(within) of 1000 met within 30 answers")
    }

    /// Issue #86: a failed action on an alarm card is recorded like a capture's error, not dropped.
    @Test func aFailedDeleteOnACardIsRecordedAsAnErrorEvent() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alarm-delete-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "store.sqlite")
        let seeded = try VocabularyStore.local(at: url)
        for (i, text) in ["今天天气很好。", "天气很好。"].enumerated() {
            try await seeded.collect([Words.occasion([Words.weather], text: text, at: 10 + Double(i))])
        }
        let errorLog = ErrorLog()
        let challenge = AlarmChallenge(store: try .readOnly(at: url), language: try HintTests().language(bank: []), errors: errorLog.reporter, clock: clock,
                                       shuffle: { $0.sorted() })
        await challenge.start()
        let card = try #require(challenge.session.card)
        _ = try #require(await challenge.session.hint(for: card))
        #expect(await challenge.session.deleteHint(for: card) == false)
        let entries = try await errorLog.recorded()
        #expect(entries.map(\.stage) == ["deleteSentence"])
        #expect(entries.first?.appVersion == "1.2")
    }
}
