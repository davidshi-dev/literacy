import Foundation
import LiteracyKit

/// Long-lived services shared by the screens.
@MainActor
final class AppServices {
    static let appGroupID = "group.com.davidshi.literacy"

    let store: VocabularyStore
    let segmenter: Segmenter
    let pipeline = CapturePipeline()

    init() {
        store = Self.makeStore()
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
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil {
                return try VocabularyStore.shared(appGroupID: appGroupID)
            }
            let folder = URL.applicationSupportDirectory
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try VocabularyStore.local(at: folder.appending(path: "Literacy.store"))
        } catch {
            fatalError("Couldn't open the To Learn store: \(error)")
        }
    }
}
