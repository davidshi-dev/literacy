import Foundation
import Testing
@testable import LiteracyKit

/// 004-keyboard-translate-and-capture FR-020: the To Learn list moves to the App Group with every word kept.
struct StoreLocationTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "store-location-\(UUID().uuidString)")
    var privateStore: URL { root.appending(path: "private/Vocabulary.store") }
    var groupStore: URL { root.appending(path: "group/Library/Application Support/Vocabulary.store") }

    /// A store's three files, each holding its own name so a move can be checked.
    func make(_ url: URL, suffixes: [String] = ["", "-wal", "-shm"]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        for suffix in suffixes {
            try Data((url.lastPathComponent + suffix).utf8).write(to: URL(filePath: url.path + suffix))
        }
    }

    func exists(_ url: URL, _ suffix: String = "") -> Bool {
        FileManager.default.fileExists(atPath: url.path + suffix)
    }

    @Test func movesAPrivateStoreWithItsJournalFiles() throws {
        try make(privateStore)
        #expect(StoreLocation.moveIntoGroup(from: privateStore, to: groupStore) == .group)
        for suffix in ["", "-wal", "-shm"] {
            #expect(!exists(privateStore, suffix))
            #expect(try String(contentsOf: URL(filePath: groupStore.path + suffix), encoding: .utf8) == "Vocabulary.store" + suffix)
        }
    }

    @Test func movesAStoreWithoutJournalFiles() throws {
        try make(privateStore, suffixes: [""])
        #expect(StoreLocation.moveIntoGroup(from: privateStore, to: groupStore) == .group)
        #expect(exists(groupStore))
        #expect(!exists(groupStore, "-wal"))
    }

    @Test func leavesAnExistingGroupStoreAndThePrivateFilesAlone() throws {
        try make(privateStore)
        try make(groupStore, suffixes: [""])
        #expect(StoreLocation.moveIntoGroup(from: privateStore, to: groupStore) == .group)
        #expect(exists(privateStore))
        #expect(try String(contentsOf: groupStore, encoding: .utf8) == "Vocabulary.store")
    }

    @Test func aFreshInstallHasNothingToMove() {
        #expect(StoreLocation.moveIntoGroup(from: privateStore, to: groupStore) == .group)
        #expect(!exists(groupStore))
    }

    @Test func aFailedMoveKeepsThePrivateStore() throws {
        try make(privateStore)
        // The group's parent is a file, so the folder for the store cannot be made.
        try FileManager.default.createDirectory(at: root.appending(path: "group"), withIntermediateDirectories: true)
        try Data().write(to: root.appending(path: "group/Library"))
        #expect(StoreLocation.moveIntoGroup(from: privateStore, to: groupStore) == .privateStore)
        for suffix in ["", "-wal", "-shm"] { #expect(exists(privateStore, suffix)) }
    }

    @Test func aHalfFinishedMoveIsRolledBack() throws {
        try make(privateStore)
        // A directory where the journal file must go makes the second move fail.
        try FileManager.default.createDirectory(at: URL(filePath: groupStore.path + "-wal"), withIntermediateDirectories: true)
        #expect(StoreLocation.moveIntoGroup(from: privateStore, to: groupStore) == .privateStore)
        for suffix in ["", "-wal", "-shm"] { #expect(exists(privateStore, suffix)) }
        #expect(!exists(groupStore))
    }

    @Test func theExtensionOpensOnlyAnExistingGroupStore() throws {
        #expect(!StoreLocation.groupStoreExists(at: groupStore))
        try make(groupStore, suffixes: [""])
        #expect(StoreLocation.groupStoreExists(at: groupStore))
    }
}
