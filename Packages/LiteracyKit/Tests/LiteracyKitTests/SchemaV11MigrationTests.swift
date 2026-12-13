import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 021: a copy of a V10 store opens with `Occasion.rereadAt` added and every row kept.
@MainActor
struct SchemaV11MigrationTests {
    @Test func aV10StoreCopyOpensKeepsItsWordsAndSightingsAndHasNoRereadDates() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "v10-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        do {
            let schema = Schema(versionedSchema: SchemaV10.self)
            let v10 = try ModelContainer(for: schema, configurations: ModelConfiguration("Vocabulary", schema: schema, url: url))
            let context = ModelContext(v10)
            let entry = SchemaV9.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now, familiarity: .know)
            let occasion = SchemaV9.Occasion(id: UUID(), text: "今天天气很好", cropJPEG: nil, origin: .screenshot, capturedAt: .now)
            context.insert(entry)
            context.insert(occasion)
            entry.occasions.append(occasion)
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.familiarity == .know)
        #expect(entry.occasions.map(\.text) == ["今天天气很好"])
        #expect(entry.occasions.allSatisfy { $0.rereadAt == nil })
    }
}
