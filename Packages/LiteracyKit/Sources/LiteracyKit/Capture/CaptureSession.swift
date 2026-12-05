import CoreGraphics
import Foundation
import Observation
import os

/// When collection starts. The app always uses `.open`. Simulator stand-ins delay or skip it so a flow can time the view (docs/testing.md).
public enum CollectionGate: Sendable {
    case open
    case skip
    case delay(Duration)
}

/// One passage as the overlay draws it. A translation or correction redraws this passage only. Its box never changes.
@MainActor @Observable
public final class PassageModel: Identifiable {
    public nonisolated let id: Passage.ID
    public nonisolated let boundingBox: CGRect
    public internal(set) var passage: Passage

    init(_ passage: Passage) {
        id = passage.id
        boundingBox = passage.boundingBox
        self.passage = passage
    }
}

/// One screenshot from capture to To Learn. The full-screen overlay and the card both use it.
/// It recognizes and translates (streamed), prepares passages, collects words, saves translations
/// with sightings, and records telemetry (007).
@MainActor @Observable
public final class CaptureSession {
    public enum State: Equatable {
        case loading
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
        case failed(String)
    }

    /// A passage's crop and reading, ready when the screen is read.
    public struct Prepared: Equatable, Sendable {
        public let cropJPEG: Data?
        public let reading: String?
    }

    /// One stored sighting: a sentence and the words collected from it.
    /// A one-sentence passage has one, under the passage's id.
    public struct Sentence: Sendable {
        public let id: UUID
        public internal(set) var text: String
        public internal(set) var words: [WordToken]
    }

    public enum CorrectionError: Swift.Error, Equatable {
        /// A merge joined words of two sentences. These are separate sightings.
        case acrossSentences
    }

    public private(set) var state: State = .loading
    /// One model per recognized passage, made at first show. A change redraws only that passage,
    /// at most every 100 ms. `state` holds the same passages.
    public private(set) var passageModels: [PassageModel] = []
    /// True while translations stream in.
    public private(set) var translating = false
    /// Set when every word on the screen is in To Learn.
    public private(set) var summary: CollectionSummary?
    public private(set) var collectError: String?
    /// Translation failed after passages were shown. They stay on screen. `retranslate()` retries.
    /// Cleared when a retry starts.
    public private(set) var error: String?
    /// Kept passages whose translation failed. `accept(_:)` retries.
    public private(set) var failedAccepts: Set<Passage.ID> = []
    /// Kept passages translated, out of all kept passages (for "12 of 15 translated").
    public var translationProgress: (done: Int, total: Int) {
        guard case .ready(let passages, _) = state else { return (0, 0) }
        let kept = passages.filter(\.isKept)
        return (kept.count { $0.translation != nil }, kept.count)
    }
    public private(set) var prepared: [Passage.ID: Prepared] = [:]
    /// Each passage's words as collected, then as corrected in the word sheet (001 research R3).
    public var tokens: [Passage.ID: [WordToken]] = [:]
    /// Debug timing line: startup, each step, and the total so far.
    public private(set) var timings = ""
    /// The same times in exact milliseconds (`TelemetryEvent.figures`), for UI flows.
    public private(set) var figures = ""
    /// Passages rejected as pictures that the owner did not tap.
    public var hiddenCount: Int {
        guard case .ready(let passages, _) = state else { return 0 }
        return passages.count { !$0.isKept }
    }
    /// Called after every change, for a view that does not observe (the card).
    @ObservationIgnored public var onUpdate: (@MainActor () -> Void)?
    /// If set, this many kept passages are prepared first, so a view of the first page does not wait for the rest.
    @ObservationIgnored public var prepareFirst: Int?

