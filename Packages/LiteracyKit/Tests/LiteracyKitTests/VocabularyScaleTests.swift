import Foundation
import SQLite3
import SwiftData
import Testing
@testable import LiteracyKit

/// 001-screenshot-translate-and-capture FR-046, FR-049, FR-050, SC-016: the store stays fast as the list grows, and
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

    @Test func translationLookupReadsNoWordsAndFindsByText() async throws {
        let store = try VocabularyStore.inMemory()
        let one = Words.occasion([Words.weather], text: "甲")
        try await store.collect([one])
        try store.setTranslations([one.id: "a"])
        let before = await store.worker.fetches
        #expect(try await store.translations(forPassages: ["甲", "乙"], language: "zh-Hans", native: "en") == ["甲": "a"])
        #expect(await store.worker.fetches - before == 1)
    }

    @Test func storedTextLookupOn10000SightingsIsFast() async throws {
        let store = try VocabularyStore.inMemory()
        let entry = VocabEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now)
        store.context.insert(entry)
        for i in 0..<10_000 {
            let occasion = Occasion(id: UUID(), text: "passage \(i)", cropJPEG: nil, origin: .screenshot, capturedAt: .now)
            occasion.translation = "t\(i)"
            store.context.insert(occasion)
            store.context.link(entry, occasion)
        }
        try store.context.save()
        let texts = (0..<70).map { "passage \($0 * 100)" }
        // Best of three, so a busy machine running the other tests does not fail a timing check.
        let clock = ContinuousClock()
        var translation = Duration.seconds(1), stored = Duration.seconds(1)
        for _ in 0..<3 {
            let start = clock.now
            let found = try await store.translations(forPassages: texts, language: "zh-Hans", native: "en")
            translation = min(translation, clock.now - start)
            #expect(found.count == 70)
            let again = clock.now
            let isStored = try store.storedText("passage 9999", language: "zh-Hans", native: "en")
            stored = min(stored, clock.now - again)
            #expect(isStored)
        }
        #expect(translation < .milliseconds(50))
        #expect(stored < .milliseconds(50))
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
        // SwiftData's lightweight migration does not create an index added in the new version (FR-050).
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
