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
                 recognizer: TextRecognizing? = nil, origin: CaptureOrigin = .screenshot,
                 gate: CollectionGate = .open) -> CaptureSession {
        let pipeline = CapturePipeline(recognizer: recognizer ?? FakeRecognizer(result: passages), translator: translator)
        return CaptureSession(image: image, origin: origin, pipeline: pipeline, language: chinese, native: "en", store: store,
                              telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test",
                                                          writer: TelemetryWriter(store: telemetry)),
                              collectionGate: gate)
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

    /// The simulator's `-uitest-no-collect`: the view and its timings can be read without collection.
    @Test func aSkippedCollectionShowsTheViewAndStoresNothing() async throws {
        let capture = session([weather, good], gate: .skip)

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        guard case .ready(let passages, _) = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(passages.count == 2)
        #expect(capture.summary == nil)
        #expect(try store.entry(for: "天气", language: chinese.id, native: "en") == nil)
    }

    /// The simulator's `-uitest-collect-delay`: collection is held back while the view is already usable.
    @Test func aDelayedCollectionStartsAfterTheDelayAndStillCompletes() async throws {
        let capture = session([weather], gate: .delay(.milliseconds(300)))

        await capture.run(mode: "overlay", startup: .zero)
        #expect(capture.summary == nil, "still held back when translation has finished")
        await capture.collection()

        #expect(capture.summary?.words == 3)
    }

    @Test func aViewingCaptureStoresViewingSightings() async throws {
        let capture = session([weather], origin: .viewing)

        await capture.run(mode: "camera", startup: .zero)
        await capture.collection()

        let seen = try #require(try store.entry(for: "天气", language: chinese.id, native: "en")?.occasions.first)
        #expect(seen.origin == .viewing && seen.origin.title == "Viewing")
        #expect(seen.text == "天气很好" && seen.reading == "p-天气 p-很 p-好")
        #expect(seen.translation == "EN:天气很好" && seen.cropJPEG != nil)
    }

    func textSession(_ text: String, translator: FakeTranslator = FakeTranslator(status: .installed)) -> CaptureSession {
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: []), translator: translator)
        return CaptureSession(text: text, pipeline: pipeline, language: chinese, native: "en", store: store,
                              telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test",
                                                          writer: TelemetryWriter(store: telemetry)))
    }

    /// Shared text is translated and collected like a capture, with no crop.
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

    // MARK: a paragraph is one sighting per sentence.

    let paragraph = Passage(text: "天气很好。好！", boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.08))

    func occasions(of word: String) throws -> [Occasion] {
        try store.entry(for: word, language: chinese.id, native: "en")?.occasions.sorted { $0.text < $1.text } ?? []
    }

    @Test func aParagraphIsOneSightingPerSentenceEachWithItsOwnTranslation() async throws {
        let capture = session([paragraph])

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        await capture.sentenceTranslation()

        guard case .ready(let passages, _) = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(passages.map(\.translation) == ["EN:天气很好。好！"])
        let weather = try occasions(of: "天气")
        #expect(weather.map(\.text) == ["天气很好。"] && weather.map(\.translation) == ["EN:天气很好。"])
        #expect(try occasions(of: "好").map(\.text).sorted() == ["好！", "天气很好。"].sorted())
        #expect(try occasions(of: "好").compactMap(\.translation).sorted() == ["EN:天气很好。", "EN:好！"].sorted())
        #expect(capture.tokens[paragraph.id]?.map(\.text) == ["天气", "很", "好", "好"])
        #expect(capture.prepared[paragraph.id]?.cropJPEG != nil)
    }

    @Test func aWordCorrectionMovesTheSightingOfItsOwnSentenceOnly() async throws {
        let capture = session([paragraph])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        try capture.correct(paragraph, to: [WordToken(text: "天气", readings: []), WordToken(text: "很好", readings: []),
                                            WordToken(text: "好", readings: [])])

        #expect(try occasions(of: "很好").map(\.text) == ["天气很好。"])
        #expect(try occasions(of: "很").isEmpty)
        #expect(try occasions(of: "好").map(\.text) == ["好！"])
        #expect(capture.tokens[paragraph.id]?.map(\.text) == ["天气", "很好", "好"])
        #expect(capture.sentence(containing: "很好", in: paragraph.id)?.text == "天气很好。")
    }

    @Test func removingAPassageTakesEverySightingItGaveAndKeepsTheWords() async throws {
        let capture = session([paragraph, weather])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        #expect(capture.removePassage(paragraph.id))
        // On the screen at once, before the store write.
        guard case .ready(let passages, _) = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(passages.map(\.id) == [weather.id])
        #expect(capture.passageModels.map(\.id) == [weather.id])
        #expect(capture.tokens[paragraph.id] == nil)
        #expect(capture.tokens[weather.id]?.map(\.text) == ["天气", "很", "好"])
        await capture.collection()

        // Only the other passage's sighting is left on its words; the paragraph's words stay.
        #expect(try occasions(of: "好").map(\.text) == ["天气很好"])
        #expect(try occasions(of: "天气").map(\.text) == ["天气很好"])
    }

    @Test func removingARecapturedPassageRemovesTheSightingAnEarlierCaptureStored() async throws {
        let first = session([weather])
        await first.run(mode: "overlay", startup: .zero)
        await first.collection()
        // The same text again: collection stores nothing new, so this capture's own sighting ids are not in the store.
        let again = session([Passage(text: weather.text, boundingBox: weather.boundingBox)])
        await again.run(mode: "overlay", startup: .zero)
        await again.collection()
        #expect(try occasions(of: "天气").count == 1)

        #expect(again.removePassage(again.passageModels[0].id))
        await again.collection()

        #expect(try occasions(of: "天气").isEmpty)
        #expect(try store.entry(for: "天气", language: chinese.id, native: "en") != nil)
    }

    @Test func closingTheCaptureRightAfterARemovalStillCompletesTheWrite() async throws {
        weak var released: CaptureSession?
        do {
            let capture = session([weather, good])
            released = capture
            await capture.run(mode: "overlay", startup: .zero)
            await capture.collection()
            #expect(capture.removePassage(weather.id))
            // Closed here: the last reference goes before the store write has finished.
        }
        var left = try occasions(of: "天气")
        for _ in 0..<400 where !left.isEmpty || released != nil {
            try await Task.sleep(for: .milliseconds(50))
            left = try occasions(of: "天气")
        }
        #expect(left.isEmpty)
        #expect(released == nil)
    }

    @Test func removingAPassageIsRefusedBeforeCollectionFinishes() async throws {
        let capture = session([weather], gate: .skip)
        await capture.run(mode: "overlay", startup: .zero)

        #expect(capture.summary == nil)
        #expect(capture.removePassage(weather.id) == false)
        #expect(capture.passageModels.count == 1)
    }

    @Test func aParagraphsSentenceTranslationsAreSavedInOneBatchOffMain() async throws {
        let capture = session([paragraph])

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        await capture.sentenceTranslation()

        #expect(await store.worker.saves == 1)
        #expect(await store.worker.mainThreadRuns == 0)
    }

    @Test func moreThanTwentySentenceTranslationsAreSavedInTwoBatchesAndAllReadBack() async throws {
        let long = Passage(text: "一二三四五六七八九十甲乙丙丁戊己庚辛壬癸子丑寅卯辰".map { "好\($0)！" }.joined(), boundingBox: paragraph.boundingBox)
        let capture = session([long])

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        await capture.sentenceTranslation()

        #expect(await store.worker.saves == 2)   // the batch cap of 20, then the final flush of 5
        let sightings = try occasions(of: "好")
        #expect(sightings.count == 25)
        #expect(sightings.allSatisfy { $0.translation == "EN:" + $0.text })
    }

    @Test func closingTheCaptureBeforeTheParagraphTranslationArrivesStillTranslatesItsSentences() async throws {
        // The paragraph's translation never arrives; the view closes (cancels `run`) first.
        let capture = session([paragraph], translator: FakeTranslator(status: .installed, hangingCalls: 1))
        let run = Task { await capture.run(mode: "overlay", startup: .zero) }
        try await waitForUpdate(of: capture) { !capture.prepared.isEmpty }
        run.cancel()
        await run.value
        await capture.collection()
        await capture.sentenceTranslation()

        #expect(try occasions(of: "好").compactMap(\.translation).sorted() == ["EN:天气很好。", "EN:好！"].sorted())
    }

    @Test func aSentencePassThatNeverAnswersEndsAtItsDeadline() async throws {
        let capture = session([paragraph], translator: FakeTranslator(status: .installed, hangingCalls: 2))
        capture.sentenceDeadline = .milliseconds(100)
        let run = Task { await capture.run(mode: "overlay", startup: .zero) }
        try await waitForUpdate(of: capture) { !capture.prepared.isEmpty }
        run.cancel()
        await run.value
        await capture.collection()
        // The fake translator itself gives up after 60 s, so only the deadline can end the pass this soon.
        let elapsed = await ContinuousClock().measure { await capture.sentenceTranslation() }

        #expect(elapsed < .seconds(10))
        #expect(try occasions(of: "好").allSatisfy { $0.translation == nil })
    }

    /// 002 story 3 (constitution I): the full photo lives only as long as the session the view holds; closing the
    /// view or a newer capture replacing it drops that session, and nothing else (collection, crops, telemetry) keeps it.
    private func captureOfAFreshPhoto(_ photo: inout WeakPhoto) -> CaptureSession {
        let picture = TextImage.render([], size: CGSize(width: 1000, height: 2000))
        photo.image = picture
        let pipeline = CapturePipeline(recognizer: FakeRecognizer(result: [weather, good]),
                                       translator: FakeTranslator(status: .installed))
        return CaptureSession(image: picture, origin: .viewing, pipeline: pipeline, language: chinese, native: "en",
                              store: store, telemetry: CaptureTelemetry(languagePairID: "zh-Hans>en", appVersion: "test",
                                                                        writer: TelemetryWriter(store: telemetry)))
    }

    final class WeakPhoto { weak var image: CGImage? }

    @Test func aFullPhotoIsReleasedWhenTheCaptureIsClosedAfterItIsTranslatedAndCollected() async throws {
        let photo = WeakPhoto()
        var box = photo
        var shown: CaptureSession? = captureOfAFreshPhoto(&box)
        await shown?.run(mode: "camera", startup: .zero)
        await shown?.collection()
        await shown?.sentenceTranslation()
        #expect(photo.image != nil)   // still shown while the view is open

        shown = nil   // the view closed
        for _ in 0..<100 where photo.image != nil { try await Task.sleep(for: .milliseconds(20)) }

        #expect(photo.image == nil)
    }

    @Test func aFullPhotoIsReleasedWhenTheNextCaptureReplacesIt() async throws {
        let first = WeakPhoto()
        var box = first
        var shown: CaptureSession = captureOfAFreshPhoto(&box)
        await shown.run(mode: "camera", startup: .zero)
        await shown.collection()

        let second = WeakPhoto()
        box = second
        shown = captureOfAFreshPhoto(&box)   // the router's `state = .showing(next)`
        await shown.run(mode: "camera", startup: .zero)
        for _ in 0..<100 where first.image != nil { try await Task.sleep(for: .milliseconds(20)) }

        #expect(first.image == nil)
        #expect(second.image != nil)
    }

    @Test func aSentencePassStillRunningDoesNotKeepTheClosedCapturesScreenshot() async throws {
        weak var released: CaptureSession?
        do {
            let capture = session([paragraph], translator: FakeTranslator(status: .installed, hangingCalls: 2))
            released = capture
            let run = Task { await capture.run(mode: "overlay", startup: .zero) }
            try await waitForUpdate(of: capture) { !capture.prepared.isEmpty }
            run.cancel()
            await run.value
            await capture.collection()
        }
        // The sentence pass is hanging on the translator; the closed capture (and its image) must be gone.
        for _ in 0..<50 where released != nil { try await Task.sleep(for: .milliseconds(20)) }

        #expect(released == nil)
    }

    @Test func closingTheCaptureDuringCollectionStillTranslatesItsSentencesAndReleasesTheScreenshot() async throws {
        weak var released: CaptureSession?
        do {
            let capture = session([paragraph], gate: .delay(.milliseconds(300)))
            released = capture
            let run = Task { await capture.run(mode: "overlay", startup: .zero) }
            try await waitForUpdate(of: capture) { !capture.prepared.isEmpty }
            run.cancel()
            await run.value
            // Closed here: the last reference goes while collection is still running.
        }
        var translated: [String] = []
        for _ in 0..<100 where translated.count < 2 {
            try await Task.sleep(for: .milliseconds(50))
            translated = try occasions(of: "好").compactMap(\.translation)
        }

        #expect(translated.sorted() == ["EN:天气很好。", "EN:好！"].sorted())
        #expect(released == nil)
    }

    @Test func aMergeAcrossTwoSentencesIsRefused() async throws {
        let capture = session([paragraph])
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        #expect(throws: CaptureSession.CorrectionError.acrossSentences) {
            try capture.correct(paragraph, to: [WordToken(text: "天气", readings: []), WordToken(text: "很", readings: []),
                                                WordToken(text: "好。好", readings: [])])
        }
    }

    @Test func aRereadKeepsTheSightingsOfSentencesThatDidNotChange() async throws {
        let capture = rereading([paragraph], to: "天气很好。很好！")

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        await capture.sentenceTranslation()

        #expect(try occasions(of: "天气").map(\.text) == ["天气很好。"])
        #expect(try occasions(of: "好").map(\.text).sorted() == ["很好！", "天气很好。"].sorted())
        #expect(try occasions(of: "很").map(\.text).sorted() == ["很好！", "天气很好。"].sorted())
        #expect(try occasions(of: "天气").first?.translation == "EN:天气很好。")
        #expect(capture.tokens[paragraph.id]?.map(\.text) == ["天气", "很", "好", "很", "好"])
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
        try await waitForUpdate(of: capture) { !capture.prepared.isEmpty }
        run.cancel()
        await run.value

        #expect(preparedWhileTranslating)
    }

    @Test func preparesTheFirstPassagesBeforeTheRest() async throws {
        let capture = session([weather, good])
        capture.prepareFirst = 1
        var snapshots: [Set<Passage.ID>] = []
        capture.onUpdate = { snapshots.append(Set(capture.prepared.keys)) }

        await capture.run(mode: "card", startup: .zero)
        await capture.collection()

        #expect(snapshots.contains([weather.id]))
        #expect(Set(capture.prepared.keys) == [weather.id, good.id])
        #expect(capture.collectError == nil && capture.summary != nil)
    }

    @Test func wordInBothCollectionBatchesIsCountedOnceAndListedAsNew() async throws {
        let capture = session([weather, good])   // 好 is in both passages
        capture.prepareFirst = 1                 // so the two passages are collected in two batches

        await capture.run(mode: "card", startup: .zero)
        await capture.collection()

        let summary = try #require(capture.summary)
        #expect(summary.wordTexts == ["天气", "很", "好"])
        #expect(summary.newTexts == ["天气", "很", "好"])
        #expect(summary.words == 3 && summary.new == 3)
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

    // A passage rejected as a picture isn't collected until the owner taps it.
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

    /// Everything a report carries from a capture.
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
        #expect(await content.original?.png() == Crop.png(image))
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
        #expect(capture.summary?.words == 3)   // 好 is in both passages and counts once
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
        // The stream holds after the first translation until the tap has landed.
        let later = Latch()
        defer { later.open() }
        let capture = session([weather, logo, good],
                              translator: FakeTranslator(status: .installed, gate: (after: 1, latch: later)))
        let run = Task { await capture.run(mode: "overlay", startup: .zero) }
        try await waitForUpdate(of: capture) { passage(capture, logo.id) != nil }

        await capture.accept(logo.id)
        later.open()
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
        #expect(capture.summary?.words == 3)
    }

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

    // MARK: a re-read's correction is applied in place.

    func rereading(_ passages: [Passage], to corrected: String, delay: Duration = .milliseconds(30)) -> CaptureSession {
        session(passages, recognizer: RereadingRecognizer(result: passages, corrected: corrected, delay: delay))
    }

    @Test func aRereadCorrectionUpdatesTheScreenTheWordsAndTheStoredSighting() async throws {
        let capture = rereading([weather, good], to: "天气好")

        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        #expect(passage(capture, weather.id)?.text == "天气好")
        #expect(passage(capture, weather.id)?.translation == "EN:天气好")
        #expect(capture.tokens[weather.id]?.map(\.text) == ["天气", "好"])
        #expect(capture.prepared[weather.id]?.reading == "p-天气 p-好")
        #expect(capture.prepared[weather.id]?.cropJPEG != nil)
        let seen = try #require(try store.entry(for: "天气", language: chinese.id, native: "en")?.occasions.first)
        #expect(seen.text == "天气好" && seen.translation == "EN:天气好")
        #expect(try store.entry(for: "很", language: chinese.id, native: "en") == nil)
        #expect(try store.sightingCounts(for: ["好"], language: chinese.id, native: "en")["好"] == 2)
    }

    /// A manual merge/split on the passage is replaced by the new text's words.
    @Test func aRereadReplacesAManualCorrectionOfTheSamePassage() async throws {
        // The re-read answers only once the manual correction is stored.
        let reread = Latch()
        defer { reread.open() }
        let capture = session([weather, good], recognizer: RereadingRecognizer(
            result: [weather, good], corrected: "天气好", gate: reread))
        let run = Task { await capture.run(mode: "overlay", startup: .zero) }
        try await waitForUpdate(of: capture) { capture.prepared[weather.id] != nil }
        await capture.collection()
        let merged = WordToken(text: "很好", readings: [])
        capture.tokens[weather.id] = [merged]
        try store.correct(occasion: weather.id, removing: ["很", "好"], adding: [merged], language: chinese.id, native: "en")

        reread.open()
        await run.value
        await capture.collection()

        #expect(capture.tokens[weather.id]?.map(\.text) == ["天气", "好"])
        #expect(try store.entry(for: "很好", language: chinese.id, native: "en") == nil)
        #expect(try store.entry(for: "天气", language: chinese.id, native: "en") != nil)
    }

    @Test func aCorrectionToATextAlreadyStoredRemovesTheSighting() async throws {
        let earlier = session([Passage(text: "天气好", boundingBox: weather.boundingBox)])
        await earlier.run(mode: "overlay", startup: .zero)
        await earlier.collection()
        #expect(try store.sightingCounts(for: ["天气"], language: chinese.id, native: "en")["天气"] == 1)

        let capture = rereading([weather], to: "天气好")
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        #expect(passage(capture, weather.id)?.text == "天气好")
        #expect(try store.sightingCounts(for: ["天气"], language: chinese.id, native: "en")["天气"] == 1)
    }

    /// The correction is tied to the sightings the corrected text is stored as: a sentence with no learnable word
    /// is never stored, so it must not keep the correction alive after the stored ones are deleted.
    @Test func aRereadCorrectionIsForgottenWhenItsStoredSightingsAreDeleted() async throws {
        let mixed = Passage(text: "天气很好。OK!", boundingBox: weather.boundingBox)
        let capture = rereading([mixed], to: "天气好。OK!")
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        #expect(store.corrections.corrected("天气很好。OK!") == "天气好。OK!")

        let seen = try #require(try store.entry(for: "天气", language: chinese.id, native: "en")?.occasions.first)
        try store.removeOccasion(seen.id)

        #expect(store.corrections.corrected("天气很好。OK!") == nil)
    }

    /// The correction is recorded before the store edit, so one recorded earlier for the text being replaced is
    /// re-pointed to the new text instead of being forgotten with the old sighting.
    @Test func aRereadRepointsAnEarlierCorrectionOfTheTextItReplaces() async throws {
        store.corrections.record(first: "天汽很好", corrected: "天气很好", sentences: ["天气很好"])
        let capture = rereading([weather], to: "天气好")
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        #expect(store.corrections.corrected("天汽很好") == "天气好")
    }

    // MARK: per-passage updates, coalesced.

    @Test func everyPassageHasOneModelThatFollowsItsChanges() async throws {
        let capture = session([weather, good])
        await capture.run(mode: "overlay", startup: .zero)

        #expect(capture.passageModels.map(\.id) == [weather.id, good.id])
        #expect(capture.passageModels.map(\.passage.translation) == ["EN:天气很好", "EN:好"])
        #expect(capture.passageModels.map(\.boundingBox) == [weather.boundingBox, good.boundingBox])
    }

    @Test func aBurstOfTranslationsRedrawsAtMostEvery100ms() async throws {
        let passages = (0..<40).map { Passage(text: "好", boundingBox: CGRect(x: 0.1, y: 0.02 * Double($0), width: 0.1, height: 0.01)) }
        let capture = session(passages)
        let start = ContinuousClock.now
        await capture.run(mode: "overlay", startup: .zero)
        let elapsed = ContinuousClock.now - start

        // One redraw per 100 ms the run took, plus the first and the last: a slow, busy machine allows more.
        #expect(capture.passageModels.allSatisfy { $0.passage.translation == "EN:好" })
        #expect(CaptureSession.redrawInterval >= .milliseconds(100))
        #expect(capture.redraws <= 2 + Int(elapsed / .milliseconds(100)), "redraws: \(capture.redraws) in \(elapsed)")
    }

    @Test func aPassageChangeIsHandedToItsModelOnly() async throws {
        let capture = rereading([weather, good], to: "天气好")
        await capture.run(mode: "overlay", startup: .zero)

        #expect(capture.passageModels[0].passage.text == "天气好")
        #expect(capture.passageModels[1].passage.text == "好")
    }

    // MARK: an error never replaces what is shown.

    @Test func aMidStreamErrorKeepsThePassagesAndAddsABannerWithARetry() async throws {
        let translator = FakeTranslator(status: .installed, failAfter: 1, failures: 1)
        let capture = session([weather, good], translator: translator)

        await capture.run(mode: "overlay", startup: .zero)

        guard case .ready(let passages, _) = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(passages.map(\.translation) == ["EN:天气很好", nil])
        #expect(capture.error != nil)
        #expect(capture.translationProgress == (1, 2))

        await capture.retranslate()

        #expect(capture.error == nil)
        #expect(capture.translationProgress == (2, 2))
        #expect(passage(capture, weather.id)?.translation == "EN:天气很好")
    }

    @Test func aFailedAcceptIsShownAndRetried() async throws {
        let translator = FakeTranslator(status: .installed, failAfter: 0)
        let capture = session([weather, logo], translator: translator)
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()
        translator.failures.arm(1)

        await capture.accept(logo.id)
        #expect(capture.failedAccepts == [logo.id])
        #expect(passage(capture, logo.id)?.isKept == true && passage(capture, logo.id)?.translation == nil)

        await capture.accept(logo.id)
        await capture.collection()
        #expect(capture.failedAccepts.isEmpty)
        #expect(passage(capture, logo.id)?.translation == "EN:好")
        #expect(capture.summary?.words == 3)
    }

    @Test func aFailureBeforeAnythingIsShownIsStillFailed() async {
        let capture = session([], recognizer: FailingRecognizer())
        await capture.run(mode: "overlay", startup: .zero)
        guard case .failed = capture.state else { Issue.record("state \(capture.state)"); return }
        #expect(capture.error == nil)
    }

    @Test func recordsFirstShownTimeDurationsAndRereadRecords() async throws {
        let capture = rereading([weather, good], to: "天气好")
        await capture.run(mode: "overlay", startup: .zero)
        await capture.collection()

        let event = capture.telemetry.event
        #expect(event.firstShownMs != nil)
        #expect(event.rereads?.map(\.outcome) == [.changed, .notAttempted])
        for name in [TelemetryStep.Name.recognize, .reread, .translate, .crop, .collect] {
            #expect(event.step(name)?.durationMs != nil, "\(name)")
        }
    }
}