    public let source: CaptureSource
    /// The picture. Nil for shared text.
    public var image: CGImage? { source.image }
    /// How words are recorded: a screenshot is Reading, a photo is Viewing.
    public let origin: CaptureOrigin
    /// Fixed at capture time, so a language change cannot mix languages.
    public let language: any LearningLanguage
    /// BCP-47 id of the native language. With `language`, it picks the To Learn list.
    public let native: String
    public let telemetry: CaptureTelemetry

    private let pipeline: CapturePipeline
    private let skippingTop: CGFloat
    private let store: VocabularyStore
    private let collectionGate: CollectionGate
    private let created = ContinuousClock.now
    @ObservationIgnored private var collecting: Task<Void, Never>?
    /// Time limit for the sentence pass after the capture closes or finishes.
    @ObservationIgnored var sentenceDeadline: Duration = .seconds(30)
    @ObservationIgnored private var sentencePass: Task<Void, Never>?
    /// Each collected passage's sightings.
    @ObservationIgnored private var sentences: [Passage.ID: [Sentence]] = [:]
    @ObservationIgnored private var started = false
    /// Passages the owner deleted. An earlier stream cannot bring them back.
    @ObservationIgnored private var removed: Set<Passage.ID> = []
    /// Passages the owner kept. Applied again to every streamed update.
    @ObservationIgnored private var accepted: Set<Passage.ID> = []
    @ObservationIgnored private var models: [Passage.ID: PassageModel] = [:]
    @ObservationIgnored private var staged: [Passage.ID: Passage] = [:]
    @ObservationIgnored private var lastRedraw = ContinuousClock.now - .seconds(1)
    @ObservationIgnored private var redraw: Task<Void, Never>?
    /// Number of model updates, for coalescing tests.
    @ObservationIgnored private(set) var redraws = 0
    static let redrawInterval = Duration.milliseconds(100)

    public convenience init(image: CGImage, origin: CaptureOrigin = .screenshot, skippingTop: CGFloat = 0,
                            pipeline: CapturePipeline, language: any LearningLanguage, native: String, store: VocabularyStore,
                            telemetry: CaptureTelemetry, collectionGate: CollectionGate = .open) {
        self.init(source: .image(image), origin: origin, skippingTop: skippingTop, pipeline: pipeline,
                  language: language, native: native, store: store, telemetry: telemetry, collectionGate: collectionGate)
    }

    /// Shared text counts as Reading, like a screenshot.
    public convenience init(text: String, pipeline: CapturePipeline, language: any LearningLanguage, native: String,
                            store: VocabularyStore, telemetry: CaptureTelemetry,
                            collectionGate: CollectionGate = .open) {
        self.init(source: .text(text), origin: .screenshot, skippingTop: 0, pipeline: pipeline, language: language, native: native,
                  store: store, telemetry: telemetry, collectionGate: collectionGate)
    }

    private init(source: CaptureSource, origin: CaptureOrigin, skippingTop: CGFloat, pipeline: CapturePipeline,
                 language: any LearningLanguage, native: String, store: VocabularyStore, telemetry: CaptureTelemetry,
                 collectionGate: CollectionGate) {
        self.collectionGate = collectionGate
        self.source = source
        self.origin = origin
        self.pipeline = pipeline
        self.skippingTop = skippingTop
        self.language = language
        self.native = native
        self.store = store
        self.telemetry = telemetry
    }

    /// Reads and translates the screen. Records `mode` ("overlay" or "card") and the time since the screenshot arrived.
    /// Runs once: a later call does nothing. Cancel stops translation (recorded as cancelled).
    /// Collection always completes once it starts.
    public func run(mode: String, startup: Duration) async {
        guard !started else { return }
        started = true
        await runPipeline(mode: mode, startup: startup)
        await recordTranslations()
    }

