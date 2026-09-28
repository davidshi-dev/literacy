import Foundation
import LiteracyKit

/// Long-lived services shared by the screens.
@MainActor
final class AppServices {
    static let appGroupID = "group.com.davidshi.literacy"

    let store: VocabularyStore
    let languages: LanguageSettings

    /// Built per capture so a language change applies to the next screenshot (spec 005 FR-007).
    var pipeline: CapturePipeline {
        CapturePipeline(language: languages.language, native: languages.native)
    }

    var segmenter: any WordSegmenting { languages.language.segmenter }

    init() {
        store = Self.makeStore()
        do {
            languages = try LanguageSettings()
        } catch {
            fatalError("Bundled dictionary missing: \(error)")
        }
        warmUp()
        Task { [languages] in
            await languages.resetNativeIfUnsupported(catalog: SystemTranslationCatalog())
        }
    }

    /// Load the translation model now (~1 s on first use) so it overlaps reading the
    /// screenshot rather than following it. Again after the native language changes.
    func warmUp() {
        Task { [pipeline] in await pipeline.warmUp() }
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
