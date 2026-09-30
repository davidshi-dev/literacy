import CoreGraphics
import Foundation
import LiteracyKit

/// Long-lived services shared by the screens.
@MainActor
final class AppServices {
    /// One per process: the app's screens and the background card intent share it.
    static let shared = AppServices()
    static let appGroupID = "group.com.davidshi.literacy"

    let store: VocabularyStore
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
    private var built: (pair: LanguagePair, pipeline: CapturePipeline)?

    var segmenter: any WordSegmenting { languages.language.segmenter }

    /// A capture of `image` in the current languages, however it will be shown.
    func captureSession(for image: CGImage, origin: CaptureOrigin = .screenshot) -> CaptureSession {
        CaptureSession(image: image, origin: origin, pipeline: pipeline, language: languages.language,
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

    /// The App Group store, after moving an earlier private store into it. If that move fails the
    /// private store stays in use and the move is tried again next launch (`StoreLocation`).
    private static func makeStore() -> VocabularyStore {
        do {
            let folder = URL.applicationSupportDirectory
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let privateStore = folder.appending(path: "Vocabulary.store")
            if StoreLocation.moveIntoGroup(from: privateStore, to: VocabularyStore.sharedURL(appGroupID: appGroupID)) == .group {
                return try VocabularyStore.shared(appGroupID: appGroupID)
            }
            return try VocabularyStore.local(at: privateStore)
        } catch {
            fatalError("Couldn't open the To Learn store: \(error)")
        }
    }
}
