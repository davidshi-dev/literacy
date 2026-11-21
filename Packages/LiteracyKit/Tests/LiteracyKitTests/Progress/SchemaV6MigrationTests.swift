import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 020 data model: the store gains `WeekSummary` through a lightweight stage and keeps every row.
@MainActor
struct SchemaV6MigrationTests {
    @Test func aV5StoreFileOpensAndKeepsEveryRow() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "v5-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        do {
            let v5 = try ModelContainer(for: Schema(versionedSchema: SchemaV5.self),
                                        configurations: ModelConfiguration("Vocabulary", schema: Schema(versionedSchema: SchemaV5.self), url: url))
            let context = ModelContext(v5)
            let entry = SchemaV5.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: [], createdAt: .now, familiarity: .know)
            let occasion = SchemaV5.Occasion(id: UUID(), text: "天气好", cropJPEG: nil, origin: .screenshot, capturedAt: .now)
            context.insert(entry)
            context.insert(occasion)
            occasion.entries.append(entry)
            context.insert(SchemaV5.PracticeAnswer(entry: entry, answeredAt: .now, kind: .read, correct: true))
            try context.save()
        }
        let store = try VocabularyStore.local(at: url)
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.familiarity == .know)
        #expect(entry.occasions.count == 1)
        #expect(entry.answers.count == 1)
        #expect(entry.answers.first?.familiarityAfter == nil)   // the new field is empty on old rows
        #expect(try store.context.fetchCount(FetchDescriptor<WeekSummary>()) == 0)
        _ = try await store.progress(language: "zh-Hans", native: "en", clock: SystemWallClock())
        #expect(try store.context.fetchCount(FetchDescriptor<WeekSummary>()) == 0)   // the first week is still open
    }
}
