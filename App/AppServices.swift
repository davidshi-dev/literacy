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
        do {
            store = try VocabularyStore.shared(appGroupID: Self.appGroupID)
        } catch {
            // Only expected before the App Group is provisioned (paid developer account).
            Logger().error("App Group store unavailable, using in-memory store: \(error)")
            store = try! VocabularyStore.inMemory()
        }
        do {
            segmenter = Segmenter(dictionary: try CEDICTDictionary.bundled())
        } catch {
            fatalError("Bundled dictionary missing: \(error)")
        }
    }
}
