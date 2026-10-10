import Foundation
import Testing
import KeyboardCommon
import KeyboardSearch
import KeyboardTyping
import LiteracyKit
@testable import KeyboardKit

/// A decoder with fixed answers: "ni" offers 你 and 泥.
final class StubDecoder: ReadingDecoding, @unchecked Sendable {
    private var letters = ""
    func type(_ text: String) -> DecodedState { letters += text; return state() }
    func backspace() -> DecodedState { letters = String(letters.dropLast()); return state() }
    func space() -> DecodedState { choose(0) }
    func choose(_ index: Int) -> DecodedState {
        let text = letters == "ni" ? ["你", "泥"][index] : letters
        letters = ""
        return DecodedState(preedit: "", candidates: [], committed: text)
    }
    func reset() { letters = "" }
    private func state() -> DecodedState {
        DecodedState(preedit: letters, candidates: letters == "ni" ? ["你", "泥"] : [], committed: nil)
    }
}

private enum Languages {
    static func chinese() -> SimplifiedChinese { SimplifiedChinese(dictionary: EmptyDictionary()) }
}

private struct EmptyDictionary: DictionaryLookup {
    func readings(for simplified: String) -> [Reading] { [] }
    func contains(_ simplified: String) -> Bool { false }
    func words(meaning: String, limit: Int) -> [WordToken] { [] }
}

/// 004-keyboard-translate-and-capture US1, US2: typing by default, search on a held space bar.
@MainActor
struct KeyboardControllerTests {
    func controller() -> KeyboardController {
        let controller = KeyboardController(search: SearchSession(debounce: .seconds(60)))
        controller.attach(decoder: StubDecoder())
        controller.attach(language: Languages.chinese(), translator: nil)
        return controller
    }

    @Test func opensInTypingMode() {
        #expect(controller().mode == .typing)
    }

    @Test func lettersGoToTheTypingMode() {
        let controller = controller()
        controller.type("n"); controller.type("i")
        #expect(controller.composition == "ni")
        #expect(controller.items.map(\.text) == ["你", "泥"])
    }

    @Test func aHeldSpaceOpensSearchWithTheLettersAlreadyTyped() {
        let controller = controller()
        controller.type("n"); controller.type("i")
        controller.holdSpace()
        #expect(controller.mode == .search)
        #expect(controller.composition == "ni", "the typed letters become the search query")
        controller.cancelSearch()
        #expect(controller.composition.isEmpty, "and are not left behind in typing")
    }

    @Test func aHeldSpaceWithNothingTypedOpensSearchEmpty() {
        let controller = controller()
        controller.holdSpace()
        #expect(controller.mode == .search)
        #expect(controller.composition.isEmpty)
    }

    @Test func holdingSpaceInSearchChangesNothing() {
        let controller = controller()
        controller.holdSpace()
        controller.type("t")
        controller.holdSpace()
        #expect(controller.mode == .search)
        #expect(controller.composition == "t")
    }

    @Test func searchKeepsTheKeysItsOwn() {
        let controller = controller()
        controller.holdSpace()
        controller.type("a")
        #expect(controller.space() == nil, "space extends the query in search (FR-009)")
        #expect(controller.composition == "a ")
    }

    @Test func choosingASuggestionReturnsToTyping() {
        let controller = controller()
        controller.holdSpace()
        controller.type("a")
        let text = controller.choose(BarItem(text: "一", reading: nil, gloss: nil, definitions: [], familiarity: nil))
        #expect(text == "一")
        #expect(controller.mode == .typing)
        #expect(controller.composition.isEmpty)
    }

    @Test func returnInSearchInsertsTheQueryAndReturnsToTyping() {
        let controller = controller()
        controller.holdSpace()
        controller.type("a")
        #expect(controller.returnKey() == .insert("a"))
        #expect(controller.mode == .typing)
    }

    @Test func cancelReturnsToTypingWithNothingInserted() {
        let controller = controller()
        controller.holdSpace()
        controller.type("a")
        controller.cancelSearch()
        #expect(controller.mode == .typing)
        #expect(controller.composition.isEmpty)
    }

    @Test func theKeyboardAlwaysOpensInTypingMode() {
        let controller = controller()
        controller.holdSpace()
        controller.reset()
        #expect(controller.mode == .typing)
    }

    @Test func spaceChoosesTheFirstCandidateInTyping() {
        let controller = controller()
        controller.type("n"); controller.type("i")
        #expect(controller.space() == .insert("你"))
    }

    @Test func aLanguageThatIsNotTypedByItsReadingOpensInSearch() {
        let controller = KeyboardController(search: SearchSession(debounce: .seconds(60)))
        controller.attach(typesByReading: false)
        #expect(controller.mode == .search)
        controller.holdSpace()
        #expect(controller.mode == .search)
        controller.reset()
        #expect(controller.mode == .search)
    }
}

