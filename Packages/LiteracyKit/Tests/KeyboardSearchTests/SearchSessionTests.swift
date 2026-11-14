import Foundation
import Testing
import KeyboardCommon
@testable import KeyboardSearch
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

    func collect(_ occasion: NewOccasion) async throws -> CollectionSummary {
        if let failure { throw failure }
        collected.append(occasion)
        return CollectionSummary(wordTexts: Set(occasion.words.map(\.text)), newTexts: Set(occasion.words.map(\.text)))
    }

    func familiarities(for words: [String]) -> [String: Familiarity] { known.filter { words.contains($0.key) } }
}

/// A language that records how it is used and can hold the dictionary lookup until released.
final class ProbeLanguage: LearningLanguage, @unchecked Sendable {
    private let base: SimplifiedChinese
    private let lock = NSLock()
    private let gate = DispatchSemaphore(value: 0)
    private var held = false
    private var lookups: [String] = []
    private var lookupThreadsWereMain: [Bool] = []
    private var readings = 0

    init(_ base: SimplifiedChinese) { self.base = base }

    var lookedUp: [String] { lock.withLock { lookups } }
    var lookupsOnMainThread: Bool { lock.withLock { lookupThreadsWereMain.contains(true) } }
    var readingsComputed: Int { lock.withLock { readings } }
    /// Lookups wait for `release()`.
    func hold() { lock.withLock { held = true } }
    func release() { gate.signal() }

    var id: String { base.id }
    var locale: Locale.Language { base.locale }
    var speechLanguage: String { base.speechLanguage }
    var displayName: String { base.displayName }
    var recognitionLanguages: [Locale.Language] { base.recognitionLanguages }
    var definitionLanguage: Locale.Language { base.definitionLanguage }
    var dictionaryAttribution: String { base.dictionaryAttribution }
    var typingAttribution: String { base.typingAttribution }
    var searchPrompt: String { base.searchPrompt }
    var sampleText: String { base.sampleText }
    var segmenter: any WordSegmenting { base.segmenter }
    var minimumRecognitionConfidence: Float { base.minimumRecognitionConfidence }
    func containsLearnableText(_ text: String) -> Bool { base.containsLearnableText(text) }
    func isLearnable(_ word: WordToken) -> Bool { base.isLearnable(word) }
    func matches(query: String, text: String, readings: [Reading]) -> Bool { base.matches(query: query, text: text, readings: readings) }
    func gloss(for text: String, native: Locale.Language) -> String? { base.gloss(for: text, native: native) }

    func words(meaning: String, limit: Int) -> [WordToken] {
        let wait = lock.withLock { () -> Bool in
            lookups.append(meaning)
            lookupThreadsWereMain.append(Thread.isMainThread)
            return held
        }
        if wait { gate.wait() }
        return base.words(meaning: meaning, limit: limit)
    }

    func sentenceReading(of text: String, words: [WordToken]) -> String? {
        lock.withLock { readings += 1 }
        return base.sentenceReading(of: text, words: words)
    }
}

/// A collector whose save takes a while, to show a tap doesn't wait for it.
@MainActor
final class SlowKeyboardCollector: KeyboardCollecting {
    private(set) var started = false
    private(set) var finished = false

    func collect(_ occasion: NewOccasion) throws -> CollectionSummary {
        started = true
        Thread.sleep(forTimeInterval: 0.2)
        finished = true
        return CollectionSummary(wordTexts: ["天气"], newTexts: ["天气"])
    }

    func familiarities(for words: [String]) -> [String: Familiarity] { [:] }
}

@MainActor
struct SearchSessionTests {
    let language: SimplifiedChinese
    let translator = FakeTextTranslator()
    let collector = FakeKeyboardCollector()

    init() throws {
        language = try SimplifiedChinese.bundled()
    }

    func session(debounce: Duration = .milliseconds(5), translator: (any TextTranslating)? = nil,
                 collector: (any KeyboardCollecting)? = nil, translates: Bool = true,
                 collects: Bool = true) -> SearchSession {
        SearchSession(language: language, translator: translates ? (translator ?? self.translator) : nil,
                        collector: collects ? (collector ?? self.collector) : nil, debounce: debounce)
    }

    func type(_ text: String, into session: SearchSession) {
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
        #expect(session.items.isEmpty)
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
        #expect(session.items.isEmpty)
        #expect(collector.collected.isEmpty)
    }

    // MARK: Loading in the background

    @Test func keysWorkBeforeTheLanguageIsLoadedAndSuggestionsFollowWhenItIs() async throws {
        translator.answers["friend"] = "朋友"
        let session = SearchSession(debounce: .milliseconds(5))
        type("friend", into: session)
        #expect(session.composition == "friend")
        #expect(session.status == .translating)
        #expect(session.items.isEmpty)
        session.attach(language: language, translator: translator)
        await session.pendingSuggestions?.value
        #expect(session.items.first?.text == "朋友")
    }

