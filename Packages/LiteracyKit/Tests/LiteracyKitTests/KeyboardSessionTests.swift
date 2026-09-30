import Foundation
import Testing
@testable import LiteracyKit

/// A translator that answers from a table, optionally waiting until released.
final class FakeTextTranslator: TextTranslating, @unchecked Sendable {
    var answers: [String: String] = [:]
    var error: Error?
    var held: [String: CheckedContinuation<Void, Never>] = [:]
    var holding: Set<String> = []
    private(set) var asked: [String] = []
    private let lock = NSLock()

    func translate(_ text: String) async throws -> String {
        lock.withLock { asked.append(text) }
        if lock.withLock({ holding.contains(text) }) {
            await withCheckedContinuation { continuation in lock.withLock { held[text] = continuation } }
        }
        if let error { throw error }
        return answers[text] ?? "?"
    }

    func release(_ text: String) {
        lock.withLock { held.removeValue(forKey: text) }?.resume()
    }
}

@MainActor
final class FakeKeyboardCollector: KeyboardCollecting {
    var collected: [NewOccasion] = []
    var known: [String: Familiarity] = [:]
    var failure: Error?

    func collect(_ occasion: NewOccasion) throws -> CollectionSummary {
        if let failure { throw failure }
        collected.append(occasion)
        return CollectionSummary(words: occasion.words.count, new: occasion.words.count)
    }

    func familiarities(for words: [String]) -> [String: Familiarity] { known.filter { words.contains($0.key) } }
}

/// 004-keyboard-translate-and-capture US1, US2.
@MainActor
struct KeyboardSessionTests {
    let language: SimplifiedChinese
    let translator = FakeTextTranslator()
    let collector = FakeKeyboardCollector()

    init() throws {
        language = try SimplifiedChinese.bundled()
    }

    func session(native: String = "en") -> KeyboardSession {
        KeyboardSession(language: language, native: Locale.Language(identifier: native),
                        translator: translator, collector: collector, debounce: .milliseconds(5))
    }

    func withoutTranslator() -> KeyboardSession {
        KeyboardSession(language: language, native: Locale.Language(identifier: "en"),
                        translator: nil, collector: collector, debounce: .milliseconds(5))
    }

    /// Types the letters, then waits for the word suggestions of the final text.
    func type(_ text: String, into session: KeyboardSession) async {
        text.forEach { session.type(String($0)) }
        await session.pendingWords?.value
    }

    // MARK: Composing and suggesting

    @Test func lettersStayInTheCompositionAndDeleteRemovesTheLast() async {
        let session = session()
        await type("train", into: session)
        #expect(session.composition == "train")
        #expect(session.backspace() == nil)
        #expect(session.composition == "trai")
        for _ in 0..<4 { _ = session.backspace() }
        #expect(session.composition.isEmpty)
        #expect(session.suggestions.isEmpty)
    }

    // MARK: Keys with nothing composed act on the host field

    @Test func withNothingComposedSpaceBackspaceAndReturnEditTheHostField() {
        let session = session()
        #expect(session.space() == .insert(" "))
        #expect(session.backspace() == .deleteBackward)
        #expect(session.returnKey() == .insert("\n"))
        #expect(session.composition.isEmpty)
    }

    @Test func symbolsAreInsertedDirectlyAfterAnyTypedText() async {
        let session = session()
        #expect(session.symbol("7") == [.insert("7")])
        await type("hi", into: session)
        #expect(session.symbol("!") == [.insert("hi"), .insert("!")])
        #expect(session.composition.isEmpty)
    }

    @Test func wordSuggestionsFollowEveryKeystroke() async {
        let session = session()
        await type("friend", into: session)
        let first = session.suggestions.first
        #expect(first?.kind == .word)
        #expect(first?.text == "朋友")
        #expect(first?.reading == "péng you")
        #expect(first?.gloss == "friend")
        #expect(first?.definitions.contains("friend") == true)
    }

