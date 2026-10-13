import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// A list written before practice (SchemaV2; V3 only added an index) opens with practice's fields empty.
@MainActor
struct PracticeMigrationTests {
    @Test func aStoreWrittenBeforePracticeOpensWithEveryWordAndNoPracticeState() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "literacy-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let schema = Schema(versionedSchema: SchemaV2.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(VocabularyStore.storeName, schema: schema, url: url))
            let context = ModelContext(old)
            for (i, level) in [Familiarity.unfamiliar, .confident, .fullyFamiliar].enumerated() {
                context.insert(SchemaV2.WordEntry(language: "zh-Hans", native: "en", text: "词\(i)", readings: Words.weather.readings,
                                                  createdAt: Date(timeIntervalSince1970: Double(i)), familiarity: level))
            }
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        #expect(try store.count() == 3)
        let entry = try #require(try store.entry(for: "词1"))
        #expect(entry.familiarity == .confident)
        #expect(entry.run == 0)
        #expect(entry.stability == nil && entry.difficulty == nil && entry.dueAt == nil)
        #expect(entry.lastAnsweredAt == nil && entry.introducedAt == nil)
        #expect(entry.answers.isEmpty)
        #expect(entry.learningStatus == .new)
        for table in ["ZWORDENTRY"] {
            let names = VocabularyScaleTests.indexNames(on: table, at: url)
            #expect(names.contains { $0.contains("dueAt") } && names.contains { $0.contains("introducedAt") })
        }
    }
}
