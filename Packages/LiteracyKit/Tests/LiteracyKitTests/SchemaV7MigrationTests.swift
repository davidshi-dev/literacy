import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 022 data model: the store gains `CharacterHook` through a lightweight stage and keeps every row; edits are kept.
@MainActor
struct SchemaV7MigrationTests {
    @Test func aV6StoreFileOpensAndKeepsEveryRow() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "v6-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        do {
            let schema = Schema(versionedSchema: SchemaV6.self)
            let v6 = try ModelContainer(for: schema, configurations: ModelConfiguration("Vocabulary", schema: schema, url: url))
            let context = ModelContext(v6)
            let entry = SchemaV6.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now, familiarity: .know)
            let occasion = SchemaV6.Occasion(id: UUID(), text: "天气好", cropJPEG: nil, origin: .screenshot, capturedAt: .now)
            context.insert(entry)
            context.insert(occasion)
            occasion.entries.append(entry)
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.familiarity == .know)
        #expect(entry.occasions.count == 1)
        #expect(try store.context.fetchCount(FetchDescriptor<CharacterHook>()) == 0)
        #expect(try await store.hook(for: "天", language: "zh-Hans", native: "en") == nil)
    }

    @Test func aModelHookNeverOverwritesAnEditUnlessAsked() async throws {
        let store = try VocabularyStore.inMemory()
        try await store.saveModelHook("model one", for: "天", language: "zh-Hans", native: "en")
        #expect(try await store.hook(for: "天", language: "zh-Hans", native: "en") == StoredHook(text: "model one", isEdited: false))
        try await store.saveModelHook("model two", for: "天", language: "zh-Hans", native: "en")   // no edit yet: replaced
        try await store.saveEditedHook("mine", for: "天", language: "zh-Hans", native: "en")
        let kept = try await store.saveModelHook("model three", for: "天", language: "zh-Hans", native: "en")
        #expect(kept == StoredHook(text: "mine", isEdited: true))
        #expect(try await store.hook(for: "天", language: "zh-Hans", native: "en") == StoredHook(text: "mine", isEdited: true))
        try await store.saveModelHook("model four", for: "天", language: "zh-Hans", native: "en", replacingEdit: true)
        #expect(try await store.hook(for: "天", language: "zh-Hans", native: "en") == StoredHook(text: "model four", isEdited: false))
        #expect(try await store.hook(for: "天", language: "zh-Hans", native: "fr") == nil)
        #expect(try await store.hook(for: "天", language: "ja", native: "en") == nil)
        try await store.saveModelHook("ja hook", for: "天", language: "ja", native: "en")
        #expect(try await store.hook(for: "天", language: "zh-Hans", native: "en") == StoredHook(text: "model four", isEdited: false))   // one hook per character and native language
        #expect(try store.context.fetchCount(FetchDescriptor<CharacterHook>()) == 2)
        #expect(await store.worker.mainThreadRuns == 0)
    }
}
