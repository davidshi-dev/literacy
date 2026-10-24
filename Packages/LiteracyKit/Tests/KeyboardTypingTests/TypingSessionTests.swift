import Foundation
import Testing
import KeyboardCommon
import LiteracyKit
@testable import KeyboardTyping

/// A decoder that answers from a table: the candidates for the letters left, and how many letters each
/// covers. Choosing one that covers only the start leaves the rest, as librime does.
final class FakeDecoder: ReadingDecoding, @unchecked Sendable {
    var candidates: [String: [String]] = [:]
    var covers: [String: Int] = [:]
    /// The preedit a real decoder shows for letters, with syllables split; the letters themselves when absent.
    var preedits: [String: String] = [:]
    private(set) var letters = ""
    private(set) var calls: [String] = []
    /// False once the engine has no session (its restarts failed).
    var isRunning = true

    private func state(committed: String? = nil) -> DecodedState {
        DecodedState(preedit: preedits[letters] ?? letters, candidates: candidates[letters] ?? [], committed: committed)
    }

    func type(_ text: String) -> DecodedState {
        calls.append("type \(text)")
        letters += text
        return state()
    }

    func backspace() -> DecodedState {
        calls.append("backspace")
        letters = String(letters.dropLast())
        return state()
    }

    func space() -> DecodedState { choose(0) }

    func choose(_ index: Int) -> DecodedState {
        calls.append("choose \(index)")
        guard let list = candidates[letters], list.indices.contains(index) else { return state() }
        let text = list[index]
        letters = String(letters.dropFirst(covers[text] ?? letters.count))
        return state(committed: text)
    }

    func reset() {
        calls.append("reset")
        letters = ""
    }
}

/// Captured words and sentences by their letters.
struct FakeCaptured: CapturedPhrases {
    var table: [String: [String]]
    func texts(forLetters letters: String) -> [String] { table[letters] ?? [] }
}

/// A translator that answers from a table.
final class FakeTranslator: TextTranslating, @unchecked Sendable {
    var answers: [String: String] = [:]
    private(set) var asked: [String] = []
    private let lock = NSLock()

    func translate(_ text: String) async throws -> String {
        lock.withLock { asked.append(text) }
        return answers[text] ?? ""
    }
}

/// A dictionary that reads three words, so a candidate can show its pinyin and what it means.
private struct ReadingDictionary: DictionaryLookup {
    func readings(for simplified: String) -> [Reading] {
        let table = ["你好": "nǐ hǎo", "你": "nǐ", "好": "hǎo"]
        let meanings = ["你": ["you", "(polite) you"], "好": ["good"], "你好": ["hello"]]
        return table[simplified].map { [Reading(pinyin: $0, pinyinPlain: "x", definitions: meanings[simplified] ?? ["d"])] } ?? []
    }
    func contains(_ simplified: String) -> Bool { !readings(for: simplified).isEmpty }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
}

/// Typing the learning language by its reading aid.
@MainActor
struct TypingSessionTests {
    let decoder = FakeDecoder()

    init() {
        decoder.candidates = [
            "n": ["你", "年"],
            "ni": ["你", "泥"],
            "nihao": ["你好", "你号"],
            "nihaoma": ["你好吗", "你好"],
            "ma": ["吗", "吗"],
            "niha": ["你哈"],
        ]
        decoder.covers = ["你好": 5, "你好吗": 7, "你好吗吗": 7]
    }

    func session() -> TypingSession {
        let session = TypingSession()
        session.attach(decoder: decoder)
        return session
    }

    @Test func lettersShowTheCompositionAndItsCandidatesAtOnce() {
        let session = session()
        session.type("n")
        session.type("i")
        #expect(session.composition == "ni")
        #expect(session.items.map(\.text) == ["你", "泥"])
    }

    /// A decoder whose engine died (restarts failed) is the engine-failed state: no decoder, the letters as typed.
    @Test func aDecoderThatStoppedRunningIsTreatedAsNoEngine() {
        let session = session()
        decoder.isRunning = false
        session.type("n")
        session.type("i")
        #expect(session.composition == "ni")
        #expect(session.items.isEmpty)
        #expect(!decoder.calls.contains { $0.hasPrefix("type") })
        #expect(session.returnKey() == .insert("ni"))
    }

    // With two or more syllables a single character is left out while a longer candidate exists.