/// A translator that answers from a table.
private final class AnswerTranslator: TextTranslating, @unchecked Sendable {
    var answers: [String: String] = [:]
    func translate(_ text: String) async throws -> String { answers[text] ?? "" }
}

/// 004-keyboard-translate-and-capture FR-008: the long press, and what it leaves alone.
@MainActor
struct MeaningTests {
    func controller(translations: [String: String]? = nil) -> KeyboardController {
        let controller = KeyboardController(search: SearchSession(debounce: .seconds(60)))
        controller.attach(decoder: StubDecoder())
        let translator = translations.map { table -> AnswerTranslator in
            let translator = AnswerTranslator()
            translator.answers = table
            return translator
        }
        controller.attach(language: Languages.chinese(), translator: nil, meaningTranslator: translator)
        return controller
    }

    let word = BarItem(text: "你", reading: "nǐ", gloss: "you", definitions: ["you", "(polite) you"], familiarity: nil)
    let phrase = BarItem(text: "你好吗", reading: nil, gloss: nil, definitions: [], familiarity: nil)

    @Test func aWordShowsItsDefinitionsAtOnce() {
        let controller = controller()
        controller.showMeaning(of: word)
        #expect(controller.meaning == .found(["you", "(polite) you"]))
    }

    @Test func aPhraseIsLookedUpThenTranslated() async {
        let controller = controller(translations: ["你好吗": "how are you"])
        controller.showMeaning(of: phrase)
        #expect(controller.meaning == .lookingUp)
        await controller.pendingMeaning?.value
        #expect(controller.meaning == .found(["how are you"]))
    }

    @Test func aPhraseWithNoTranslationSaysSo() async {
        let controller = controller(translations: [:])
        controller.showMeaning(of: phrase)
        await controller.pendingMeaning?.value
        #expect(controller.meaning == .unavailable)
    }

    @Test func withoutATranslatorAPhraseSaysSo() async {
        let controller = controller()
        controller.showMeaning(of: phrase)
        await controller.pendingMeaning?.value
        #expect(controller.meaning == .unavailable)
    }

    /// The bug: with the list open and a meaning showing, closing the list left only the meaning in the bar and
    /// the typed text and candidates disappeared. Dismissing the meaning must touch nothing else.
    @Test func dismissingTheMeaningKeepsWhatWasTyped() {
        let controller = controller()
        controller.type("n"); controller.type("i")
        controller.showMeaning(of: word)
        controller.dismissMeaning()
        #expect(controller.meaning == nil)
        #expect(controller.composition == "ni")
        #expect(controller.items.map(\.text) == ["你", "泥"])
    }

    @Test func aLateTranslationDoesNotAppearAfterTheMeaningWasDismissed() async {
        let controller = controller(translations: ["你好吗": "how are you"])
        controller.showMeaning(of: phrase)
        controller.dismissMeaning()
        await controller.pendingMeaning?.value
        #expect(controller.meaning == nil)
    }

    @Test func aLateTranslationDoesNotReplaceAnotherItemsMeaning() async {
        let controller = controller(translations: ["你好吗": "how are you"])
        controller.showMeaning(of: phrase)
        controller.showMeaning(of: word)
        await controller.pendingMeaning?.value
        #expect(controller.meaning == .found(["you", "(polite) you"]))
    }

    @Test(arguments: ["typing", "delete", "space", "choosing", "hold space", "return", "keyboard appearing"])
    func anyOtherActionClearsTheMeaning(action: String) {
        let controller = controller()
        controller.type("n"); controller.type("i")
        controller.showMeaning(of: word)
        switch action {
        case "typing": controller.type("h")
        case "delete": _ = controller.backspace()
        case "space": _ = controller.space()
        case "choosing": _ = controller.choose(controller.items[0])
        case "hold space": controller.holdSpace()
        case "return": _ = controller.returnKey()
        default: controller.reset()
        }
        #expect(controller.meaning == nil, "after \(action)")
    }
}

/// The librime adapter: the real engine behind `ReadingDecoding`.
@MainActor
struct RimeReadingDecoderTests {
    @Test func theRealEngineDecodesThroughTheAdapter() throws {
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let decoder = try RimeReadingDecoder.bundled(userDataDir: user)
        let state = decoder.type("nihao")
        #expect(state.candidates.prefix(3).contains("你好"))
        #expect(state.preedit.replacingOccurrences(of: " ", with: "") == "nihao")
        #expect(decoder.space().committed == state.candidates.first)
    }
}
