import Foundation
import Testing
@testable import LiteracyKit

/// 013 Story 1: the turn loop, held judgements, commands with undo, added words with the tutor's sentence.
@MainActor
struct ConversationSessionTests {
    let store: VocabularyStore
    let language = try! SimplifiedChinese.bundled()
    let clock = FakeWallClock()

    init() throws { store = try VocabularyStore.inMemory() }

    private func session(_ script: [TutorTurn]) -> (ConversationSession, FakeTutorModel) {
        let model = FakeTutorModel(script)
        return (ConversationSession(model: model, store: store, language: language, errors: .test, clock: clock), model)
    }

    /// Words that are due: answered wrong a week ago.
    private func dueWords(_ texts: [String]) async throws {
        try await store.collect([Words.occasion(texts.map { Words.token($0) })], language: language, native: "en")
        for text in texts {
            let id = try #require(try store.entry(for: text)).persistentModelID
            let word = try #require(try await store.word(id: id))
            _ = try await store.record(PracticeAnswerInput(word: word, kind: .read, correct: true, at: clock.now.addingTimeInterval(-86_400 * 400), startLevel: nil))
        }
    }

    @Test func theTutorSpeaksFirstWithDueWordsCappedAtTenAndFilledWithCommonWords() async throws {
        let (s, model) = session([TutorTurn(line: "你好!")])
        await s.start()
        #expect(s.lines == [.init(fromTutor: true, text: "你好!")])
        #expect(s.words.count == ConversationSession.maxWords)       // no stored words: all common
        #expect(model.requests.first?.userSaid == nil)
        #expect(model.requests.first?.level == .beginner)
        #expect(model.ranOnMain == [false])                          // generation never runs on the main thread
    }

    @Test func aFocusWordIsAmongTheWordsFirstAndNotRepeated() async throws {
        try await dueWords(["苹果"])
        try await store.collect([Words.occasion([Words.token("水")])], language: language, native: "en")   // collected, never answered: not due
        let (s, model) = session([TutorTurn(line: "a")])
        await s.start(focus: "水")
        #expect(model.requests.first?.topic == "水")                 // no topic typed: the word is the topic
        #expect(s.words.first?.text == "水")
        #expect(s.words.filter { $0.text == "水" }.count == 1)
        #expect(s.words.count == ConversationSession.maxWords)
        #expect(s.words.contains { $0.text == "苹果" })
    }

    @Test func theTargetAndTopicAreKeptAndProgressRunsToOneWithoutEndingTheTalk() async throws {
        let (s, model) = session([TutorTurn(line: "a")])
        await s.start(topic: "  food ")
        #expect(model.requests.first?.topic == "food")
        #expect(s.progress(at: clock.now) == 0)
        #expect(s.progress(at: clock.now.addingTimeInterval(150)) == 0.5)
        #expect(s.progress(at: clock.now.addingTimeInterval(9_000)) == 1)
        #expect(!s.finished)
        let (t, other) = session([TutorTurn(line: "a")])
        await t.start(topic: "   ")
        #expect(other.requests.first?.topic == nil)                  // empty: the tutor chooses
        #expect(t.targetMinutes == 5)
    }

    @Test func dueWordsComeFirstAndTheLevelFollowsTheirFamiliarity() async throws {
        try await dueWords(["河", "水"])
        let (s, model) = session([TutorTurn(line: "a")])
        await s.start()
        let asked = try #require(model.requests.first).words
        #expect(Set(asked.prefix(2)) == ["河", "水"])
        #expect(ConversationSession.level(of: [PracticeWord(entryID: try #require(s.words.first?.entryID), text: "x", readings: [], familiarity: .confident)]) == .advanced)
    }

    @Test func judgementsAreHeldFlippedAndOnlySavedWhenAskedAndOnlyForDueWords() async throws {
        try await dueWords(["河"])
        let (s, _) = session([TutorTurn(line: "a"),
                              TutorTurn(line: "b", judgements: [.init(word: "河", right: true), .init(word: "不在", right: true)])])
        await s.start()
        await s.send("河")
        #expect(s.judgements.map(\.word) == ["河"])
        s.flip("河")
        #expect(s.judgements.first?.right == false)
        let before = try #require(try store.entry(for: "河")?.run)
        #expect(before == 1)                                          // nothing written during the talk
        await s.saveAnswers()
        #expect(try store.entry(for: "河")?.run == 0)                 // the flipped (wrong) answer was saved
        await s.saveAnswers()
        #expect(try store.entry(for: "河")?.run == 0)                 // once
    }

    @Test func commandsAreToldFromRepliesShownAsDoneAndUndone() async throws {
        let (s, _) = session([TutorTurn(line: "a"), TutorTurn(line: "b", userTurn: .slower), TutorTurn(line: "c", userTurn: .showText)])
        await s.start()
        await s.send("慢一点"); await s.send("show")
        #expect(s.slower && s.textShown && !s.finished)
        #expect(s.done.map(\.command) == [.slower, .showText])
        await s.undo(s.done[0])
        #expect(!s.slower && s.textShown)
        #expect(s.done.map(\.command) == [.showText])
    }