    private func runPipeline(mode: String, startup: Duration) async {
        let telemetry = telemetry
        telemetry.started(mode: mode, after: startup)
        defer {
            telemetry.pipelineFinished()
            refreshTimings()
        }
        translating = true
        defer {
            translating = false
            redrawNow()
            onUpdate?()
        }
        do {
            for try await update in updates() {
                switch update {
                case .noLearnableText: state = .noLearnableText
                case .ready(let passages, let availability):
                    if case .loading = state {
                        telemetry.recognized(passages)
                        let kept = passages.filter(\.isKept)
                        let first = prepareFirst.map { min($0, kept.count) } ?? kept.count
                        collect(Array(kept.prefix(first)))
                        if first < kept.count { collect(Array(kept.dropFirst(first))) }
                    }
                    show(merged(passages), availability)
                }
                onUpdate?()
            }
        } catch {
            fail(error)
        }
        startSentenceTranslation()
    }

    /// Translates the sentences of each kept multi-sentence passage, after collection. Never delays `run`.
    private func startSentenceTranslation() {
        let (pipeline, store, telemetry) = (pipeline, store, telemetry)
        let (deadline, collecting) = (sentenceDeadline, collecting)
        // Reading the work holds the session until collection ends. Then the pass keeps only the sentences,
        // never the screenshot (Story 11). It is not a child of `run`: closing the capture cancels `run`,
        // not this pass. The deadline bounds it.
        let reading = Task {
            await collecting?.value
            return sentencesToTranslate()
        }
        let pass = Task {
            let wanted = await reading.value
            guard !wanted.isEmpty else { return }
            // Saved in batches off the main actor: one fetch and one save per batch.
            var batch: [UUID: String] = [:]
            func save() async {
                guard !batch.isEmpty else { return }
                do { try await store.setTranslationsInBackground(batch) } catch { telemetry.record(error, stage: "saveTranslations") }
                batch = [:]
            }
            for await (id, translation) in pipeline.translations(of: wanted) {
                batch[id] = translation
                if batch.count >= Self.translationBatch { await save() }
            }
            await save()
        }
        let watchdog = Task {
            try? await Task.sleep(for: deadline)
            pass.cancel()
        }
        Task { await pass.value; watchdog.cancel() }
        sentencePass = pass
    }

    /// The sentences of each kept multi-sentence passage. Ready after collection finishes and the summary shows.
    private func sentencesToTranslate() -> [Passage] {
        guard summary != nil, case .ready(let passages, _) = state else { return [] }
        return passages.filter(\.isKept)
            .flatMap { passage in (sentences[passage.id] ?? []).count > 1 ? sentences[passage.id] ?? [] : [] }
            .map { Passage(id: $0.id, text: $0.text, boundingBox: .zero) }
    }

    /// Waits until sentence translations are saved. Returns at once if none were needed.
    public func sentenceTranslation() async {
        await sentencePass?.value
    }

    /// Translates kept passages that have no translation. Used after a language pack download,
    /// or to retry a failed or partial translation. Recorded as another translate step of the same capture.
    public func retranslate() async {
        guard case .ready = state else { return }
        await translateMissing()
        await recordTranslations()
    }

    private func translateMissing() async {
        guard case .ready(let passages, _) = state else { return }
        let telemetry = telemetry
        error = nil
        defer { refreshTimings() }
        translating = true
        defer {
            translating = false
            redrawNow()
            onUpdate?()
        }
        do {
            for try await update in pipeline.retranslate(
                passages.filter { $0.isKept && $0.translation == nil }, onStep: telemetry.add,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                if case .ready(let translated, let availability) = update {
                    showTranslations(of: translated, availability)
                    onUpdate?()
                }
            }
        } catch {
            fail(error)
        }
    }

