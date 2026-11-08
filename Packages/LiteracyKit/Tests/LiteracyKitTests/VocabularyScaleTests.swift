import Foundation
import SQLite3
import SwiftData
import Testing
@testable import LiteracyKit

/// The store stays fast as the list grows, and
/// the stored-data change that allows it keeps the owner's data.
@MainActor
struct VocabularyScaleTests {
    @Test func aSeventyPassageCaptureCostsAFixedNumberOfQueries() async throws {
        let store = try VocabularyStore.inMemory()
        let digits = Array("零一二三四五六七八九")
        let occasions = (0..<70).map { i in   // 10 shared words and 70 distinct ones
            Words.occasion([Words.token("词\(digits[i % 10])"), Words.token("字\(digits[i / 10])\(digits[i % 10])")],
                           text: "passage \(i)")
        }
        try await store.collect(occasions)
        let first = await store.worker.fetches
        #expect(first <= 3)
        let words = try store.count()
        #expect(words == 80)

        try await store.collect(occasions)   // the same screen again: nothing new, same cost
        let second = await store.worker.fetches - first
        #expect(second <= 3)
        let (wordsAgain, passages) = try (store.count(), store.occasionCount())
        #expect(wordsAgain == 80)
        #expect(passages == 70)
    }

    @Test func aBatchOfTranslationsCostsOneFetchAndOneSaveOffMain() async throws {
        let store = try VocabularyStore.inMemory()
        let sightings = (0..<40).map { Words.occasion([Words.weather], text: "句\($0)", id: UUID()) }
        try await store.collect(sightings)
        let (fetches, saves) = await (store.worker.fetches, store.worker.saves)
        try await store.setTranslationsInBackground(Dictionary(uniqueKeysWithValues: sightings.map { ($0.id, "t\($0.text)") }))
        #expect(await store.worker.fetches - fetches == 1)
        #expect(await store.worker.saves - saves == 1)
        #expect(await store.worker.mainThreadRuns == 0)
        let found = try await store.translations(forPassages: sightings.map(\.text), language: "zh-Hans", native: "en")
        #expect(found.count == 40 && found["句7"] == "t句7")
    }

    @Test func aTranslationSavedInTheBackgroundShowsOnAnOccasionTheMainContextHasLoaded() async throws {
        let store = try VocabularyStore.inMemory()
        let one = Words.occasion([Words.weather], text: "甲")
        try await store.collect([one])
        let loaded = try #require(try store.occasion(one.id))
        #expect(loaded.translation == nil)
        try await store.setTranslationsInBackground([one.id: "a"])
        #expect(loaded.translation == "a")
        #expect(try store.occasion(one.id)?.translation == "a")
    }

    @Test func translationLookupReadsNoWordsAndFindsByText() async throws {
        let store = try VocabularyStore.inMemory()
        let one = Words.occasion([Words.weather], text: "甲")
        try await store.collect([one])
        try await store.setTranslationsInBackground([one.id: "a"])
        let before = await store.worker.fetches
        #expect(try await store.translations(forPassages: ["甲", "乙"], language: "zh-Hans", native: "en") == ["甲": "a"])
        #expect(await store.worker.fetches - before == 1)
    }

    @Test func latencyTranslationLookupOn10000SightingsIsFast() async throws {
        let store = try VocabularyStore.inMemory()
        try store.seed(10_000, language: "zh-Hans", native: "en")
        #expect(try store.occasionCount() == 10_000)
        let texts = (0..<70).map { "passage \($0 * 100)" }
        var found: [String: String] = [:]
        let took = try await bestTime(within: .milliseconds(50)) {
            found = try await store.translations(forPassages: texts, language: "zh-Hans", native: "en")
        }
        #expect(found.count == 70)
        #expect(took < .milliseconds(50), "lookup took \(took)")
    }

    @Test func latencyStoredTextLookupOn10000SightingsIsFast() async throws {
        let store = try VocabularyStore.inMemory()
        try store.seed(10_000, language: "zh-Hans", native: "en")
        var isStored = false
        let took = try await bestTime(within: .milliseconds(50)) { isStored = try store.context.storedTexts(["passage 9999"], language: "zh-Hans", native: "en").contains("passage 9999") }
        #expect(isStored)
        #expect(took < .milliseconds(50), "storedText took \(took)")
    }

