import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 008 Story 2: a V8 store opens with every row, its sightings have no numbers, and a new sighting keeps them.
@MainActor
struct SchemaV9MigrationTests {
    @Test func aV8StoreFileOpensKeepsEveryRowAndTakesNumbersOnNewSightings() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "v8-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        let old = UUID()
        do {
            let schema = Schema(versionedSchema: SchemaV8.self)
            let v8 = try ModelContainer(for: schema, configurations: ModelConfiguration("Vocabulary", schema: schema, url: url))
            let context = ModelContext(v8)
            let entry = SchemaV6.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now, familiarity: .know)
            let occasion = SchemaV6.Occasion(id: old, text: "天气好", cropJPEG: nil, origin: .screenshot, capturedAt: .now)
            context.insert(entry)
            context.insert(occasion)
            entry.occasions.append(occasion)
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        #expect(try store.entry(for: "天气")?.familiarity == .know)
        #expect(try store.entry(for: "天气")?.occasions.count == 1)
        let before = try #require(await store.reportSighting(old))
        #expect(before.numbers == nil)

        let numbers = PassageRecord(confidence: 0.4, relativeHeight: 0.8, characters: 3, kept: false, reason: "lowConfidence")
        let fresh = UUID()
        let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "好"]))
        _ = try await store.collect([NewOccasion(id: fresh, text: "好天气", cropJPEG: nil, origin: .screenshot,
                                                 words: chinese.segmenter.words(in: "好天气"), numbers: numbers)],
                                    language: chinese, native: "en")
        let found = try #require(await store.reportSighting(fresh))
        #expect(found.numbers == numbers)
    }
}