    /// Keeps a passage rejected as a picture: translates it and adds its words to To Learn, for this capture only.
    /// Does nothing for a kept or unknown passage, except retry a failed translation.
    public func accept(_ id: Passage.ID) async {
        guard case .ready(let passages, let availability) = state,
              let index = passages.firstIndex(where: { $0.id == id }) else { return }
        let retry = failedAccepts.contains(id)
        guard !passages[index].isKept || retry else { return }
        failedAccepts.remove(id)
        var kept = passages[index]
        kept.rejection = nil
        if !retry {
            accepted.insert(id)
            telemetry.accepted(at: index)
            show(merged(passages), availability)
            redrawNow()
            onUpdate?()
            collect([kept])
        }
        let telemetry = telemetry
        do {
            for try await update in pipeline.retranslate(
                [kept], onStep: telemetry.add,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                guard case .ready(let translated, let availability) = update else { continue }
                showTranslations(of: translated, availability)
                redrawNow()
                onUpdate?()
            }
        } catch {
            // The pipeline records it. The passage stays kept and untranslated, with a retry.
            if !Task.isCancelled && !(error is CancellationError) { failedAccepts.insert(id) }
            onUpdate?()
        }
        await recordTranslations()
    }

    /// Translation stopped with `error`. If passages are on screen, they stay, with a banner.
    /// Otherwise the capture failed.
    private func fail(_ error: Error) {
        guard !Task.isCancelled, !(error is CancellationError) else { return }
        if case .ready = state {
            self.error = error.localizedDescription
        } else {
            state = .failed(error.localizedDescription)
        }
    }

    /// `incoming` with the owner's taps applied. An accepted passage stays kept and keeps its translation,
    /// whatever an earlier stream says.
    private func merged(_ incoming: [Passage]) -> [Passage] {
        guard !accepted.isEmpty else { return incoming }
        var current: [Passage.ID: Passage] = [:]
        if case .ready(let passages, _) = state {
            for passage in passages { current[passage.id] = passage }
        }
        return incoming.map { passage in
            guard accepted.contains(passage.id) else { return passage }
            var kept = passage
            kept.rejection = nil
            if kept.translation == nil { kept.translation = current[passage.id]?.translation }
            return kept
        }
    }

    /// Puts `translated` on the passages already shown. Nothing else changes.
    private func showTranslations(of translated: [Passage], _ availability: TranslationAvailability) {
        guard case .ready(let current, _) = state else { return }
        let translations = Dictionary(uniqueKeysWithValues: translated.map { ($0.id, $0.translation) })
        show(current.map { passage in
            var passage = passage
            passage.translation = translations[passage.id].flatMap { $0 } ?? passage.translation
            return passage
        }, availability)
    }

    /// Makes `passages` the state. Only changed passages go to their models, at most every 100 ms.
    /// A passage with changed text is a re-read correction. It applies to To Learn after collection finishes.
    private func show(_ all: [Passage], _ availability: TranslationAvailability) {
        let passages = all.filter { !removed.contains($0.id) }
        let previous: [Passage.ID: Passage]
        if case .ready(let current, _) = state {
            previous = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        } else {
            previous = [:]
        }
        state = .ready(passages, translationAvailability: availability)
        guard !models.isEmpty else {
            passageModels = passages.map(PassageModel.init)
            models = Dictionary(uniqueKeysWithValues: passageModels.map { ($0.id, $0) })
            return
        }
        for passage in passages where previous[passage.id] != passage {
            staged[passage.id] = passage
            if let old = previous[passage.id], old.text != passage.text {
                applyCorrection(passage, first: old.text)
            }
        }
        scheduleRedraw()
    }

    private func scheduleRedraw() {
        guard !staged.isEmpty, redraw == nil else { return }
        let wait = Self.redrawInterval - (ContinuousClock.now - lastRedraw)
        guard wait > .zero else { return redrawNow() }
        redraw = Task {
            try? await Task.sleep(for: wait)
            redrawNow()
        }
    }

    /// Hands every staged passage to its model now.
    private func redrawNow() {
        redraw?.cancel()
        redraw = nil
        guard !staged.isEmpty else { return }
        for (id, passage) in staged { models[id]?.passage = passage }
        staged = [:]
        lastRedraw = .now
        redraws += 1
    }