    /// Story 4: a search of 10,000 words loads only the rows that match (the match runs over the readings the
    /// store has already decoded once), off the main actor, and answers well inside 300 ms.
    @Test func latencySearchOf10000EntriesLoadsOnlyTheMatchedRows() async throws {
        let store = try VocabularyStore.inMemory()
        try store.seed(10_000, language: "zh-Hans", native: "en")
        _ = try await store.listItems(in: Words.chinese, native: "en", matching: "meaning 5")   // the first search reads every row once
        let before = await store.worker.rowsRead
        var found = try await store.listItems(in: Words.chinese, native: "en", matching: "meaning 99")
        #expect(found.count == 111)   // test meaning 99, 990-999, 9900-9999
        let rows = await store.worker.rowsRead - before
        #expect(rows == 111, "read \(rows) rows for 111 matches")
        let took = try await bestTime(within: .milliseconds(100)) {
            found = try await store.listItems(in: Words.chinese, native: "en", matching: "meaning 99")
        }
        #expect(took < .milliseconds(100), "search took \(took)")
        #expect(await store.worker.mainThreadRuns == 0)
        // Every word matches "ceshi": the worst case is the whole list.
        let all = try await bestTime(within: .milliseconds(300)) {
            found = try await store.listItems(in: Words.chinese, native: "en", matching: "ceshi")
        }
        #expect(found.count == 10_000)
        #expect(all < .milliseconds(300), "search matching every word took \(all)")
    }

    /// A word added after the first search is found by the next one.
    @Test func aWordCollectedAfterASearchIsFoundByTheNextSearch() async throws {
        let store = try VocabularyStore.inMemory()
        try await store.collect([Words.occasion([Words.weather], at: 1)])
        #expect(try await store.listItems(in: Words.chinese, native: "en", matching: "kafei").isEmpty)
        try await store.collect([Words.occasion([Words.coffee], at: 2)])
        #expect(try await store.listItems(in: Words.chinese, native: "en", matching: "kafei").map(\.text) == [Words.coffee.text])
    }

    /// A `@ModelActor` runs a job on the thread that enqueues it, so the store must hop off the main actor itself.
    @Test func everyWorkerCallRunsOffTheMainThread() async throws {
        let store = try VocabularyStore.inMemory()
        try await store.collect([Words.occasion([Words.weather], at: 1)])
        _ = try await store.listItems(in: Words.chinese, native: "en", matching: "tian")
        _ = try await store.translations(forPassages: ["x"], language: "zh-Hans", native: "en")
        try await store.setTranslationsInBackground([UUID(): "x"])
        try await store.removeOccasionInBackground(UUID())
        try await store.removeSighting(UUID())
        try await store.removeSightings(ofTexts: ["x"], language: "zh-Hans", native: "en")
        try await store.replaceTextInBackground(occasion: UUID(), with: "x", words: [], reading: nil,
                                                language: "zh-Hans", native: "en")
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func aStoreWrittenBeforeTheIndexOpensWithEveryEntryAndSighting() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "literacy-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try ModelContainer(for: Schema(versionedSchema: SchemaV2.self),
                                         configurations: ModelConfiguration(VocabularyStore.storeName,
                                                                            schema: Schema(versionedSchema: SchemaV2.self), url: url))
            let context = ModelContext(old)
            let entry = SchemaV2.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: Words.weather.readings,
                                           createdAt: Date(timeIntervalSince1970: 5), familiarity: .know)
            context.insert(entry)
            for i in 0..<5 {
                let occasion = SchemaV2.Occasion(id: UUID(), text: "passage \(i)", reading: "r", cropJPEG: Data([1, 2]),
                                                 origin: .keyboard, capturedAt: Date(timeIntervalSince1970: Double(i)))
                occasion.translation = "t\(i)"
                context.insert(occasion)
                occasion.entries.append(entry)
                entry.sightingCount += 1
            }
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.sightingCount == 5)
        #expect(entry.occasions.count == 5)
        #expect(entry.familiarity == .know)
        #expect(entry.readings == Words.weather.readings)
        #expect(try store.occasionCount() == 5)
        let seen = try #require(entry.occasions.first { $0.text == "passage 3" })
        #expect(seen.translation == "t3" && seen.reading == "r" && seen.cropJPEG == Data([1, 2]) && seen.origin == .keyboard)
        #expect(try await store.translations(forPassages: ["passage 3"], language: "zh-Hans", native: "en") == ["passage 3": "t3"])
        // SwiftData's lightweight migration does not create an index added in the new version.
        #expect(Self.indexNames(on: "ZOCCASION", at: url).contains("Z_Occasion_SwiftDataIndexOnBinarytext"))
        // Opening again changes nothing.
        _ = try VocabularyStore.local(at: url)
        #expect(Self.indexNames(on: "ZOCCASION", at: url).filter { $0.contains("text") }.count == 1)
    }

    /// The names of a table's indexes, read straight from the store file.
    static func indexNames(on table: String, at url: URL) -> [String] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT name FROM sqlite_master WHERE type='index' AND tbl_name=?", -1, &statement, nil) == SQLITE_OK
        else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, table, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        var names: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW { names.append(String(cString: sqlite3_column_text(statement, 0))) }
        return names
    }
}

@MainActor
struct SeedReplacingTests {
    @Test func replacingASeededListWithALargerOneLeavesTheLargerOne() throws {
        let store = try VocabularyStore.inMemory()
        try store.seed(3, language: "zh-Hans", native: "en")
        try store.seed(100, language: "zh-Hans", native: "en", replacing: true)
        #expect(try store.count() == 100)
    }
}
