import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 022 cut: a copy of a V9 store with part-card state opens, keeps its words and hooks, and no longer holds the part rows.
@MainActor
struct SchemaV10MigrationTests {
    @Test func aV9StoreCopyWithPartProgressOpensKeepsEveryOtherRowAndDropsThePartRows() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "v9-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        do {
            let schema = Schema(versionedSchema: SchemaV9.self)
            let v9 = try ModelContainer(for: schema, configurations: ModelConfiguration("Vocabulary", schema: schema, url: url))
            let context = ModelContext(v9)
            context.insert(SchemaV9.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now, familiarity: .know))
            context.insert(SchemaV7.CharacterHook(language: "zh-Hans", character: "天", native: "en", text: "big sky", isEdited: true, updatedAt: .now))
            context.insert(SchemaV8.PartProgress(language: "zh-Hans", part: "氵", native: "en"))
            try context.save()
            #expect(try context.fetchCount(FetchDescriptor<SchemaV8.PartProgress>()) == 1)
        }
        let store = try VocabularyStore.local(at: url)
        #expect(try store.entry(for: "天气")?.familiarity == .know)
        #expect(try store.context.fetchCount(FetchDescriptor<CharacterHook>()) == 1)
        #expect(!store.context.container.schema.entities.contains { $0.name == "PartProgress" }, "the part-card model is gone")
    }
}
