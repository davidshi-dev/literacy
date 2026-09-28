import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct VocabularyStoreTests {
    let store: VocabularyStore
    let weather = WordToken(text: "天气", readings: [Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])])
    let today = WordToken(text: "今天", readings: [Reading(pinyin: "jīn tiān", pinyinPlain: "jintian", definitions: ["today"])])

    init() throws {
        store = try VocabularyStore.inMemory()
    }

    func source(_ sentence: String = "今天天气很好", at date: Date = Date(timeIntervalSince1970: 1_000)) -> NewSource {
        NewSource(sentence: sentence, cropJPEG: Data([0xFF, 0xD8]), origin: .screenshot, capturedAt: date)
    }

    @Test func savesNewWordsWithSourceAndDefaults() throws {
        try store.save([weather, today], source: source())
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.readings == weather.readings)
        #expect(entry.tier == .now)
        #expect(entry.learningStatus == .new)
        #expect(entry.createdAt == Date(timeIntervalSince1970: 1_000))
        #expect(entry.sources.map(\.sentence) == ["今天天气很好"])
        #expect(entry.sources.first?.origin == .screenshot)
        #expect(entry.sources.first?.cropJPEG == Data([0xFF, 0xD8]))
        #expect(try store.count() == 2)
    }

    @Test func resavingExistingWordChangesNothing() throws {
        try store.save([weather], source: source())
        let added = try store.save([weather, today], source: source("天气预报说会下雨", at: Date(timeIntervalSince1970: 2_000)))
        #expect(added == 1)
        #expect(try store.count() == 2)
        let entry = try #require(try store.entry(for: "天气"))
        #expect(entry.sources.map(\.sentence) == ["今天天气很好"])
    }

    @Test func reportsHowManyWordsWereAdded() throws {
        #expect(try store.save([weather, today, weather], source: source()) == 2)
        #expect(try store.save([weather], source: source()) == 0)
    }

    @Test func repeatedWordInOneSaveCreatesOneSource() throws {
        try store.save([weather, weather], source: source())
        #expect(try store.entry(for: "天气")?.sources.count == 1)
    }

    @Test func ignoresNonChineseTokens() throws {
        try store.save([WordToken(text: "iPhone", readings: []), WordToken(text: "", readings: [])], source: source())
        #expect(try store.count() == 0)
    }

    @Test func reportsWhichWordsAreAlreadySaved() throws {
        try store.save([weather], source: source())
        #expect(try store.savedSet(among: ["天气", "今天", "很"]) == ["天气"])
    }
}

@MainActor
struct VocabularyStoreDiskTests {
    @Test func localStorePersistsAcrossInstances() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "literacy-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let word = WordToken(text: "天气", readings: [])
        try VocabularyStore.local(at: url).save([word], source: NewSource(sentence: "天气", cropJPEG: Data(), origin: .screenshot))
        #expect(try VocabularyStore.local(at: url).count() == 1)
    }
}