    /// A re-read changed this passage's text. After collection finishes, its sightings get the new text, words,
    /// reading and translation, whatever the owner did to the passage. An unchanged sentence keeps its sighting.
    private func applyCorrection(_ passage: Passage, first: String) {
        let (language, origin, native, store, telemetry) = (language, origin, native, store, telemetry)
        let previous = collecting
        collecting = Task {
            await previous?.value
            let old = self.sentences[passage.id] ?? []
            let crop = self.prepared[passage.id]?.cropJPEG
            let fresh = await Task.detached(priority: .userInitiated) {
                Collector.sentenceOccasions(of: passage.text, id: passage.id, crop: crop, language: language, origin: origin,
                                              numbers: PassageRecord(passage))
            }.value
            await store.recordReadCorrection(first: first, corrected: passage.text, occasions: fresh, language: language)
            var now = old
            do {
                var unused = old
                var added: [NewOccasion] = []
                if old.count == 1, fresh.count == 1 {
                    // One sentence before and after: the sighting stays and takes the new text.
                    try await store.replaceTextInBackground(occasion: old[0].id, with: fresh[0].text, words: fresh[0].words,
                                                            reading: fresh[0].reading, language: language.id, native: native)
                    now = [Sentence(id: old[0].id, text: fresh[0].text, words: fresh[0].words)]
                } else {
                    now = []
                    for occasion in fresh {
                        if let at = unused.firstIndex(where: { $0.text == occasion.text }) {
                            now.append(unused.remove(at: at))
                        } else {
                            added.append(occasion)
                            now.append(Sentence(id: occasion.id, text: occasion.text, words: occasion.words))
                        }
                    }
                    for gone in unused { try await store.removeOccasionInBackground(gone.id) }
                    if !added.isEmpty { _ = try await store.collect(added, language: language, native: native) }
                }
            } catch {
                telemetry.record(error, stage: "replaceText")
            }
            self.sentences[passage.id] = now
            tokens[passage.id] = now.flatMap(\.words)
            self.prepared[passage.id] = Prepared(cropJPEG: crop, reading: Collector.reading(of: passage.text, fresh, language: language))
            await recordTranslations()
            onUpdate?()
        }
    }

    /// A passage's picture-filter numbers, for a word report.
    public func record(for id: Passage.ID) -> PassageRecord? {
        guard case .ready(let passages, _) = state, let index = passages.firstIndex(where: { $0.id == id }),
              let records = telemetry.event.passages, records.indices.contains(index) else { return nil }
        return records[index]
    }

    /// What a report carries from this capture: the passages (translation and words when ready)
    /// and the original screenshot (encoded when the report is saved).
    public func reportContent() -> ReportCapture {
        guard case .ready(let passages, _) = state else { return ReportCapture(passages: [], original: image.map(ReportImage.pixels)) }
        return ReportCapture(passages: passages.map { passage in
            CapturedPassage(text: passage.text, translation: passage.translation, rejection: passage.rejection?.rawValue,
                            words: tokens[passage.id].map { $0.map { CapturedWord(text: $0.text, readings: $0.readings) } })
        }, original: image.map(ReportImage.pixels))
    }

    /// The sighting that holds `word` in a passage, where a correction or word report applies.
    /// Nil before collection or if no sentence has the word.
    public func sentence(containing word: String, in passage: Passage.ID) -> Sentence? {
        sentences[passage]?.first { $0.words.contains { $0.text == word } }
    }

    /// Sets a sighting's text and words after a word report changed them, and the passage's words.
    public func update(_ sentence: UUID, in passage: Passage.ID, text: String? = nil, words: [WordToken]) {
        guard let at = sentences[passage]?.firstIndex(where: { $0.id == sentence }) else { return }
        if let text { sentences[passage]?[at].text = text }
        sentences[passage]?[at].words = words
        tokens[passage] = sentences[passage]?.flatMap(\.words)
    }

