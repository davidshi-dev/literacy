import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// The list moves into shared storage intact.
@MainActor
struct StoreMigrationTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "migration-\(UUID().uuidString)")
    var legacy: URL { folder.appending(path: "old/Vocabulary.store") }
    var group: URL { folder.appending(path: "group/Library/Application Support/Vocabulary.store") }

    init() throws {
        try FileManager.default.createDirectory(at: legacy.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    /// A legacy store holding two words and a crop, closed again, plus a support folder file.
    func makeLegacy() async throws {
        try await fill(VocabularyStore.local(at: legacy))
        let support = legacy.deletingLastPathComponent().appending(path: ".Vocabulary_SUPPORT/_EXTERNAL_DATA")
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try Data("crop".utf8).write(to: support.appending(path: "abc"))
    }

    func fill(_ store: VocabularyStore) async throws {
        try await store.collect([Words.occasion([Words.weather, Words.today])])
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// an extension opens the shared list only if the app already made it.
    @Test func existingStoreIsNilAndNotCreatedWhenTheFileIsMissing() throws {
        #expect(try VocabularyStore.existing(at: group) == nil)
        #expect(!exists(group))
    }

    @Test func existingStoreOpensAStoreThatIsThere() async throws {
        try await makeLegacy()
        let store = try #require(try VocabularyStore.existing(at: legacy))
        #expect(try store.count() == 2)
    }

    @Test func nothingToMoveWithoutALegacyStore() async throws {
        #expect(try StoreMigration.run(legacy: legacy, group: group) == .notNeeded)
        #expect(!exists(group))
    }

    @Test func movesStoreAndSupportFolderAndRemovesTheOldFiles() async throws {
        try await makeLegacy()
        #expect(try StoreMigration.run(legacy: legacy, group: group) == .moved(entries: 2, occasions: 1))
        let moved = try VocabularyStore.local(at: group)
        #expect(try moved.count() == 2)
        #expect(try moved.entry(for: "天气")?.occasions.first?.cropJPEG == Data([0xFF, 0xD8]))
        #expect(exists(group.deletingLastPathComponent().appending(path: ".Vocabulary_SUPPORT/_EXTERNAL_DATA/abc")))
        #expect(!exists(legacy))
        #expect(!exists(legacy.deletingLastPathComponent().appending(path: ".Vocabulary_SUPPORT")))
    }

    @Test func leavesAnExistingGroupStoreAlone() async throws {
        try await makeLegacy()
        try FileManager.default.createDirectory(at: group.deletingLastPathComponent(), withIntermediateDirectories: true)
        try await fill(VocabularyStore.local(at: group))
        #expect(try StoreMigration.run(legacy: legacy, group: group) == .notNeeded)
        #expect(exists(legacy))
    }

    @Test func aSecondRunIsANoOp() async throws {
        try await makeLegacy()
        _ = try StoreMigration.run(legacy: legacy, group: group)
        #expect(try StoreMigration.run(legacy: legacy, group: group) == .notNeeded)
        #expect(try VocabularyStore.local(at: group).count() == 2)
    }

    @Test func keepsTheOldFilesWhenTheCopyCannotBeVerified() async throws {
        try Data("not a store".utf8).write(to: legacy)
        #expect(try StoreMigration.run(legacy: legacy, group: group) == .kept)
        #expect(exists(legacy))
        #expect(!exists(group))
    }

    /// A store written as SchemaV4: two words (one scheduled, with two answers) and a sighting with a crop.
    func writeV4Store(at url: URL) throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(VocabularyStore.storeName, schema: schema, url: url))
        let context = ModelContext(container)
        let weather = SchemaV4.WordEntry(language: "zh-Hans", native: "en", text: "天气", readings: Words.weather.readings,
                                         createdAt: Date(timeIntervalSince1970: 1), familiarity: .confident)
        let today = SchemaV4.WordEntry(language: "zh-Hans", native: "en", text: "今天", readings: Words.today.readings,
                                       createdAt: Date(timeIntervalSince1970: 2))
        let occasion = SchemaV4.Occasion(id: UUID(), text: "今天天气", cropJPEG: Data([0xFF, 0xD8]), origin: .screenshot,
                                         capturedAt: Date(timeIntervalSince1970: 3))
        [weather, today].forEach(context.insert)
        context.insert(occasion)
        for entry in [weather, today] { entry.occasions.append(occasion); entry.sightingCount = 1 }
        weather.stability = 4.5
        weather.difficulty = 6
        weather.run = 3
        weather.dueAt = Date(timeIntervalSince1970: 100)
        weather.lastAnsweredAt = Date(timeIntervalSince1970: 50)
        weather.introducedAt = Date(timeIntervalSince1970: 40)
        context.insert(SchemaV4.PracticeAnswer(entry: weather, answeredAt: Date(timeIntervalSince1970: 40), kind: .read, correct: true))
        context.insert(SchemaV4.PracticeAnswer(entry: weather, answeredAt: Date(timeIntervalSince1970: 50), kind: .read, correct: false))
        try context.save()
    }

    @Test func aSchemaV4StoreOpensAsV5WithEverythingIntactAndNoAnswerARepeat() async throws {
        try writeV4Store(at: legacy)
        let store = try VocabularyStore.local(at: legacy)
        #expect(try store.count() == 2 && store.occasionCount() == 1)
        let weather = try #require(try store.entry(for: "天气"))
        #expect(weather.familiarity == .confident)
        #expect(weather.stability == 4.5 && weather.difficulty == 6 && weather.run == 3)
        #expect(weather.dueAt == Date(timeIntervalSince1970: 100) && weather.introducedAt == Date(timeIntervalSince1970: 40))
        #expect(weather.occasions.first?.cropJPEG == Data([0xFF, 0xD8]))
        #expect(weather.answers.count == 2)
        #expect(weather.answers.allSatisfy { !$0.isRepeat })
        #expect(try await store.worker.readAnswerCount(for: weather.persistentModelID) == 2)
    }

    /// The app opens the store through the move into shared storage, which verifies the copy.
    @Test func aSchemaV4StoreMovesIntoSharedStorageAndOpensAsV5() async throws {
        try writeV4Store(at: legacy)
        #expect(try StoreMigration.run(legacy: legacy, group: group) == .moved(entries: 2, occasions: 1))
        let moved = try VocabularyStore.local(at: group)
        #expect(try moved.entry(for: "天气")?.answers.count == 2)
    }
}
