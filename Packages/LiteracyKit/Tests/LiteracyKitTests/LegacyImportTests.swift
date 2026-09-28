import Foundation
import Testing
@testable import LiteracyKit

/// `Fixtures/legacy-v1` is a store written by feature 001's code (commit f8b7115): 天气 (Now,
/// sources "今天天气很好"@1000 and "天气预报"@2000), 今天 (Later, "今天天气很好"@1000, saved in
/// the same "Add all" as 天气), 咖啡 (Rarely, "喝咖啡"@3000 with a 200 KB crop in external storage).
@MainActor
struct LegacyImportTests {
    let folder: URL
    let legacyURL: URL
    let store: VocabularyStore

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "legacy-\(UUID().uuidString)")
        let fixture = try #require(Bundle.module.resourceURL?.appending(path: "Fixtures/legacy-v1"))
        try FileManager.default.copyItem(at: fixture, to: folder)
        legacyURL = folder.appending(path: "Literacy.store")
        store = try VocabularyStore.inMemory()
    }

    @Test func importsEntriesWithLanguageAndMappedFamiliarity() throws {
        #expect(try store.importLegacy(from: legacyURL) == 3)
        let weather = try #require(try store.entry(for: "天气"))
        #expect(weather.language == "zh-Hans")
        #expect(weather.native == "en")
        #expect(weather.familiarity == .unfamiliar)
        #expect(weather.readings.first?.pinyin == "tiān qì")
        #expect(weather.createdAt == Date(timeIntervalSince1970: 1_000))
        #expect(try store.entry(for: "今天")?.familiarity == .know)
        #expect(try store.entry(for: "咖啡")?.familiarity == .fullyFamiliar)
    }

    @Test func sourcesSavedTogetherBecomeOneOccasion() throws {
        try store.importLegacy(from: legacyURL)
        #expect(try store.occasionCount() == 3)
        let weather = try #require(try store.entry(for: "天气"))
        #expect(weather.sightingCount == 2)
        #expect(Set(weather.occasions.map(\.text)) == ["今天天气很好", "天气预报"])
        let shared = try #require(weather.occasions.first { $0.text == "今天天气很好" })
        #expect(Set(shared.entries.map(\.text)) == ["天气", "今天"])
        #expect(shared.cropJPEG == Data(repeating: 0xAA, count: 64))
        #expect(shared.capturedAt == Date(timeIntervalSince1970: 1_000))
        #expect(try store.entry(for: "今天")?.sightingCount == 1)
    }

    @Test func carriesExternallyStoredCrops() throws {
        try store.importLegacy(from: legacyURL)
        let crop = try #require(try store.entry(for: "咖啡")?.occasions.first?.cropJPEG)
        #expect(crop.count == 200_000)
        #expect(crop[1] == 31)
    }

    @Test func missingLegacyStoreThrowsAndCreatesNothing() throws {
        #expect(throws: LegacyImportError.missing) {
            try store.importLegacy(from: folder.appending(path: "nope.store"))
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "nope.store").path))
        #expect(try store.count() == 0)
    }

    @Test func refusesToImportIntoANonEmptyStore() throws {
        try store.collect([Words.occasion([Words.weather])])
        #expect(throws: LegacyImportError.targetNotEmpty) { try store.importLegacy(from: legacyURL) }
        #expect(try store.count() == 1)
    }

    @Test func removesLegacyFilesIncludingExternalStorage() throws {
        try VocabularyStore.removeLegacyFiles(at: legacyURL)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(left.isEmpty)
    }
}
