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
                 recognizer: TextRecognizing? = nil) -> CaptureSession {
        let pipeline = CapturePipeline(recognizer: recognizer ?? FakeRecognizer(result: passages), translator: translator)
        return CaptureSession(image: image, pipeline: pipeline, language: chinese, native: "en", store: store,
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
        #expect(Set(event.steps.map(\.name)) == [.recognize, .availability, .translate, .crop, .collect])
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
}
