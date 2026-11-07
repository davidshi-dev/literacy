import Foundation
import Testing
@testable import LiteracyKit

/// 017 Story 1: the widget's example sentence is the bank's best one holding the word as a word.
@MainActor
struct WordOfTheHourSentenceTests {
    static let day = TimelineTests.day
    let directory = FileManager.default.temporaryDirectory.appending(path: "sentence-\(UUID().uuidString)")
    let clock = FakeWallClock(WordOfTheHourSentenceTests.day.addingTimeInterval(12.5 * 3600))
    let hours = WordOfTheHourSettings(defaults: UserDefaults(suiteName: "sentence-\(UUID().uuidString)")!)
    let store: VocabularyStore
    let order = HanWords.order(200)

    init() throws {
        store = try VocabularyStore.inMemory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    var file: WordScheduleFile { WordScheduleFile(url: directory.appending(path: "wordofthehour.json")) }

    /// A service over a language whose bank holds `rows`; the first words of the order are in the To Learn list.
    func service(_ rows: [(String, Double, [String])], sentences: (any SentenceSource)? = nil) throws -> WordOfTheHourService {
        let bank = try SentenceBank(url: SentenceBankTests.makeBank(rows))
        let language = SimplifiedChinese(dictionary: OrderedDictionary(order: order), bank: bank)
        return WordOfTheHourService(file: file, store: store, language: language, native: "en", clock: clock, hours: hours,
                                    sentences: sentences, shuffle: { $0 })
    }

    @Test func theEntryHoldsTheBestScoredSentenceWithTheWordAsAWordAndTheSightingIsThatSentence() async throws {
        let first = order[0], longer = first + "吗"
        let service = try service([("低分\(first)。", 5, [first]), ("高分\(first)。", 9, [first]),
                                   ("子串\(longer)。", 99, [longer])])
        let word = try #require(try await service.next())
        #expect(word.word == first)
        #expect(word.sentence == "高分\(first)。", "best score, and a sentence that only has the word as a substring is not one")
        let sighting = try #require(try store.entry(for: first, language: "zh-Hans", native: "en")?.occasions.first)
        #expect(sighting.text == "高分\(first)。")
    }

    @Test func aWordWithNoSentenceHasNilAndCollectsWithTheWordAsText() async throws {
        let service = try service([("别的。", 9, ["别的"])])
        let word = try #require(try await service.next())
        #expect(word.sentence == nil)
        let sighting = try #require(try store.entry(for: word.word, language: "zh-Hans", native: "en")?.occasions.first)
        #expect(sighting.text == word.word)
    }

    /// The bank is asked once for each word planned, never when the widget only reads, collects or shows the current word.
    @Test func theBankIsReadOncePerPickNotPerRender() async throws {
        let counting = CountingSentences()
        let service = try service([], sentences: counting)
        let timeline = try await service.timeline()
        #expect(counting.count == timeline.count && counting.count == 11)
        _ = await service.current()
        _ = try await service.timeline()
        try await service.collectDue()
        #expect(counting.count == 11)
    }
}

final class CountingSentences: SentenceSource, @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    var count: Int { lock.withLock { calls } }
    func sentence(containing word: String) -> String? { lock.withLock { calls += 1 }; return nil }
}
