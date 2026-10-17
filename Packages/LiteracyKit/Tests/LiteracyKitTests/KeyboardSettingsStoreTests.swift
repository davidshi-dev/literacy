import Foundation
import Testing
@testable import LiteracyKit

struct KeyboardSettingsStoreTests {
    @Test func hapticsAreOnUntilTurnedOffAndTheChoiceIsKept() {
        let suite = "KeyboardSettingsStoreTests.\(UUID().uuidString)"
        let store = KeyboardSettingsStore(defaults: UserDefaults(suiteName: suite)!)
        #expect(store.haptics)
        store.haptics = false
        #expect(!KeyboardSettingsStore(defaults: UserDefaults(suiteName: suite)!).haptics)
    }
}

struct LearnedChoicesTests {
    private func choices() throws -> LearnedChoices {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("learned-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return LearnedChoices(directory: directory, defaults: UserDefaults(suiteName: "LearnedChoicesTests.\(UUID().uuidString)")!)
    }

    @Test func nothingIsLearnedUntilTheEngineStoresAChoice() throws {
        let choices = try choices()
        #expect(!choices.hasLearned)
        let userdb = choices.directory.appendingPathComponent("literacy_pinyin.userdb")
        try FileManager.default.createDirectory(at: userdb, withIntermediateDirectories: true)
        try Data(count: LearnedChoices.emptyDatabaseBytes).write(to: userdb.appendingPathComponent("000005.ldb"))
        #expect(!choices.hasLearned, "the engine's settings alone are not a choice")
        try Data(count: 50).write(to: userdb.appendingPathComponent("000006.log"))
        #expect(choices.hasLearned)
    }

    @Test func clearingEmptiesTheFolderAndChangesTheStamp() throws {
        let choices = try choices()
        let userdb = choices.directory.appendingPathComponent("literacy_pinyin.userdb")
        try FileManager.default.createDirectory(at: userdb, withIntermediateDirectories: true)
        try Data(count: 500).write(to: userdb.appendingPathComponent("000005.ldb"))
        try Data(count: 5).write(to: choices.directory.appendingPathComponent("user.yaml"))
        #expect(choices.hasLearned)
        let before = choices.clearedStamp

        choices.clear()
        #expect(!choices.hasLearned)
        #expect(try FileManager.default.contentsOfDirectory(atPath: choices.directory.path).isEmpty)
        #expect(choices.clearedStamp != before)
        let first = choices.clearedStamp
        choices.clear()
        #expect(choices.clearedStamp != first, "every clearing is a new stamp, so a running keyboard sees it")
    }
}
