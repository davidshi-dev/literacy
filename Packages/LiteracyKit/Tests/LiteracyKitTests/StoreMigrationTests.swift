import Foundation
import Testing
@testable import LiteracyKit

/// 004-keyboard-translate-and-capture FR-020, SC-008: the list moves into shared storage intact.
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
}