    @Test func singleCharactersAreLeftOutOfAMultiSyllableInput() {
        decoder.candidates["nizhezhou"] = ["你这周", "你这走", "你", "呢"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        "nizhezhou".forEach { session.type(String($0)) }
        #expect(session.items.map(\.text) == ["你这周", "你这走"])
    }

    @Test func choosingAfterTheFilterInsertsTheItemTappedNotTheOneAtItsPosition() throws {
        decoder.candidates["nizhezhou"] = ["你", "你这周", "你这走"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        "nizhezhou".forEach { session.type(String($0)) }
        let item = try #require(session.items.first { $0.text == "你这走" })
        #expect(session.choose(item) == "你这走")
        #expect(decoder.calls.last == "choose 2")
    }

    @Test func singleCharactersStayWhenNothingLongerBeginsTheInput() {
        decoder.candidates["nizhe"] = ["你", "呢"]
        decoder.preedits["nizhe"] = "ni zhe"
        let session = session()
        "nizhe".forEach { session.type(String($0)) }
        #expect(session.items.map(\.text) == ["你", "呢"])
    }

    @Test func singleCharactersStayForOneSyllable() {
        let session = session()
        session.type("n"); session.type("i")
        #expect(session.items.map(\.text) == ["你", "泥"])
    }

    // Words and sentences captured in the app are candidates and come first.

    @Test func aCapturedPhraseForTheWholeInputIsOfferedFirstAndInsertedWithoutTheDecoder() throws {
        decoder.candidates["nizhezhou"] = ["你这走", "你这州"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        session.attach(captured: FakeCaptured(table: ["nizhezhou": ["你这周"]]))
        "nizhezhou".forEach { session.type(String($0)) }
        #expect(session.items.map(\.text) == ["你这周", "你这走", "你这州"])
        #expect(session.choose(session.items[0]) == "你这周")
        #expect(session.composition.isEmpty)
        #expect(session.items.isEmpty)
        #expect(decoder.letters.isEmpty)
    }

    @Test func aCapturedPhraseArrivingAfterTheLettersWereTypedIsOfferedWithoutAnotherKey() {
        decoder.candidates["nizhezhou"] = ["你这走", "你这州"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        "nizhezhou".forEach { session.type(String($0)) }
        #expect(session.items.map(\.text) == ["你这走", "你这州"])
        session.attach(captured: FakeCaptured(table: ["nizhezhou": ["你这周"]]))
        #expect(session.items.prefix(3).map(\.text) == ["你这周", "你这走", "你这州"])
    }

    @Test func spaceInsertsACapturedPhraseWhenItIsFirst() {
        decoder.candidates["nizhezhou"] = ["你这走"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        session.attach(captured: FakeCaptured(table: ["nizhezhou": ["你这周"]]))
        "nizhezhou".forEach { session.type(String($0)) }
        #expect(session.space() == .insert("你这周"))
        #expect(session.composition.isEmpty)
    }

    @Test func aCapturedPhraseForTheStartOfTheInputKeepsTheRestOfTheLetters() throws {
        decoder.candidates["nizhezhoumangma"] = ["你这走忙吗"]
        decoder.preedits["nizhezhoumangma"] = "ni zhe zhou mang ma"
        decoder.candidates["mangma"] = ["忙吗"]
        decoder.preedits["mangma"] = "mang ma"
        let session = session()
        session.attach(captured: FakeCaptured(table: ["nizhezhou": ["你这周"]]))
        "nizhezhoumangma".forEach { session.type(String($0)) }
        #expect(session.items.first?.text == "你这周")
        #expect(session.choose(session.items[0]) == "你这周")
        #expect(session.composition == "mang ma")
        #expect(session.items.map(\.text) == ["忙吗"])
    }

    @Test func aCapturedSingleSyllableIsNotOfferedForTheStartOfALongerInput() {
        decoder.candidates["nizhezhou"] = ["你这走", "你这州"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        session.attach(captured: FakeCaptured(table: ["ni": ["你"]]))
        "nizhezhou".forEach { session.type(String($0)) }
        #expect(session.items.map(\.text) == ["你这走", "你这州"])
    }

    @Test func choosingADecoderCandidateStillWorksWithCapturedPhrasesInFront() throws {
        decoder.candidates["nizhezhou"] = ["你这走", "你这州"]
        decoder.preedits["nizhezhou"] = "ni zhe zhou"
        let session = session()
        session.attach(captured: FakeCaptured(table: ["nizhezhou": ["你这周"]]))
        "nizhezhou".forEach { session.type(String($0)) }
        let item = try #require(session.items.first { $0.text == "你这州" })
        #expect(session.choose(item) == "你这州")
        #expect(decoder.calls.last == "choose 1")
    }

    @Test func spaceInsertsTheFirstCandidateAndClearsTheBar() {
        let session = session()
        "nihao".forEach { session.type(String($0)) }
        #expect(session.space() == .insert("你好"))
        #expect(session.composition.isEmpty)
        #expect(session.items.isEmpty)
    }

    @Test func spaceWithNothingTypedIsAnOrdinarySpace() {
        #expect(session().space() == .insert(" "))
    }

    @Test func returnInsertsTheLettersAsTypedAndClears() {
        let session = session()
        session.type("n"); session.type("i")
        #expect(session.returnKey() == .insert("ni"))
        #expect(session.composition.isEmpty)
        #expect(decoder.calls.last == "reset")
        #expect(session.returnKey() == .insert("\n"))
    }

    @Test func choosingTheStartOfTheInputInsertsItAndKeepsTheRest() throws {
        let session = session()
        "nihaoma".forEach { session.type(String($0)) }
        let item = try #require(session.items.first { $0.text == "你好" })
        #expect(session.choose(item) == "你好")
        #expect(session.composition == "ma")
        #expect(session.items.map(\.text) == ["吗", "吗"])
    }

    @Test func choosingTheWholeInputInsertsItAndEmptiesTheBar() throws {
        let session = session()
        "nihaoma".forEach { session.type(String($0)) }
        #expect(session.choose(session.items[0]) == "你好吗")
        #expect(session.composition.isEmpty)
    }

    @Test func aStaleItemIsNotInserted() {
        let session = session()
        session.type("n"); session.type("i")
        let stale = session.items[0]
        session.type("h")  // the list changes
        #expect(session.choose(stale) == "")
        #expect(!decoder.calls.contains { $0.hasPrefix("choose") })
    }

    @Test func deleteRemovesALetterThenDeletesFromTheField() {
        let session = session()
        session.type("n"); session.type("i")
        #expect(session.backspace() == nil)
        #expect(session.composition == "n")
        #expect(session.backspace() == nil)
        #expect(session.backspace() == .deleteBackward)
    }

    @Test func punctuationWithNothingTypedIsTheLanguagesMarkAndDigitsGoStraightIn() {
        let session = session()
        session.attach(language: SimplifiedChinese(dictionary: ReadingDictionary()))
        #expect(session.symbol(".") == [.insert("。")])
        #expect(session.symbol("?") == [.insert("？")])
        #expect(session.symbol("7") == [.insert("7")])
        #expect(session.symbol("-") == [.insert("-")])
    }

    @Test func punctuationAfterLettersInsertsTheFirstCandidateThenTheMark() {
        let session = session()
        session.attach(language: SimplifiedChinese(dictionary: ReadingDictionary()))
        "nihao".forEach { session.type(String($0)) }
        #expect(session.symbol(",") == [.insert("你好"), .insert("，")])
        #expect(session.composition.isEmpty)
    }

    @Test func anApostropheWhileTypingSplitsASyllable() {
        let session = session()
        session.type("n")
        #expect(session.symbol("'").isEmpty)
        #expect(decoder.calls.last == "type '")
    }

    @Test func lettersThatAreNotPinyinAreTheOnlyCandidate() {
        let session = session()
        session.type("x"); session.type("y")
        #expect(session.items.map(\.text) == ["xy"])
        #expect(session.choose(session.items[0]) == "xy")
        #expect(session.composition.isEmpty)
    }

    @Test func lettersTypedBeforeTheEngineLoadsAreReplayedWhenItArrives() {
        let session = TypingSession()
        session.type("n"); session.type("i")
        #expect(session.composition == "ni")
        session.attach(decoder: decoder)
        #expect(session.items.map(\.text) == ["你", "泥"])
        #expect(decoder.calls == ["reset", "type ni"], "the engine starts clean, then gets what was typed")
    }

    @Test func spaceBeforeTheEngineLoadsInsertsWhatWasTyped() {
        let session = TypingSession()
        session.type("n"); session.type("i")
        #expect(session.space() == .insert("ni"))
        #expect(session.composition.isEmpty)
    }

    @Test func shiftedLettersAreTypedAsLowercase() {
        let session = session()
        session.type("N")
        #expect(session.composition == "n")
    }

    @Test func resetClearsTheBar() {
        let session = session()
        session.type("n")
        session.reset()
        #expect(session.composition.isEmpty)
        #expect(session.items.isEmpty)
    }

    @Test func typingNeverCollectsOrNotices() {
        let session = session()
        session.type("n")
        _ = session.choose(session.items[0])
        #expect(session.lastCollection == nil)
        #expect(session.notice == nil)
        #expect(!session.isWorking)
    }

    @Test func candidatesGainTheirReadingOnceItsKnown() async throws {
        let session = session()
        session.attach(language: SimplifiedChinese(dictionary: ReadingDictionary()))
        "nihao".forEach { session.type(String($0)) }
        #expect(session.items.map(\.text) == ["你好", "你号"])
        #expect(session.items[0].reading == nil, "the candidates show first, their reading follows")
        await session.pendingReadings?.value
        #expect(session.items[0].reading == "nǐ hǎo")
    }

    // MARK: Meaning (so the user knows what they typed makes sense)

    @Test func aSingleWordCandidateGainsItsMeaningAndAllItsDefinitions() async {
        let session = session()
        session.attach(language: SimplifiedChinese(dictionary: ReadingDictionary()))
        session.type("n"); session.type("i")
        #expect(session.items[0].gloss == nil, "the candidates show first, their meaning follows")
        await session.pendingReadings?.value
        #expect(session.items[0].text == "你")
        #expect(session.items[0].gloss == "you")
        #expect(session.items[0].definitions == ["you", "(polite) you"])
    }

    @Test func theBestCandidateGainsATranslationAfterThePause() async {
        let translator = FakeTranslator()
        translator.answers = ["你好": "hello there"]
        let session = TypingSession(debounce: .milliseconds(5))
        session.attach(decoder: decoder)
        session.attach(language: SimplifiedChinese(dictionary: ReadingDictionary()))
        session.attach(translator: translator)
        "nihao".forEach { session.type(String($0)) }
        await session.pendingReadings?.value
        await session.pendingTranslation?.value
        #expect(session.items[0].text == "你好")
        #expect(session.items[0].gloss == "hello there")
        #expect(translator.asked == ["你好"], "only the best candidate is translated unasked")
    }

    @Test func aTranslationForLettersThatChangedIsNotShown() async {
        let translator = FakeTranslator()
        translator.answers = ["你好": "hello there"]
        let session = TypingSession(debounce: .milliseconds(30))
        session.attach(decoder: decoder)
        session.attach(translator: translator)
        "nihao".forEach { session.type(String($0)) }
        session.type("m")  // niha + o + m: no candidate any more
        await session.pendingTranslation?.value
        #expect(session.items.allSatisfy { $0.gloss == nil })
    }

    @Test func explainGivesDefinitionsThenTranslatesWhenThereAreNone() async {
        let translator = FakeTranslator()
        translator.answers = ["你好吗": "how are you"]
        let session = TypingSession()
        session.attach(decoder: decoder)
        session.attach(language: SimplifiedChinese(dictionary: ReadingDictionary()))
        session.attach(translator: translator)
        let word = BarItem(text: "你", reading: nil, gloss: "you", definitions: ["you", "(polite) you"], familiarity: nil)
        #expect(await session.explain(word) == ["you", "(polite) you"])
        let phrase = BarItem(text: "你好吗", reading: nil, gloss: nil, definitions: [], familiarity: nil)
        #expect(await session.explain(phrase) == ["how are you"])
        #expect(await session.explain(phrase) == ["how are you"])
        #expect(translator.asked == ["你好吗"], "asked once, then remembered")
    }

    @Test func explainIsEmptyWithoutATranslator() async {
        let phrase = BarItem(text: "你好吗", reading: nil, gloss: nil, definitions: [], familiarity: nil)
        #expect(await session().explain(phrase).isEmpty)
    }

    /// The engine outlives the keyboard's view (it is shared by every new session), so a session that attaches it
    /// must not inherit the letters the last session left in it: they would show in the bar as typed twice.
    @Test func anEngineWithLeftoverLettersStartsCleanWhenAttached() {
        decoder.candidates["nini"] = ["你你"]
        _ = decoder.type("ni")  // left by an earlier session
        let session = TypingSession()
        session.attach(decoder: decoder)
        #expect(session.composition.isEmpty)
        session.type("n"); session.type("i")
        #expect(session.composition == "ni", "not \"nini\"")
        #expect(session.items.map(\.text) == ["你", "泥"])
    }

    @Test func attachingTheSameEngineAgainKeepsWhatWasTyped() {
        let session = session()
        session.type("n"); session.type("i")
        session.attach(decoder: decoder)  // the keyboard does this each time it appears
        #expect(session.composition == "ni")
        #expect(session.items.map(\.text) == ["你", "泥"])
    }
}