    @Test func spaceExtendsTheCompositionSoMultiWordMeaningsCanBeTyped() async {
        let session = session()
        await type("train", into: session)
        #expect(session.space() == nil)
        await type("station", into: session)
        #expect(session.composition == "train station")
        #expect(session.suggestions.first?.text == "火车站")
    }

    @Test func returnInsertsTheTypedTextAndClearsTheBar() async {
        let session = session()
        await type("train st", into: session)
        #expect(session.returnKey() == .insert("train st"))
        #expect(session.composition.isEmpty)
        #expect(session.suggestions.isEmpty)
        #expect(collector.collected.isEmpty, "typed text is not collected")
    }

    @Test func noMatchSaysSoAndTheTextCanStillBeInserted() async {
        let session = withoutTranslator()
        await type("qzxvkj", into: session)
        #expect(session.suggestions.isEmpty)
        #expect(session.status == .noMatch)
        #expect(session.returnKey() == .insert("qzxvkj"))
    }

    @Test func moreThanFourWordsLooksUpNoWordsAndOnlyTranslates() async {
        let session = withoutTranslator()
        await type("i would like to go to the station", into: session)
        #expect(session.suggestions.isEmpty)
        #expect(session.status == .noMatch)
    }

    @Test func aStaleWordResultNeverReplacesTheNewText() async {
        let session = session()
        "friend".forEach { session.type(String($0)) }
        for _ in 0..<6 { _ = session.backspace() }
        await type("train station", into: session)
        #expect(session.suggestions.first?.text == "火车站")
        #expect(!session.suggestions.contains { $0.text == "朋友" })
    }

    @Test func directionLabelNamesTheDefinitionLanguageOnlyWhenItDiffersFromTheNativeOne() {
        #expect(session(native: "en").directionLabel == nil)
        #expect(session(native: "fr").directionLabel == "English → Chinese")
    }

    @Test func wordSuggestionsShowFamiliarityOfWordsInTheList() async {
        collector.known = ["朋友": .know]
        let session = session()
        await type("friend", into: session)
        #expect(session.suggestions.first?.familiarity == .know)
        #expect(session.suggestions.dropFirst().allSatisfy { $0.familiarity == nil })
    }

    // MARK: Phrases and sentences

    @Test func aSingleWordIsTranslatedTooAndTheTranslationLeadsWithoutRepeatingAWordSuggestion() async {
        translator.answers["friend"] = "朋友"
        let session = session()
        await type("friend", into: session)
        #expect(session.status == .translating)
        #expect(session.suggestions.first?.kind == .word)
        await session.pendingTranslation?.value
        #expect(translator.asked == ["friend"])
        #expect(session.suggestions.first?.kind == .translation)
        #expect(session.suggestions.first?.text == "朋友")
        #expect(session.suggestions.filter { $0.text == "朋友" }.count == 1)
    }

    @Test func aPhraseGetsATranslationAfterThePauseWithItsReading() async {
        translator.answers["where is the train station"] = "火车站在哪里"
        let session = session()
        await type("where is the train station", into: session)
        #expect(session.status == .translating)
        await session.pendingTranslation?.value
        let translation = session.suggestions.first
        #expect(translation?.kind == .translation)
        #expect(translation?.text == "火车站在哪里")
        #expect(translation?.reading?.contains("zhàn") == true)
        #expect(translation?.gloss == nil)
        #expect(session.status == .ready)
    }

