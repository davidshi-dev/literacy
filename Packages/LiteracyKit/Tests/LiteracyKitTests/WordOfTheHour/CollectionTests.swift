import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct CollectionTests {
    static let words = [Words.token("一", "yī", "yi", ["one"]), Words.token("二", "èr", "er", ["two"]),
                        Words.token("三", "sān", "san", ["three"])]
    let directory = FileManager.default.temporaryDirectory.appending(path: "collect-\(UUID().uuidString)")
    let store: VocabularyStore
    let clock = FakeWallClock()
    let language: any LearningLanguage = SimplifiedChinese(dictionary: FrequentDictionary(common: CollectionTests.words))
    let pair = WordSchedule.key(language: "zh-Hans", native: "en")

    init() throws {
        store = try VocabularyStore.inMemory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    var file: WordScheduleFile { WordScheduleFile(url: directory.appending(path: "wordofthehour.json")) }
    var service: WordOfTheHourService {
        WordOfTheHourService(file: file, store: store, language: language, native: "en", clock: clock)
    }

    @discardableResult
    func plan(_ word: String, hoursFromNow hours: Double, sentence: String? = nil) throws -> ScheduledWord {
        let entry = ScheduledWord(id: UUID(), date: clock.now.addingTimeInterval(hours * 3600), word: word, reading: "r-\(word)",
                                  meaning: "m", sentence: sentence, collected: false)
        try file.update { $0.pairs[pair, default: PairSchedule()].plan(entry) }
        return entry
    }

    func sightings(_ word: String) throws -> [Occasion] {
        try store.entry(for: word, language: "zh-Hans", native: "en")?.occasions.sorted { $0.capturedAt < $1.capturedAt } ?? []
    }

    @Test func everyDueEntryBecomesOneEntryWithOneWordOfTheHourSightingAndNothingElse() async throws {
        let one = try plan("一", hoursFromNow: -2, sentence: "一二三。")
        try plan("二", hoursFromNow: 0)
        try plan("三", hoursFromNow: 3)
        try await service.collectDue()

        let sighting = try #require(try sightings("一").first)
        #expect(try sightings("一").count == 1)
        #expect(sighting.id == one.id && sighting.origin == .wordOfTheHour)
        #expect(sighting.text == "一二三。" && sighting.reading == nil && sighting.cropJPEG == nil)
        #expect(sighting.capturedAt == one.date)
        // The sentence's other words are not collected; a word with no sentence is its own text and reading.
        #expect(try store.entry(for: "三", language: "zh-Hans", native: "en") == nil)
        let second = try #require(try sightings("二").first)
        #expect(second.text == "二" && second.reading == "r-二")
        #expect(try store.count() == 2)
        // The collected entry older than the current one is pruned; its word stays in the pair's listed words.
        #expect(file.read().pairs[pair]?.entries.map(\.word) == ["二", "三"])
        #expect(file.read().pairs[pair]?.entries.map(\.collected) == [true, false])
        #expect(file.read().pairs[pair]?.listed == ["一", "二"])
    }

    @Test func aWordAlreadyInTheListGetsASightingAndALaterCaptureGetsItsOwn() async throws {
        try await store.collect([Words.occasion([Self.words[0]], text: "passage a")])
        try plan("一", hoursFromNow: -1)
        try await service.collectDue()
        // A capture whose text is the word itself is not taken for a repeat of the word-of-the-hour sighting.
        try await store.collect([Words.occasion([Self.words[0]], text: "一")])
        #expect(try sightings("一").map(\.origin).sorted { $0.rawValue < $1.rawValue } == [.screenshot, .screenshot, .wordOfTheHour])
        #expect(try store.count() == 1)
    }

    @Test func aCollectedWordTheUserDeletesIsNotCollectedAgain() async throws {
        let entry = try plan("一", hoursFromNow: -1)
        try await service.collectDue()
        try store.removeOccasion(entry.id)
        #expect(try store.entry(for: "一", language: "zh-Hans", native: "en") == nil)
        try await service.collectDue()
        #expect(try store.entry(for: "一", language: "zh-Hans", native: "en") == nil)
    }

    @Test func aFailedWriteMarksNothingCollectedAndTheRetryAddsNoSecondSighting() async throws {
        try plan("一", hoursFromNow: -1)
        // Read-only folder: the store is written, the schedule cannot be.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
        await #expect(throws: (any Error).self) { try await service.collectDue() }
        #expect(file.read().pairs[pair]?.entries.map(\.collected) == [false])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        try await service.collectDue()
        #expect(file.read().pairs[pair]?.entries.map(\.collected) == [true])
        #expect(try sightings("一").count == 1)
    }

    @Test func aWordTheStoreCannotKeepIsNotMarkedCollected() async throws {
        // "A1" is not all Han, so collection drops it; only what was saved is marked.
        try plan("A1", hoursFromNow: -2)
        try plan("一", hoursFromNow: -1)
        try await service.collectDue()
        let entries = try #require(file.read().pairs[pair]?.entries)
        #expect(entries.map(\.word) == ["A1", "一"] && entries.map(\.collected) == [false, true])
        #expect(try store.count() == 1)
    }

    @Test func nothingDueWritesNoFile() async throws {
        try await service.collectDue()
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
        try plan("一", hoursFromNow: 2)
        let before = try Data(contentsOf: file.url)
        try await service.collectDue()
        #expect(try Data(contentsOf: file.url) == before)
        #expect(try store.count() == 0)
    }
}

struct OriginTests {
    @Test func anUnknownStoredOriginStillReadsAsAScreenshotAndTheNewOneHasItsOwnTitle() {
        let occasion = Occasion(id: UUID(), text: "t", cropJPEG: nil, origin: .wordOfTheHour, capturedAt: .now)
        #expect(occasion.origin == .wordOfTheHour && occasion.originRaw == "wordOfTheHour")
        occasion.originRaw = "somethingNewer"
        #expect(occasion.origin == .screenshot)
        #expect(CaptureOrigin.wordOfTheHour.title == "Word of the Hour" && CaptureOrigin.wordOfTheHour.symbol == "sun.max")
    }
}