    @Test func aSpokenEndAndTheEndButtonBothFinishAndKeepTalkingReturns() async throws {
        let (s, model) = session([TutorTurn(line: "a"), TutorTurn(line: "d", userTurn: .end), TutorTurn(line: "e")])
        await s.start()
        await s.send("结束")
        #expect(s.finished && s.done.isEmpty)
        await s.resume()
        #expect(!s.finished)
        s.run(.end)                                                    // the End button
        #expect(s.finished && s.done.isEmpty)
        #expect(model.requests.count == 2)
    }

    @Test func keepTalkingAsksAgainForATurnTheEndDropped() async throws {
        let (s, model) = session([TutorTurn(line: "a"), TutorTurn(line: "b")])
        await s.start()
        let gate = AsyncStream<Void>.makeStream()
        model.hold = { for await _ in gate.stream { break } }
        let turn = Task { await s.send("嗯") }
        let start = ContinuousClock.now
        while model.requests.count < 2, ContinuousClock.now - start < .seconds(5) { await Task.yield() }
        #expect(model.requests.count == 2, "the turn did not reach the model within 5 s")
        s.finish()
        gate.continuation.yield()
        await turn.value
        #expect(s.lines.map(\.text) == ["a", "嗯"])
        model.hold = nil
        await s.resume()
        #expect(s.lines.map(\.text) == ["a", "嗯", "b"])
    }

    @Test func keepTalkingBeforeTheDroppedCallReturnsAnswersOnce() async throws {
        let (s, model) = session([TutorTurn(line: "a"), TutorTurn(line: "b"), TutorTurn(line: "c")])
        await s.start()
        let gate = AsyncStream<Void>.makeStream()
        model.hold = { for await _ in gate.stream { break } }
        let turn = Task { await s.send("嗯") }
        let start = ContinuousClock.now
        while model.requests.count < 2, ContinuousClock.now - start < .seconds(5) { await Task.yield() }
        #expect(model.requests.count == 2, "the turn did not reach the model within 5 s")
        s.finish()
        let again = Task { await s.resume() }
        while model.requests.count < 3, ContinuousClock.now - start < .seconds(10) { await Task.yield() }
        gate.continuation.yield()
        gate.continuation.yield()
        await turn.value
        await again.value
        #expect(s.lines.filter(\.fromTutor).count == 2)
    }

    @Test func aControlButtonDoesWhatItsSpokenCommandDoesAndUndoReversesIt() async {
        let (s, model) = session([TutorTurn(line: "a")])
        await s.start()
        s.run(.slower); s.run(.showText)
        #expect(s.slower && s.textShown)
        #expect(s.done.map(\.command) == [.slower, .showText])
        #expect(model.requests.count == 1)   // no model turn: a button is not a reply
        await s.undo(s.done[1])
        #expect(!s.textShown && s.slower)
    }

