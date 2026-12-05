import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 022 data model: a V7 store opens through the stages to the live schema and keeps every row.
@MainActor
struct SchemaV8MigrationTests {
    @Test func aV7StoreFileOpensAndKeepsEveryRow() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "v7-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        do {
            let schema = Schema(versionedSchema: SchemaV7.self)
            let v7 = try ModelContainer(for: schema, configurations: ModelConfiguration("Vocabulary", schema: schema, url: url))
            let context = ModelContext(v7)
            context.insert(SchemaV6.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now, familiarity: .know))
            context.insert(SchemaV7.CharacterHook(language: "zh-Hans", character: "天", native: "en", text: "big sky", isEdited: true, updatedAt: .now))
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        #expect(try store.entry(for: "天气")?.familiarity == .know)
        #expect(try store.context.fetchCount(FetchDescriptor<CharacterHook>()) == 1)
    }
}
