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