    /// Deletes a passage after the owner confirms. It leaves the screen at once. Then each sighting is removed
    /// from every word it gave (the words stay). This runs off the main actor after collection,
    /// so closing the capture still completes the write. Returns false before collection finishes (`summary` is nil), as a correction does.
    @discardableResult
    public func removePassage(_ id: Passage.ID) -> Bool {
        guard summary != nil, case .ready(let passages, let availability) = state,
              passages.contains(where: { $0.id == id }) else { return false }
        let gone = sentences[id] ?? []
        removed.insert(id)
        accepted.remove(id)
        failedAccepts.remove(id)
        staged[id] = nil
        models[id] = nil
        passageModels.removeAll { $0.id == id }
        tokens[id] = nil
        prepared[id] = nil
        sentences[id] = nil
        state = .ready(passages.filter { $0.id != id }, translationAvailability: availability)
        // By text: a passage stored by an earlier capture is not stored again, so these ids are not in the store.
        let texts = gone.isEmpty ? [passages.first { $0.id == id }?.text].compactMap { $0 } : gone.map(\.text)
        let (store, telemetry, language, native) = (store, telemetry, language.id, native)
        let previous = collecting
        collecting = Task {
            await previous?.value
            do { try await store.removeSightings(ofTexts: texts, language: language, native: native) } catch {
                telemetry.record(error, stage: "removePassage")
            }
            onUpdate?()
        }
        onUpdate?()
        return true
    }

    /// The owner merged or split words in the word sheet. `corrected` is the passage's words now.
    /// Each sentence's sighting moves from the words that left to those that arrived. A word that stays keeps its sighting.
    public func correct(_ passage: Passage, to corrected: [WordToken]) throws {
        let current = sentences[passage.id] ?? [Sentence(id: passage.id, text: passage.text, words: tokens[passage.id] ?? [])]
        // Words are in text order. Each belongs to the first sentence that has it after the previous word.
        var assigned = [[WordToken]](repeating: [], count: current.count)
        var at = 0
        var cursor = current[0].text.startIndex
        for word in corrected {
            while at < current.count {
                if let found = current[at].text.range(of: word.text, range: cursor..<current[at].text.endIndex) {
                    assigned[at].append(word)
                    cursor = found.upperBound
                    break
                }
                at += 1
                if at < current.count { cursor = current[at].text.startIndex }
            }
            guard at < current.count else { throw CorrectionError.acrossSentences }
        }
        for (index, sentence) in current.enumerated() {
            let before = Set(sentence.words.map(\.text)), after = Set(assigned[index].map(\.text))
            guard before != after else { continue }
            var added = Set<String>()
            let adding = assigned[index].filter { !before.contains($0.text) && added.insert($0.text).inserted }
            try store.correct(occasion: sentence.id, removing: Array(before.subtracting(after)), adding: adding,
                              reading: language.sentenceReading(of: sentence.text, words: assigned[index]),
                              language: language.id, native: native)
        }
        for (index, sentence) in current.enumerated() { update(sentence.id, in: passage.id, words: assigned[index]) }
        tokens[passage.id] = corrected
    }

