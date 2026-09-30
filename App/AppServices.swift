import CoreGraphics
import Foundation
import LiteracyKit
import Observation

/// Long-lived services shared by the screens.
@MainActor @Observable
final class AppServices {
    /// One per process: the app's screens and the background card intent share it.
    static let shared = AppServices()
    static let appGroupID = "group.com.davidshi.literacy"

    /// The To Learn store. While `storeError` is set this is an empty in-memory stand-in that nothing
    /// may save to; the recovery screen covers the app until a retry opens the real one (001 FR-056).
    private(set) var store: VocabularyStore
    /// Why the To Learn store couldn't be opened, or nil when it is open.
    private(set) var storeError: String?
    let languages: LanguageSettings
    /// Speaks words and passages in the learning language (010-speak-words).
    let speaker = Speaker(synthesizer: SystemSpeechSynthesizer())

    /// One pipeline, so the translation engine warmed at launch is the one captures use (001 FR-043).
    /// Rebuilt when the language pair changes, so it applies to the next screenshot (005-language-selection FR-007).
    var pipeline: CapturePipeline {
        if let built, built.pair == languages.pair { return built.pipeline }
        let pipeline = CapturePipeline(language: languages.language, native: languages.native, store: store)
        built = (languages.pair, pipeline)
        return pipeline
    }
    @ObservationIgnored private var built: (pair: LanguagePair, pipeline: CapturePipeline)?

    var segmenter: any WordSegmenting { languages.language.segmenter }

    /// A capture of `image` in the current languages, however it will be shown.
    func captureSession(for image: CGImage) -> CaptureSession {
        CaptureSession(image: image, pipeline: pipeline, language: languages.language,
                       native: languages.native.minimalIdentifier, store: store,
                       telemetry: CaptureTelemetry(languagePairID: languages.pairID, appVersion: AppVersion.current))
    }

    init() {
        do {
            store = try Self.openStore()
        } catch {
            store = Self.standIn()
            storeError = "\(error)"
        }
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

    /// Tries to open the To Learn store again. Opening never deletes, resets or recreates the store file.
    func retryStore() {
        do {
            store = try Self.openStore()
            storeError = nil
            built = nil   // the pipeline holds the store
        } catch {
            storeError = "\(error)"
        }
    }

    /// Load the translation model now (~1 s on first use) so it overlaps reading the
    /// screenshot rather than following it. Again after the native language changes.
    func warmUp() {
        Task { [pipeline] in await pipeline.warmUp() }
    }

    /// App Group store when entitled; otherwise (Personal Team signing) the app's own container.
    /// Words saved there must be moved into the group once it is enabled.
    private static func openStore() throws -> VocabularyStore {
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil {
            return try VocabularyStore.shared(appGroupID: appGroupID)
        }
        let folder = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try VocabularyStore.local(at: folder.appending(path: "Vocabulary.store"))
    }

    private static func standIn() -> VocabularyStore {
        do { return try VocabularyStore.inMemory() } catch { fatalError("Couldn't create a stand-in store: \(error)") }
    }
}
