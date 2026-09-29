import CoreGraphics
import Foundation
import LiteracyKit
import os

/// Long-lived services shared by the screens.
@MainActor
final class AppServices {
    /// One per process: the app's screens and the background card intent share it.
    static let shared = AppServices()
    static let appGroupID = "group.com.davidshi.literacy"

    let store: VocabularyStore
    let languages: LanguageSettings

    /// Built per capture so a language change applies to the next screenshot (spec 005 FR-007).
    var pipeline: CapturePipeline {
        CapturePipeline(language: languages.language, native: languages.native)
    }

    var segmenter: any WordSegmenting { languages.language.segmenter }

    /// A capture of `image` in the current languages, however it will be shown.
    func captureSession(for image: CGImage) -> CaptureSession {
        CaptureSession(image: image, pipeline: pipeline, language: languages.language,
                       native: languages.native.minimalIdentifier, store: store,
                       telemetry: CaptureTelemetry(languagePairID: languages.pairID, appVersion: AppVersion.current))
    }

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

    /// One-time move of feature 001's store (collection research R3). Its files are deleted only after
    /// a verified import; on failure they stay for the next launch or a manual rescue.
    private static func importLegacy(from url: URL, into store: VocabularyStore) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let log = Logger(subsystem: "com.davidshi.literacy", category: "store")
        do {
            let count = try store.importLegacy(from: url)
            try VocabularyStore.removeLegacyFiles(at: url)
            log.notice("Imported \(count) words from the 001 store")
        } catch {
            log.error("001 store import failed: \(error, privacy: .public)")
        }
    }
}