    /// The pipeline's stream for this source: recognize a picture, or split shared text.
    private func updates() -> AsyncThrowingStream<CapturePipeline.Result, Error> {
        let telemetry = telemetry
        let onError: @Sendable (CapturePipeline.Stage?, Error) -> Void = { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
        switch source {
        case .image(let image):
            return pipeline.updates(on: image, skippingTop: skippingTop, onStep: telemetry.add, onFirstShown: telemetry.firstShown,
                                    onFirstTranslation: telemetry.firstTranslation, onReread: telemetry.rereads,
                                    onError: onError)
        case .text(let text):
            return pipeline.updates(for: TextPassages.split(text, language: language), onStep: telemetry.add,
                                    onFirstShown: telemetry.firstShown, onFirstTranslation: telemetry.firstTranslation,
                                    onError: onError)
        }
    }

    /// Waits until collection ends. Returns at once if it never started.
    public func collection() async {
        await collecting?.value
    }

    /// Prepares every passage and adds its words to To Learn. Starts when passages are recognized.
    /// Segmentation and crops run off the main actor, then one store save (001 research R3).
    /// It does not depend on the caller's lifetime, so it always completes.
    private func collect(_ passages: [Passage]) {
        if case .skip = collectionGate { return }
        let (image, language, origin, telemetry) = (image, language, origin, telemetry)
        let gate = collectionGate
        telemetry.collectStarted()
        let previous = collecting
        collecting = Task {
            if case .delay(let wait) = gate { try? await Task.sleep(for: wait) }
            await previous?.value
            let preparing = telemetry.elapsed
            let collected = await Task.detached(priority: .userInitiated) {
                await Collector.collect(passages, in: image, language: language, origin: origin)
            }.value
            let occasions = collected.flatMap(\.occasions)
            let crops = collected.count { $0.cropJPEG != nil }
            telemetry.add(TelemetryStep(.crop, crops == collected.count ? .succeeded : .partial,
                                        at: telemetry.elapsed, took: telemetry.elapsed - preparing,
                                        done: crops, total: collected.count))
            for passage in collected {
                prepared[passage.passage] = Prepared(cropJPEG: passage.cropJPEG, reading: passage.reading)
                tokens[passage.passage] = passage.words
                sentences[passage.passage] = passage.occasions.map { Sentence(id: $0.id, text: $0.text, words: $0.words) }
            }
            onUpdate?()
            let saving = telemetry.elapsed
            do {
                var summary = try await store.collect(occasions, language: language, native: native)
                if let earlier = self.summary {
                    summary = earlier.merged(with: summary)
                }
                self.summary = summary
                telemetry.collected(summary)
                telemetry.add(TelemetryStep(.collect, .succeeded, at: telemetry.elapsed, took: telemetry.elapsed - saving,
                                            done: summary.words))
                await recordTranslations()
            } catch {
                collectError = "Couldn't add words: \(error.localizedDescription)"
                telemetry.add(TelemetryStep(.collect, .failed, at: telemetry.elapsed, took: telemetry.elapsed - saving,
                                            note: String(describing: type(of: error))))
                telemetry.record(error, stage: "collect")
            }
            telemetry.collectFinished()
            refreshTimings()
            onUpdate?()
        }
    }

    /// e.g. "startup 12ms · capture succeeded · recognize ok @523ms 23 · … · total 2.0s".
    private func refreshTimings() {
        let event = telemetry.event
        timings = (["startup \(event.startupMs ?? 0)ms", TelemetrySnapshotEntry(event).summary,
                    "total \(Self.format(.now - created))"])
            .joined(separator: " · ")
        figures = event.figures
        Logger(subsystem: "com.davidshi.literacy", category: "perf").notice("\(self.timings, privacy: .public)")
    }

    /// Saves each translated passage's translation with its sighting.
    /// Runs after collection and again when translation ends, in whichever order they finish.
    private func recordTranslations() async {
        guard summary != nil, case .ready(let passages, _) = state else { return }
        // A paragraph's translation belongs to no single sentence. Its sightings get their own.
        let translations = Dictionary(uniqueKeysWithValues: passages.compactMap { passage in
            (sentences[passage.id]?.count ?? 1) == 1 ? passage.translation.map { (passage.id, $0) } : nil
        })
        do {
            try await store.setTranslationsInBackground(translations)
        } catch {
            telemetry.record(error, stage: "saveTranslations")
        }
    }

    /// Sentence translations saved per store job.
    private static let translationBatch = 20

    private static func format(_ d: Duration) -> String {
        let ms = d.milliseconds
        return ms < 1000 ? "\(ms)ms" : String(format: "%.1fs", Double(ms) / 1000)
    }
}
