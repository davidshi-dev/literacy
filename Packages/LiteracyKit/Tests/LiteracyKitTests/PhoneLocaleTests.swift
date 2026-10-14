import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// The phone's language never changes what a capture does (005-language-selection, story 1).
/// The pair comes from `LanguageSettingsStore`, so the proof is that no source reads the phone's locale and that
/// a hundred captures with the learning language injected give the same result every time.
@MainActor
struct PhoneLocaleTests {
    /// Every way to ask the system for the phone's language or region.
    static let localeReaders = ["Locale.current", "Locale.autoupdatingCurrent", "NSLocale.current", "Locale()",
                                "currentLocale", "preferredLanguages", "preferredLocalizations", "AppleLanguages"]

    static func readers(in source: String) -> [String] { localeReaders.filter { source.contains($0) } }

    @Test func theScanFlagsEveryWayOfReadingThePhoneLocale() {
        for reader in Self.localeReaders {
            #expect(Self.readers(in: "let x = \(reader)").contains(reader), "\(reader)")
        }
        #expect(Self.readers(in: "Locale(identifier: \"en\")").isEmpty)
    }

    @Test func noSourceReadsThePhoneLocale() throws {
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var hits: [String] = []
        for folder in ["App", "Keyboard", "Share", "Packages/LiteracyKit/Sources"] {
            var scanned = 0
            let files = try #require(FileManager.default.enumerator(at: repo.appending(path: folder),
                                                                    includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                scanned += 1
                hits += Self.readers(in: try String(contentsOf: file, encoding: .utf8))
                    .map { "\(file.lastPathComponent): \($0)" }
            }
            #expect(scanned > 0, "found sources in \(folder)")
        }
        #expect(hits.isEmpty, "\(hits)")
    }

    @Test func aHundredCapturesWithTheLearningLanguageInjectedAreAllTheSame() async throws {
        let defaults = UserDefaults(suiteName: "PhoneLocaleTests.\(UUID().uuidString)")!
        let pair = LanguageSettingsStore(defaults: defaults).pair
        let language = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很", "好"]))
        #expect(pair.learning == language.id)
        let passage = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let image = TextImage.render([], size: CGSize(width: 200, height: 400))
        let store = try VocabularyStore.inMemory()
        let telemetry = TelemetryStore(folder: FileManager.default.temporaryDirectory
            .appending(path: "PhoneLocaleTests-\(UUID().uuidString)"))
        let started = ContinuousClock.now

        for _ in 0..<100 {
            let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [passage]),
                                           translator: FakeTranslator(status: .installed))
            let capture = CaptureSession(
                image: image, origin: .screenshot, pipeline: pipeline, language: language, native: pair.native.minimalIdentifier,
                store: store, telemetry: CaptureTelemetry(languagePairID: "\(pair.learning)>\(pair.native.minimalIdentifier)", appVersion: "test",
                                                          writer: TelemetryWriter(store: telemetry)))
            await capture.run(mode: "overlay", startup: .zero)
            await capture.collection()
            guard case .ready(let passages, .installed) = capture.state else {
                Issue.record("state \(capture.state)"); return
            }
            #expect(passages.map(\.translation) == ["EN:天气很好"])
            #expect(capture.tokens[passage.id]?.map(\.text) == ["天气", "很", "好"])
            #expect(capture.error == nil)
        }
        #expect(ContinuousClock.now - started < .seconds(30))
    }
}
