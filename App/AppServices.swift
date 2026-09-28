import Foundation
import LiteracyKit
import os

/// Long-lived services shared by the screens.
@MainActor
final class AppServices {
    static let appGroupID = "group.com.davidshi.literacy"

    let store: VocabularyStore
    let segmenter: Segmenter
    let pipeline = CapturePipeline()

    init() {
        store = Self.makeStore()
        // Load the translation model now (~1 s on first use) so it overlaps reading the
        // screenshot rather than following it.
        Task { [pipeline] in await pipeline.warmUp() }
        do {
            segmenter = Segmenter(dictionary: try CEDICTDictionary.bundled())
        } catch {
            fatalError("Bundled dictionary missing: \(error)")
        }
    }

    /// App Group store when entitled; otherwise (Personal Team signing) the app's own container.
    /// Words saved there must be moved into the group once it is enabled.
    private static func makeStore() -> VocabularyStore {
        do {
            let store: VocabularyStore
            let legacy: URL
            if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
                store = try VocabularyStore.shared(appGroupID: appGroupID)
                legacy = group.appending(path: "Library/Application Support/default.store")
            } else {
                let folder = URL.applicationSupportDirectory
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                store = try VocabularyStore.local(at: folder.appending(path: "Vocabulary.store"))
                legacy = folder.appending(path: "Literacy.store")
            }
            importLegacy(from: legacy, into: store)
            return store
        } catch {
            fatalError("Couldn't open the To Learn store: \(error)")
        }
    }

    /// One-time move of feature 001's store (003 research R3). Its files are deleted only after
    /// a verified import; on failure they stay for the next launch or a manual rescue.
    private static func importLegacy(from url: URL, into store: VocabularyStore) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let log = Logger(subsystem: "com.davidshi.literacy", category: "store")
        do {
            let count = try store.importLegacy(from: url)
            try VocabularyStore.removeLegacyFiles(at: url)
            log.notice("Imported \(count) words from the 001 store")
            #if DEBUG
            Diagnostics.append("import 001 store: \(count) words")
            #endif
        } catch {
            log.error("001 store import failed: \(error, privacy: .public)")
            #if DEBUG
            Diagnostics.append("import 001 store failed: \(error)")
            #endif
        }
    }
}