    @Test func chooseBeforeTheListIsAttachedReturnsTheTextAndSavesWhenItArrives() async throws {
        translator.answers["friend"] = "朋友"
        let session = SearchSession(debounce: .milliseconds(5))
        session.attach(language: language, translator: translator)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.items.first)) == "朋友")
        await session.pendingCollection?.value
        #expect(collector.collected.isEmpty)
        // The list isn't there yet, which isn't a refusal: no notice, and the words wait for it.
        #expect(session.status != .notSaving)
        session.attach(collector: collector)
        await session.pendingCollection?.value
        #expect(collector.collected.count == 1)
        #expect(session.lastCollection?.words ?? 0 > 0)
    }

    @Test func theListAttachedLaterCollectsFromThenOn() async throws {
        translator.answers["friend"] = "朋友"
        let session = SearchSession(debounce: .milliseconds(5))
        session.attach(language: language, translator: translator)
        session.attach(collector: collector)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        _ = session.choose(try #require(session.items.first))
        await session.pendingCollection?.value
        #expect(collector.collected.count == 1)
    }

    @Test func changingTheTranslatorWhileTypingAsksAgain() async throws {
        let session = SearchSession(debounce: .milliseconds(5))
        session.attach(language: language, translator: nil)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(session.status == .translationUnavailable)
        translator.answers["friend"] = "朋友"
        session.attach(language: language, translator: translator)
        await session.pendingSuggestions?.value
        #expect(session.items.first?.text == "朋友")
    }

    @Test func resettingClearsTheCompositionAndTheNotice() async throws {
        let session = session(collects: false)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        _ = session.choose(try #require(session.items.first))
        await session.pendingCollection?.value
        #expect(session.status == .notSaving)
        type("wat", into: session)
        session.reset()
        #expect(session.composition.isEmpty)
        #expect(session.status == .ready)
    }

    // MARK: Translating

    @Test func loadingShowsFromTheFirstKeystrokeAndNothingIsAskedBeforeTheTypingPauses() {
        let session = session(debounce: .seconds(60))
        type("h", into: session)
        #expect(session.status == .translating)
        #expect(session.items.isEmpty)
        #expect(translator.asked.isEmpty)
        _ = session.returnKey()
    }

    @Test func theTypingPauseIsFourTenthsOfASecond() async {
        #expect(SearchSession.defaultDebounce == .milliseconds(400))
        let session = SearchSession(language: language, translator: translator, collector: nil)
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
        let suggestion = session.items.first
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
        let suggestion = session.items.first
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
        #expect(session.items.isEmpty)
    }

    @Test func aStaleLookupIsCancelledAtTheNextKeyAndNeverPublishesOrSplits() async throws {
        let probe = ProbeLanguage(language)
        probe.hold()
        translator.answers["x"] = "甲"
        let session = SearchSession(language: probe, translator: translator, collector: nil, debounce: .milliseconds(5))
        session.type("x")
        // The lookup for "x" is running, held.
        while probe.lookedUp.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        let stale = session.pendingSuggestions
        session.type("y")
        probe.release()
        probe.release()
        await stale?.value
        #expect(session.items.isEmpty, "the stale result is not published")
        #expect(probe.readingsComputed == 0, "the stale translation is not even split into words")
        await session.pendingSuggestions?.value
        #expect(probe.lookedUp == ["x", "xy"])
    }

    @Test func theLookupNeverRunsOnTheMainThread() async {
        let probe = ProbeLanguage(language)
        translator.answers["friend"] = "朋友"
        let session = SearchSession(language: probe, translator: translator, collector: nil, debounce: .milliseconds(5))
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(!probe.lookedUp.isEmpty)
        #expect(!probe.lookupsOnMainThread)
    }

    @Test func dictionaryWordsFollowTheTranslationWithoutRepeatingIt() async {
        translator.answers["friend"] = "朋友"
        let session = session()
        type("friend", into: session)
        await session.pendingSuggestions?.value
        let texts = session.items.map(\.text)
        #expect(texts.first == "朋友")
        #expect(texts.count > 1 && texts.count <= 6)
        #expect(Set(texts).count == texts.count)
        #expect(session.items.dropFirst().allSatisfy { !$0.definitions.isEmpty })
    }

    @Test func aTextOverFourWordsIsOnlyTranslated() async {
        translator.answers["i would like to go to the train station"] = "我想去火车站"
        let session = session()
        type("i would like to go to the train station", into: session)
        await session.pendingSuggestions?.value
        #expect(session.items.map(\.text) == ["我想去火车站"])
    }

    @Test func missingTranslationDataSaysSoKeepsTheWordsAndTheTextCanStillBeInserted() async {
        translator.error = TranslationNotInstalled()
        let session = session()
        type("train station", into: session)
        await session.pendingSuggestions?.value
        #expect(session.status == .translationUnavailable)
        #expect(session.items.first?.text == "火车站")
        #expect(session.returnKey() == .insert("train station"))
    }

    @Test func withoutATranslatorOnlyDictionaryWordsAreSuggested() async {
        let session = session(translates: false)
        type("train station", into: session)
        await session.pendingSuggestions?.value
        #expect(session.status == .translationUnavailable)
        #expect(session.items.first?.text == "火车站")
    }

    // MARK: Choosing and collecting

    @Test func choosingReturnsTheTextClearsTheBarAndCollectsItsWordsWithTheTypedText() async throws {
        translator.answers["train station"] = "火车站"
        let session = session()
        type("train station", into: session)
        await session.pendingSuggestions?.value
        let suggestion = try #require(session.items.first)
        #expect(session.choose(suggestion) == "火车站")
        #expect(session.composition.isEmpty)
        #expect(session.items.isEmpty)
        await session.pendingCollection?.value
        let occasion = try #require(collector.collected.first)
        #expect(occasion.text == "火车站")
        #expect(occasion.translation == "train station")
        #expect(occasion.origin == .keyboard)
        #expect(occasion.words.map(\.text).joined() == "火车站")
        #expect(session.lastCollection?.words ?? 0 > 0)
    }

    /// A session whose collector is the real list (an in-memory store), as in the keyboard.
    func sessionOverStore(_ store: VocabularyStore) -> SearchSession {
        session(collector: StoreKeyboardCollector(store: store, language: language, native: "en"))
    }

    func insert(_ typed: String, into session: SearchSession) async throws {
        type(typed, into: session)
        await session.pendingSuggestions?.value
        _ = session.choose(try #require(session.items.first))
        await session.pendingCollection?.value
    }

    @Test func aSentenceCollectsEachWordOnceAndOneExampleListsThem() async throws {
        translator.answers["where is the train station"] = "火车站在哪里"
        let store = try VocabularyStore.inMemory()
        try await insert("where is the train station", into: sessionOverStore(store))

        let rows = try await store.listItems(in: language, native: "en")
        let entries = try store.entries(withIDs: rows.map(\.id))
        #expect(entries.count >= 3)
        #expect(Set(entries.map(\.text)).count == entries.count, "one entry per word")
        #expect(entries.allSatisfy { $0.sightingCount == 1 && $0.occasions.count == 1 })
        #expect(try store.occasionCount() == 1)
        let example = try #require(entries.first?.occasions.first)
        #expect(Set(example.entries.map(\.text)) == Set(entries.map(\.text)), "the one example lists every word")
        #expect(example.text == "火车站在哪里")
        #expect(example.translation == "where is the train station")
        #expect(example.origin == .keyboard)
    }

    @Test func theSameWordTwiceIsTwoSightingsOfOneEntryAndDeletingItRemovesBoth() async throws {
        translator.answers["friend"] = "朋友"
        let store = try VocabularyStore.inMemory()
        let session = sessionOverStore(store)
        try await insert("friend", into: session)
        try await insert("friend", into: session)

        let entry = try #require(try store.entry(for: "朋友", language: language.id, native: "en"))
        #expect(try store.count() == 1)
        #expect(entry.sightingCount == 2)
        #expect(entry.occasions.count == 2)
        try store.delete(entry)
        #expect(try store.count() == 0)
        #expect(try store.occasionCount() == 0, "both sightings go with the entry")
    }

    @Test func withNoListItInsertsDoesNotCollectAndSaysSoOncePerSession() async throws {
        translator.answers["friend"] = "朋友"
        translator.answers["water"] = "水"
        let session = session(collects: false)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.items.first)) == "朋友")
        await session.pendingCollection?.value
        #expect(session.status == .notSaving)
        type("water", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.items.first)) == "水")
        await session.pendingCollection?.value
        #expect(session.status != .notSaving, "said once")
    }

    @Test func choosingReturnsTheTextBeforeASlowSaveFinishesThenReportsIt() async throws {
        translator.answers["friend"] = "朋友"
        let slow = SlowKeyboardCollector()
        let session = session(collector: slow)
        type("friend", into: session)
        await session.pendingSuggestions?.value
        let text = session.choose(try #require(session.items.first))
        #expect(text == "朋友")
        #expect(!slow.started && !slow.finished, "the tap has its text before the save begins")
        #expect(session.lastCollection == nil)
        await session.pendingCollection?.value
        #expect(slow.finished)
        #expect(session.lastCollection == CollectionSummary(wordTexts: ["天气"], newTexts: ["天气"]))
    }

    @Test func aFailedSaveStillInsertsAndSaysSoOnce() async throws {
        struct Broken: Error {}
        translator.answers["friend"] = "朋友"
        collector.failure = Broken()
        let session = session()
        type("friend", into: session)
        await session.pendingSuggestions?.value
        #expect(session.choose(try #require(session.items.first)) == "朋友")
        await session.pendingCollection?.value
        #expect(session.status == .notSaving)
        #expect(session.lastCollection == nil)
        #expect(collector.collected.isEmpty)
    }
}
