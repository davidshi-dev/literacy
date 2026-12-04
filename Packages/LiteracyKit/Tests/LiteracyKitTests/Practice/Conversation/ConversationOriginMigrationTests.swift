import Foundation
import SwiftData
import Testing
@testable import LiteracyKit

/// 013: `CaptureOrigin.conversation` is an added raw value, no new schema. A store copy written before it opens with
/// every row, and takes a conversation sighting beside the old ones.
@MainActor
struct ConversationOriginMigrationTests {
    @Test func aStoreWrittenBeforeTheConversationOriginOpensAndTakesOne() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "conv-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Vocabulary.store")
        do {
            let store = try VocabularyStore.local(at: url)
            try await store.collect([Words.occasion([Words.weather], text: "天气", origin: .wordOfTheHour)], language: Words.chinese, native: "en")
        }
        let store = try VocabularyStore.local(at: url)
        #expect(try store.entry(for: "天气")?.occasions.map(\.origin) == [.wordOfTheHour])
        try await store.collect([Words.occasion([Words.weather], text: "天气好。", origin: .conversation)], language: Words.chinese, native: "en")
        #expect(Set(try #require(try store.entry(for: "天气")).occasions.map(\.origin)) == [.wordOfTheHour, .conversation])
    }
}
