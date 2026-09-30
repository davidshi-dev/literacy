import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

@MainActor
struct CaptureSessionTests {
    let image = TextImage.render([], size: CGSize(width: 1000, height: 2000))
    let chinese = SimplifiedChinese(dictionary: FakeDictionary(words: ["天气", "很", "好"]))
    let store: VocabularyStore
    let telemetry: TelemetryStore

    init() throws {
        store = try VocabularyStore.inMemory()
        telemetry = TelemetryStore(folder: FileManager.default.temporaryDirectory
            .appending(path: "CaptureSessionTests-\(UUID().uuidString)"))
    }

    func session(_ passages: [Passage], translator: FakeTranslator = FakeTranslator(status: .installed),
                 recognizer: TextRecognizing? = nil, origin: CaptureOrigin = .screenshot) -> CaptureSession {
        let pipeline = CapturePipeline(recognizer: recognizer ?? FakeRecognizer(result: passages), translator: translator)
        return CaptureSession(image: image, origin: origin, pipeline: pipeline, language: chinese, native: "en", store: store,
                              telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test",
                                                          writer: TelemetryWriter(store: telemetry)))
    }

    let weather = Passage(text: "天气很好", boundingBox: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
    let good = Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.1, height: 0.025))

    @Test func translatesPreparesAndCollectsEveryPassage() async throws {
        let capture = session([weather, good])

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        guard case .ready(let passages, .installed) = capture.state else {
            Issue.record("state \(capture.state)"); return
        }
        #expect(passages.map(\.translation) == ["EN:天气很好", "EN:好"])
        #expect(capture.prepared[weather.id]?.reading == "p-天气 p-很 p-好")
        #expect(capture.prepared[weather.id]?.cropJPEG != nil)
        #expect(capture.tokens[weather.id]?.map(\.text) == ["天气", "很", "好"])
        #expect(capture.summary?.words == 3)
        #expect(capture.translating == false)
    }

    @Test func aViewingCaptureStoresViewingSightings() async throws {
        let capture = session([weather], origin: .viewing)

        await capture.run(mode: "camera", startup: .zero)
        await capture.collection()

        let seen = try #require(try store.entry(for: "天气", language: chinese.id, native: "en")?.occasions.first)
        #expect(seen.origin == .viewing)
    }

    func textSession(_ text: String, translator: FakeTranslator = FakeTranslator(status: .installed)) -> CaptureSession {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []), translator: translator)
        return CaptureSession(text: text, pipeline: pipeline, language: chinese, native: "en", store: store,
                              telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test",
                                                          writer: TelemetryWriter(store: telemetry)))
    }

    /// 002-viewing-capture FR-017: shared text is translated and collected like a capture, with no crop.
    @Test func sharedTextIsTranslatedAndCollectedWithoutACrop() async throws {
        let capture = textSession("天气很好\nHello\n好")

        await capture.run(mode: "share", startup: .zero)
        await capture.collection()

        guard case .ready(let passages, .installed) = capture.state else {
            Issue.record("state \(capture.state)"); return
        }
        #expect(passages.map(\.text) == ["天气很好", "好"])
        #expect(passages.map(\.translation) == ["EN:天气很好", "EN:好"])
        #expect(capture.image == nil)
        #expect(capture.prepared.values.allSatisfy { $0.cropJPEG == nil })
        #expect(capture.summary?.words == 3)
        let seen = try #require(try store.entry(for: "天气", language: chinese.id, native: "en")?.occasions.first)
        #expect(seen.origin == .screenshot && seen.cropJPEG == nil && seen.translation == "EN:天气很好")
    }

    @Test func sharedTextWithoutTheLearningLanguageHasNothingToShow() async throws {
        let capture = textSession("Hello there")

        await capture.run(mode: "share", startup: .zero)

        #expect(capture.state == .noLearnableText)
    }

    @Test func aReportFromSharedTextHasNoOriginalImage() async throws {
        let capture = textSession("天气很好")
        await capture.run(mode: "share", startup: .zero)
        await capture.collection()

        #expect(capture.reportContent().original == nil)
        #expect(capture.reportContent().passages.map(\.text) == ["天气很好"])
    }

    @Test func savesTranslationsWithTheSightings() async throws {
        let capture = session([weather])

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        let counts = try store.sightingCounts(for: ["天气"], language: chinese.id, native: "en")
        #expect(counts["天气"] == 1)
        let seen = try #require(try store.entry(for: "天气", language: chinese.id, native: "en")?.occasions.first)
        #expect(seen.translation == "EN:天气很好")
    }

    @Test func passagesArePreparedBeforeTranslationEnds() async throws {
        // Translation stops after one passage and waits: preparation must not wait for it.
        let capture = session([weather, good], translator: FakeTranslator(status: .installed, hangAfter: 1))
        var preparedWhileTranslating = false
        capture.onUpdate = {
            if !capture.prepared.isEmpty && capture.translating { preparedWhileTranslating = true }
        }

        let run = Task { await capture.run(mode: "overlay", startup: .zero) }
        let deadline = ContinuousClock.now + .seconds(5)
        while capture.prepared.isEmpty && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        run.cancel()
        await run.value

        #expect(preparedWhileTranslating)
    }

    @Test func secondRunIsANoOpSoOpeningTheCardInTheOverlayDoesntRedoIt() async throws {
        let capture = session([weather])
        await capture.run(mode: "card", startup: .milliseconds(5))
        await capture.collection()

        await capture.run(mode: "overlay", startup: .milliseconds(900))

        let event = capture.telemetry.event
        #expect(event.mode == "card")
        #expect(event.startupMs == 5)
        #expect(event.steps.filter { $0.name == .recognize }.count == 1)
        #expect(event.steps.filter { $0.name == .collect }.count == 1)
    }

    @Test func screenWithoutTextIsNoLearnableText() async {
        let capture = session([])

        await capture.run(mode: "overlay", startup: .zero)

        #expect(capture.state == .noLearnableText)
        #expect(capture.prepared.isEmpty)
    }

    @Test func recognitionFailureIsFailed() async {
        let capture = session([], recognizer: FailingRecognizer())

        await capture.run(mode: "overlay", startup: .zero)

        guard case .failed = capture.state else { Issue.record("state \(capture.state)"); return }
    }

    @Test func recordsModeStartupAndSteps() async throws {
        let capture = session([weather])

        await capture.run(mode: "card", startup: .milliseconds(42))
        await capture.collection()

        let event = capture.telemetry.event
        #expect(event.mode == "card")
        #expect(event.startupMs == 42)
        #expect(Set(event.steps.map(\.name)) == [.recognize, .availability, .engine, .translate, .crop, .collect])
        #expect(event.outcome == .succeeded)
    }

    @Test func missingPackIsDownloadableAndRetranslateTranslatesAgain() async throws {
        let missing = session([weather], translator: FakeTranslator(status: .downloadable, installed: false))
        await missing.run(mode: "overlay", startup: .zero)
        guard case .ready(_, .downloadable) = missing.state else { Issue.record("state \(missing.state)"); return }

        let capture = session([weather])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.retranslate()

        guard case .ready(let passages, .installed) = capture.state else {
            Issue.record("state \(capture.state)"); return
        }
        #expect(passages.first?.translation == "EN:天气很好")
    }

    // 008-recognition-quality FR-004: a passage rejected as a picture isn't collected until the owner taps it.
    let logo = Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.7, width: 0.2, height: 0.1),
                       confidence: 0.5, relativeHeight: 4, rejection: .pictureLike)

    func passage(_ capture: CaptureSession, _ id: Passage.ID) -> Passage? {
        guard case .ready(let passages, _) = capture.state else { return nil }
        return passages.first { $0.id == id }
    }

    @Test func collectsOnlyKeptPassages() async throws {
        let capture = session([weather, logo])

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        #expect(capture.summary?.words == 3)
        #expect(capture.tokens[logo.id] == nil)
        #expect(capture.hiddenCount == 1)
        #expect(passage(capture, logo.id)?.translation == nil)
        #expect(passage(capture, logo.id)?.rejection == .pictureLike)
    }

    /// 006-error-and-feature-reports FR-005, FR-014: everything a report carries from a capture.
    @Test func reportContentListsEveryPassageWithTranslationAndWords() async throws {
        let capture = session([weather, logo])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        let content = capture.reportContent()

        #expect(content.passages.map(\.text) == ["天气很好", logo.text])
        let kept = content.passages[0]
        #expect(kept.translation == "EN:天气很好" && kept.rejection == nil)
        #expect(kept.words?.map(\.text) == ["天气", "很", "好"])
        #expect(kept.words?.first?.readings.first?.pinyin == "p-天气")
        #expect(kept.words?.first?.readings.first?.definitions == ["d-天气"])
        let rejected = content.passages[1]
        #expect(rejected.rejection == "pictureLike" && rejected.translation == nil && rejected.words == nil)
        #expect(content.original == Crop.png(image))
    }

    @Test func reportContentBeforePassagesAreReadHasNoPassages() {
        let content = session([weather]).reportContent()
        #expect(content.passages.isEmpty)
        #expect(content.original != nil)
    }

    @Test func acceptTranslatesAndCollectsATappedPassage() async throws {
        let capture = session([weather, logo])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        await capture.accept(logo.id)
        await capture.collection()

        let accepted = try #require(passage(capture, logo.id))
        #expect(accepted.isKept)
        #expect(accepted.translation == "EN:好")
        #expect(passage(capture, weather.id)?.translation == "EN:天气很好")
        #expect(capture.hiddenCount == 0)
        #expect(capture.summary?.words == 4)
        #expect(capture.tokens[logo.id]?.map(\.text) == ["好"])
        #expect(try store.sightingCounts(for: ["好"], language: chinese.id, native: "en")["好"] == 2)
    }

    @Test func acceptIgnoresKeptAndUnknownPassages() async throws {
        let capture = session([weather, logo])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        let before = (capture.state, capture.summary, capture.telemetry.event.steps.count)

        await capture.accept(weather.id)
        await capture.accept(UUID())
        await capture.collection()

        #expect(capture.state == before.0)
        #expect(capture.summary == before.1)
        #expect(capture.telemetry.event.steps.count == before.2)
    }

    @Test func anAcceptedPassageSurvivesLaterStreamedTranslations() async throws {
        let capture = session([weather, logo, good],
                              translator: FakeTranslator(status: .installed, delay: .milliseconds(150)))
        let run = Task { await capture.run(mode: "overlay", startup: .zero) }
        let deadline = ContinuousClock.now + .seconds(5)
        while passage(capture, logo.id) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }

        await capture.accept(logo.id)
        await run.value
        await capture.collection()

        let accepted = try #require(passage(capture, logo.id))
        #expect(accepted.isKept)
        #expect(accepted.translation == "EN:好")
        #expect(passage(capture, good.id)?.translation == "EN:好")
        #expect(passage(capture, weather.id)?.translation == "EN:天气很好")
    }

    @Test func acceptWithThePackMissingStillCollects() async throws {
        let capture = session([weather, logo], translator: FakeTranslator(status: .downloadable))
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        await capture.accept(logo.id)
        await capture.collection()

        guard case .ready(_, let availability) = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(availability == .downloadable)
        #expect(passage(capture, logo.id)?.isKept == true)
        #expect(passage(capture, logo.id)?.translation == nil)
        #expect(capture.summary?.words == 4)
    }

    // 008-recognition-quality FR-007.
    @Test func recordsEachPassagesNumbersAndTaps() async throws {
        let capture = session([weather, logo])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        let records = try #require(capture.telemetry.event.passages)
        #expect(records == [PassageRecord(weather), PassageRecord(logo)])
        #expect(capture.record(for: logo.id) == PassageRecord(logo))

        await capture.accept(logo.id)
        #expect(capture.telemetry.event.passages?.map(\.accepted) == [nil, true])
    }
}