    @Test func aLateTranslationNeverReplacesNewerSuggestions() async {
        translator.answers["where is it"] = "它在哪里"
        translator.holding = ["where is it"]
        let session = session()
        await type("where is it", into: session)
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(50))
        let stale = session.pendingTranslation
        await type("s", into: session)
        translator.release("where is it")
        await stale?.value
        #expect(session.composition == "where is its")
        #expect(!session.suggestions.contains { $0.text == "它在哪里" })
    }

    @Test func missingTranslationDataLeavesWordSuggestionsAndSaysSo() async {
        translator.error = TranslationNotInstalled()
        let session = session()
        await type("train station", into: session)
        await session.pendingTranslation?.value
        #expect(session.status == .translationUnavailable)
        #expect(session.suggestions.first?.text == "火车站")
    }

    @Test func withoutATranslatorPhrasesGetWordSuggestionsOnly() async {
        let session = KeyboardSession(language: language, native: Locale.Language(identifier: "en"),
                                      translator: nil, collector: collector, debounce: .milliseconds(5))
        await type("train station", into: session)
        #expect(session.status == .translationUnavailable)
        #expect(session.suggestions.first?.text == "火车站")
    }

    // MARK: Choosing and collecting

    @Test func choosingReturnsTheTextClearsTheBarAndCollectsItsWordsWithTheTypedText() async throws {
        let session = session()
        await type("train station", into: session)
        let suggestion = try #require(session.suggestions.first)
        #expect(session.choose(suggestion) == "火车站")
        #expect(session.composition.isEmpty)
        #expect(session.suggestions.isEmpty)
        let occasion = try #require(collector.collected.first)
        #expect(occasion.text == "火车站")
        #expect(occasion.translation == "train station")
        #expect(occasion.origin == .keyboard)
        #expect(occasion.words.map(\.text).joined() == "火车站")
        #expect(session.lastCollection?.words ?? 0 > 0)
    }

    @Test func choosingATranslationCollectsEveryWordOfTheSentenceInOneOccasion() async throws {
        translator.answers["where is the train station"] = "火车站在哪里"
        let session = session()
        await type("where is the train station", into: session)
        await session.pendingTranslation?.value
        let translation = try #require(session.suggestions.first)
        #expect(session.choose(translation) == "火车站在哪里")
        #expect(collector.collected.count == 1)
        #expect(collector.collected[0].translation == "where is the train station")
        #expect(collector.collected[0].words.count >= 3)
    }

    @Test func withoutPermissionItInsertsDoesNotCollectAndSaysSoOncePerSession() async throws {
        let session = KeyboardSession(language: language, native: Locale.Language(identifier: "en"),
                                      translator: nil, collector: nil, debounce: .milliseconds(5))
        await type("friend", into: session)
        #expect(session.choose(try #require(session.suggestions.first)) == "朋友")
        #expect(session.status == .notSaving)
        await type("water", into: session)
        #expect(session.status != .notSaving, "said once")
        #expect(session.choose(try #require(session.suggestions.first)).isEmpty == false)
        #expect(session.status != .notSaving)
    }

    @Test func aFailedSaveStillInsertsAndSaysSoOnce() async throws {
        struct Broken: Error {}
        collector.failure = Broken()
        let session = session()
        await type("friend", into: session)
        #expect(session.choose(try #require(session.suggestions.first)) == "朋友")
        #expect(session.status == .notSaving)
        #expect(session.lastCollection == nil)
        #expect(collector.collected.isEmpty)
    }

    @Test func longPressListsEveryDefinitionWithoutInserting() async throws {
        let session = session()
        await type("water", into: session)
        let suggestion = try #require(session.suggestions.first)
        #expect(!suggestion.definitions.isEmpty)
        #expect(session.composition == "water")
        #expect(collector.collected.isEmpty)
    }
}

/// The store-backed collector the extension uses (004-keyboard-translate-and-capture FR-015, FR-017).
@MainActor
struct StoreKeyboardCollectorTests {
    @Test func collectsIntoTheListAndReportsFamiliarity() throws {
        let store = try VocabularyStore.inMemory()
        let collector = StoreKeyboardCollector(store: store, language: Words.chinese, native: "en")
        let occasion = NewOccasion(text: "天气", translation: "weather", cropJPEG: nil, origin: .keyboard,
                                   words: [Words.weather])
        #expect(try collector.collect(occasion) == CollectionSummary(words: 1, new: 1))
        try store.setFamiliarity(.confident, for: try #require(try store.entry(for: "天气")))
        #expect(collector.familiarities(for: ["天气", "别的"]) == ["天气": .confident])
    }
}
