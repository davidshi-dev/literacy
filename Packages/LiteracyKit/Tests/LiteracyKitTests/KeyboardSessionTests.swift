import Foundation
import Testing
@testable import LiteracyKit

/// A translator that answers from a table, optionally waiting until released.
final class FakeTextTranslator: TextTranslating, @unchecked Sendable {
    var answers: [String: String] = [:]
    var error: Error?
    var held: [String: CheckedContinuation<Void, Never>] = [:]
    var holding: Set<String> = []
    private var released: Set<String> = []
    private(set) var asked: [String] = []
    private let lock = NSLock()

    func translate(_ text: String) async throws -> String {
        lock.withLock { asked.append(text) }
        if lock.withLock({ holding.contains(text) }) {
            await withCheckedContinuation { continuation in
                // `release` may have run before this call got here; then there is nothing to wait for.
                let alreadyReleased = lock.withLock { () -> Bool in
                    if released.contains(text) { return true }
                    held[text] = continuation
                    return false
                }
                if alreadyReleased { continuation.resume() }
            }
        }
        if let error { throw error }
        return answers[text] ?? "?"
    }

    func release(_ text: String) {
        lock.withLock { released.insert(text); return held.removeValue(forKey: text) }?.resume()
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

    func session(debounce: Duration = .milliseconds(5), translator: (any TextTranslating)? = nil,
                 collector: (any KeyboardCollecting)? = nil, translates: Bool = true,
                 collects: Bool = true) -> KeyboardSession {
        KeyboardSession(language: language, translator: translates ? (translator ?? self.translator) : nil,
                        collector: collects ? (collector ?? self.collector) : nil, debounce: debounce)
    }

    func type(_ text: String, into session: KeyboardSession) {
        text.forEach { session.type(String($0)) }
    }

    // MARK: Composing

    @Test func lettersStayInTheCompositionAndBackspaceRemovesTheLast() {
        let session = session()
        type("train", into: session)
        #expect(session.composition == "train")
        #expect(session.backspace() == nil)
        #expect(session.composition == "trai")
        for _ in 0..<4 { _ = session.backspace() }
        #expect(session.composition.isEmpty)
        #expect(session.suggestions.isEmpty)
        #expect(session.status == .ready)
    }

    @Test func withNothingComposedSpaceBackspaceAndReturnEditTheHostField() {
        let session = session()
        #expect(session.space() == .insert(" "))
        #expect(session.backspace() == .deleteBackward)
        #expect(session.returnKey() == .insert("\n"))
        #expect(session.composition.isEmpty)
    }

    @Test func symbolsAreInsertedDirectlyWhenNothingIsTyped() {
        let session = session()
        #expect(session.symbol("7") == [.insert("7")])
        #expect(session.composition.isEmpty)
    }

    @Test func symbolsJoinTheTypedTextAndInsertNothing() {
        let session = session()
        type("where is it", into: session)
        #expect(session.symbol("?") == [])
        #expect(session.composition == "where is it?")
    }

    @Test func spaceExtendsTheCompositionSoPhrasesCanBeTyped() {
        let session = session()
        type("train", into: session)
        #expect(session.space() == nil)
        type("station", into: session)
        #expect(session.composition == "train station")
    }

    @Test func returnInsertsTheTypedTextAndClearsTheBarCollectingNothing() {
        let session = session()
        type("train st", into: session)
        #expect(session.returnKey() == .insert("train st"))
        #expect(session.composition.isEmpty)
        #expect(session.suggestions.isEmpty)
        #expect(collector.collected.isEmpty)
    }

    // MARK: Translating

    @Test func loadingShowsFromTheFirstKeystrokeAndNothingIsAskedBeforeTheTypingPauses() {
        let session = session(debounce: .seconds(60))
        type("h", into: session)
        #expect(session.status == .translating)
        #expect(session.suggestions.isEmpty)
        #expect(translator.asked.isEmpty)
        _ = session.returnKey()
    }

    @Test func theTypingPauseIsFourTenthsOfASecond() async {
        #expect(KeyboardSession.defaultDebounce == .milliseconds(400))
        let session = KeyboardSession(language: language, translator: translator, collector: nil)
        type("h", into: session)
        // Not yet asked at 100 ms, asked by 700 ms.
        try? await Task.sleep(for: .milliseconds(100))
        #expect(translator.asked.isEmpty)
        try? await Task.sleep(for: .milliseconds(600))
        #expect(translator.asked == ["h"])
    }

    @Test func onlyTheFinalTextIsTranslatedAfterThePause() async {
        translator.answers["ab"] = "甲乙"
        let session = session()
        type("ab", into: session)
        await session.pendingSuggestions?.value
        #expect(translator.asked == ["ab"])
    }

    @Test func theTranslationIsTheSuggestionWithItsReading() async {
        translator.answers["where is the train station"] = "火车站在哪里"
        let session = session()
        type("where is the train station", into: session)
        #expect(session.status == .translating)
        await session.pendingSuggestions?.value
        let suggestion = session.suggestions.first
        #expect(suggestion?.text == "火车站在哪里")
        #expect(suggestion?.reading?.contains("zhàn") == true)
        #expect(suggestion?.gloss == nil)
        #expect(suggestion?.definitions.isEmpty == true)
        #expect(session.status == .ready)
    }

    @Test func aTranslationThatIsOneDictionaryWordCarriesItsDefinitions() async {
        translator.answers["friend"] = "朋友"
        collector.known = ["朋友": .know]
        let session = session()
        type("friend", into: session)
        await session.pendingSuggestions?.value
        let suggestion = session.suggestions.first
        #expect(suggestion?.gloss == "friend")
        #expect(suggestion?.definitions.contains("friend") == true)
        #expect(suggestion?.familiarity == .know)
    }

    @Test func aLateTranslationNeverReplacesNewerText() async {
        translator.answers["where is it"] = "它在哪里"
        translator.holding = ["where is it"]
        let session = session()
        type("where is it", into: session)
        try? await Task.sleep(for: .milliseconds(50))
        let stale = session.pendingSuggestions
        type("s", into: session)
        translator.release("where is it")
        await stale?.value
        #expect(session.composition == "where is its")
        #expect(session.suggestions.isEmpty)
    }

    @Test func dictionaryWordsFollowTheTranslationWithoutRepeatingIt() async {
        translator.answers["friend"] = "朋友"
        let session = session()
        type("friend", into: session)
        await session.pendingSuggestions?.value
        let texts = session.suggestions.map(\.text)
        #expect(texts.first == "朋友")
        #expect(texts.count > 1 && texts.count <= 6)
        #expect(Set(texts).count == texts.count)
        #expect(session.suggestions.dropFirst().allSatisfy { !$0.definitions.isEmpty })
    }

    @Test func aTextOverFourWordsIsOnlyTranslated() async {
        translator.answers["i would like to go to the train station"] = "我想去火车站"
        let session = session()
        type("i would like to go to the train station", into: session)
        await session.pendingSuggestions?.value
        #expect(session.suggestions.map(\.text) == ["我想去火车站"])
    }

    @Test func missingTranslationDataSaysSoKeepsTheWordsAndTheTextCanStillBeInserted() async {
        translator.error = TranslationNotInstalled()
        let session = session()
        type("train station", into: session)
        await session.pendingSuggestions?.value
        #expect(session.status == .translationUnavailable)
        #expect(session.suggestions.first?.text == "火车站")
        #expect(session.returnKey() == .insert("train station"))
    }

    @Test func withoutATranslatorOnlyDictionaryWordsAreSuggested() async {
        let session = session(translates: false)
        type("train station", into: session)
        await session.pendingSuggestions?.value
        #expect(session.status == .translationUnavailable)
        #expect(session.suggestions.first?.text == "火车站")
    }

    // MARK: Choosing and collecting

    @Test func choosingReturnsTheTextClearsTheBarAndCollectsItsWordsWithTheTypedText() async throws {
        translator.answers["train station"] = "火车站"
        let session = session()
        type("train station", into: session)
        await session.pendingSuggestions?.value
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

    @Test func aSentenceCollectsEveryWordInOneOccasion() async throws {
        translator.answers["where is the train station"] = "火车站在哪里"
        let session = session()
        type("where is the train station", into: session)
        await session.pendingSuggestions?.value
        _ = session.choose(try #require(session.suggestions.first))
        #expect(collector.collected.count == 1)
        #expect(collector.collected[0].translation == "where is the train station")
        #expect(collector.collected[0].words.count >= 3)
    }

    @Test func withoutPermissionItInsertsDoesNotCollectAndSaysSoOncePerSession() async throws {
        translator.answers["friend"] = "朋友"
        translator.answers["water"] = "水"
        let session = session(collects: false)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.suggestions.first)) == "朋友")
        #expect(session.status == .notSaving)
        type("water", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.suggestions.first)) == "水")
        #expect(session.status != .notSaving, "said once")
    }

    @Test func aFailedSaveStillInsertsAndSaysSoOnce() async throws {
        struct Broken: Error {}
        translator.answers["friend"] = "朋友"
        collector.failure = Broken()
        let session = session()
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.suggestions.first)) == "朋友")
        #expect(session.status == .notSaving)
        #expect(session.lastCollection == nil)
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