    @Test func addThisWithAWordTakesItWithTheSentenceItWasHeardInAndUndoRemovesIt() async throws {
        let (s, _) = session([TutorTurn(line: "我喜欢苹果。"), TutorTurn(line: "好", userTurn: .addThis, addWord: "苹果")])
        await s.start()
        await s.send("add 苹果")
        let entry = try #require(try store.entry(for: "苹果"))
        let sighting = try #require(entry.occasions.first)
        #expect(sighting.text == "我喜欢苹果。" && sighting.origin == .conversation)
        await s.undo(try #require(s.done.first))
        #expect(try store.entry(for: "苹果") == nil)
    }

    @Test func addThisWithNoWordOffersTheNewWordsOfTheLastLineAndATapAddsOneWithThatSentence() async throws {
        try await store.collect([Words.occasion([Words.token("水")])], language: language, native: "en")
        let (s, _) = session([TutorTurn(line: "我喜欢苹果。"), TutorTurn(line: "好", userTurn: .addThis)])
        await s.start()
        await s.send("add this")
        #expect(!s.offered.isEmpty && !s.offered.contains("水"))
        #expect(await store.worker.mainThreadRuns == 0)             // the lookup ran off the main thread
        let word = try #require(s.offered.first)
        await s.add(word)
        #expect(try store.entry(for: word)?.occasions.first?.text == "我喜欢苹果。")
    }

    @Test func newWordsFromEveryTutorLineAreHeldWithTheirSentenceAndAddingOneKeepsIt() async throws {
        try await store.collect([Words.occasion([Words.token("喜欢")])], language: language, native: "en")   // already in To Learn
        let (s, _) = session([TutorTurn(line: "我喜欢苹果。"), TutorTurn(line: "你喜欢水吗?")])
        await s.start()
        await s.send("好")
        let words = s.newWords.map(\.word)
        #expect(!words.contains("喜欢"), "a listed word is not new")
        #expect(s.newWords.first { $0.word == "苹果" }?.sentence == "我喜欢苹果。", "from the first line, not only the last")
        #expect(s.newWords.first { $0.word == "水" }?.sentence == "你喜欢水吗?")
        await s.add("苹果", in: "我喜欢苹果。")
        #expect(!s.newWords.contains { $0.word == "苹果" })
        #expect(try store.entry(for: "苹果")?.occasions.first?.text == "我喜欢苹果。")
    }

    @Test func aReplySentWhileTheTutorIsAnsweringIsNotASecondTurn() async throws {
        let (s, model) = session([TutorTurn(line: "a"), TutorTurn(line: "b"), TutorTurn(line: "c")])
        await s.start()
        let gate = AsyncStream<Void>.makeStream()
        model.hold = { for await _ in gate.stream { break } }
        let first = Task { await s.send("嗯") }
        let start = ContinuousClock.now
        while model.requests.count < 2, ContinuousClock.now - start < .seconds(5) { await Task.yield() }
        #expect(model.requests.count == 2, "the turn did not reach the model within 5 s")
        #expect(s.busy)
        let second = Task { await s.send("再") }                     // typed while the tutor is answering
        for _ in 0..<200 { await Task.yield() }
        #expect(model.requests.count == 2)
        #expect(s.lines.map(\.text) == ["a", "嗯"])
        gate.continuation.yield()
        gate.continuation.yield()                                    // lets an old second turn finish too
        await first.value
        await second.value
        #expect(s.lines.map(\.text) == ["a", "嗯", "b"])
        #expect(!s.busy)
    }

    @Test func finishDropsALaterTurn() async throws {
        let (s, model) = session([TutorTurn(line: "你好")])
        await s.start()
        s.finish()
        await s.send("嗯")
        #expect(s.lines.count == 1 && model.requests.count == 1)
    }

    @Test func aModelFailureKeepsWhatIsShownAndSaysSo() async throws {
        let (s, model) = session([TutorTurn(line: "你好")])
        await s.start()
        model.failure = CocoaError(.fileReadUnknown)
        await s.send("嗯")
        #expect(s.failed && s.lines.count == 2)
    }
}

@MainActor
@Suite struct ConversationTurnTakingTests {
    let store: VocabularyStore
    init() throws { store = try VocabularyStore.inMemory() }

    private func started(_ script: [TutorTurn]) async -> ConversationSession {
        let s = ConversationSession(model: FakeTutorModel(script), store: store, language: try! SimplifiedChinese.bundled(), errors: .test)
        await s.start()
        return s
    }

    /// Waits at most 5 s for the microphone to open.
    private func opens(_ s: ConversationSession) async {
        let start = ContinuousClock.now
        while !s.listening, ContinuousClock.now - start < .seconds(5) { await Task.yield() }
        #expect(s.listening, "the microphone did not open within 5 s")
    }

    @Test func theMicrophoneOpensOnlyAfterTheTutorStopsSpeakingAndTheReplyIsSent() async {
        let s = await started([TutorTurn(line: "你好!"), TutorTurn(line: "好")])
        let listener = FakeSpeechListener(["我好"])
        var openedWhileSpeaking: Int?
        await s.takeTurn(speak: { _ in openedWhileSpeaking = listener.opened }, listener: listener)
        #expect(openedWhileSpeaking == 0 && listener.opened == 1)
        #expect(s.lines.map(\.text) == ["你好!", "我好", "好"] && !s.listening)
    }

    @Test func aRefusedMicrophoneStillHearsTheTutorSpeakAndSendsNothing() async {
        let s = await started([TutorTurn(line: "你好!"), TutorTurn(line: "好")])
        var spoken: [String] = []
        await s.takeTurn(speak: { spoken.append($0) }, listener: RefusedSpeechListener())
        #expect(spoken == ["你好!"] && s.lines.map(\.text) == ["你好!"] && !s.listening)
    }

    @Test func typingClosesAnOpenMicrophoneAndIsTheOnlyReplySent() async {
        let s = await started([TutorTurn(line: "你好!"), TutorTurn(line: "好")])
        let listener = FakeSpeechListener([nil])
        let turn = Task { await s.takeTurn(speak: { _ in }, listener: listener) }
        await opens(s)
        await s.send("打字")
        await turn.value
        #expect(listener.closedByCancel == 1 && !s.listening)
        #expect(s.lines.map(\.text) == ["你好!", "打字", "好"])
    }

    @Test func silenceSendsNothingAndLeavingClosesTheMicrophone() async {
        let s = await started([TutorTurn(line: "你好!")])
        let listener = FakeSpeechListener([nil])
        let turn = Task { await s.takeTurn(speak: { _ in }, listener: listener) }
        await opens(s)
        turn.cancel()
        await turn.value
        #expect(listener.closedByCancel == 1 && !s.listening && s.lines.count == 1)
    }
}
