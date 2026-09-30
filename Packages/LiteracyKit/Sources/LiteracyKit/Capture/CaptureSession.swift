import CoreGraphics
import Foundation
import Observation
import os

/// One passage as the overlay draws it (001-screenshot-translate-and-capture FR-048): its own observable value, so a
/// translation or a correction redraws this passage only. Its box never changes (008-recognition-quality FR-024).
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

/// One screenshot from capture to To Learn, shared by every way of showing it (the full-screen
/// overlay and the card over the source app): recognize and translate (streamed), prepare each
/// passage (crop, reading, words), collect every word into To Learn (001-screenshot-translate-and-capture FR-021), save the
/// translations with their sightings (001-screenshot-translate-and-capture FR-026), and record telemetry (007-telemetry-logging).
@MainActor @Observable
public final class CaptureSession {
    public enum State: Equatable {
        case loading
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
        case failed(String)
    }

    /// A passage's crop and reading, available as soon as the screen is read.
    public struct Prepared: Equatable, Sendable {
        public let cropJPEG: Data?
        public let reading: String?
    }

    public private(set) var state: State = .loading
    /// One model per recognized passage, made when they are first shown; a change redraws only its
    /// passage, at most every 100 ms (001-screenshot-translate-and-capture FR-048). `state` holds the same passages.
    public private(set) var passageModels: [PassageModel] = []
    /// True while translations are still streaming in.
    public private(set) var translating = false
    /// Set once every word on the screen has been collected into To Learn.
    public private(set) var summary: CollectionSummary?
    public private(set) var collectError: String?
    /// Translation stopped with an error after passages were shown (FR-053): they stay on screen.
    /// `retranslate()` is the retry. Cleared when a retry starts.
    public private(set) var error: String?
    /// Passages the owner tapped to keep whose translation failed (FR-054); `accept(_:)` retries.
    public private(set) var failedAccepts: Set<Passage.ID> = []
    /// Kept passages translated out of all kept passages, for "12 of 15 translated" (FR-054).
    public var translationProgress: (done: Int, total: Int) {
        guard case .ready(let passages, _) = state else { return (0, 0) }
        let kept = passages.filter(\.isKept)
        return (kept.count { $0.translation != nil }, kept.count)
    }
    public private(set) var prepared: [Passage.ID: Prepared] = [:]
    /// Each passage's words as collected, then as corrected in the word sheet (001-screenshot-translate-and-capture research R3).
    public var tokens: [Passage.ID: [WordToken]] = [:]
    /// Debug mode's timing line: startup, each step, and the total so far.
    public private(set) var timings = ""
    /// Passages rejected as pictures and not tapped (008-recognition-quality FR-008).
    public var hiddenCount: Int {
        guard case .ready(let passages, _) = state else { return 0 }
        return passages.count { !$0.isKept }
    }
    /// Called after every change, for a view that isn't observing (the card's redraw).
    @ObservationIgnored public var onUpdate: (@MainActor () -> Void)?
    /// When set, this many kept passages are prepared first, on their own, so a view showing only
    /// the first page needn't wait for the rest (009-capture-card FR-020).
    @ObservationIgnored public var prepareFirst: Int?

    public let image: CGImage
    /// Fixed at capture time, so a language change mid-capture can't mix languages (005-language-selection FR-007).
    public let language: any LearningLanguage
    /// BCP-47 id of the native language: with `language`, picks the To Learn list.
    public let native: String
    public let telemetry: CaptureTelemetry

    private let pipeline: CapturePipeline
    private let store: VocabularyStore
    private let created = ContinuousClock.now
    @ObservationIgnored private var collecting: Task<Void, Never>?
    @ObservationIgnored private var started = false
    /// Passages the owner tapped to keep (008-recognition-quality FR-004), re-applied to every streamed update.
    @ObservationIgnored private var accepted: Set<Passage.ID> = []
    @ObservationIgnored private var models: [Passage.ID: PassageModel] = [:]
    @ObservationIgnored private var staged: [Passage.ID: Passage] = [:]
    @ObservationIgnored private var lastRedraw = ContinuousClock.now - .seconds(1)
    @ObservationIgnored private var redraw: Task<Void, Never>?
    /// Times the models were updated, for tests of the coalescing.
    @ObservationIgnored private(set) var redraws = 0
    static let redrawInterval = Duration.milliseconds(100)

    public init(image: CGImage, pipeline: CapturePipeline, language: any LearningLanguage, native: String,
                store: VocabularyStore, telemetry: CaptureTelemetry) {
        self.image = image
        self.pipeline = pipeline
        self.language = language
        self.native = native
        self.store = store
        self.telemetry = telemetry
    }

    /// Reads and translates the screen, recording how it is shown (`mode`, e.g. "overlay" or
    /// "card") and the time from the screenshot arriving to this call. Runs once: a later call,
    /// e.g. the overlay opening a capture the card started, does nothing. Cancelling stops
    /// translation (recorded as cancelled); collection, once started, always completes.
    public func run(mode: String, startup: Duration) async {
        guard !started else { return }
        started = true
        let telemetry = telemetry
        telemetry.started(mode: mode, after: startup)
        defer { recordTranslations() }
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
            for try await update in pipeline.updates(
                on: image, onStep: telemetry.add, onFirstShown: telemetry.firstShown,
                onFirstTranslation: telemetry.firstTranslation, onReread: telemetry.rereads,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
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
    }

    /// Translates the kept passages that have no translation: after the language pack has been
    /// downloaded, or as the retry of a translation that stopped or left some out (FR-053, FR-054).
    /// Recorded as another translate step of the same capture.
    public func retranslate() async {
        guard case .ready(let passages, _) = state else { return }
        let telemetry = telemetry
        error = nil
        defer { recordTranslations() }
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

    /// Keeps a passage that was rejected as a picture (008-recognition-quality FR-004): translates it and adds its
    /// words to To Learn, for this capture only. Does nothing for a kept or unknown passage, except
    /// to translate again one whose translation failed (FR-054).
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
            // Recorded by the pipeline. The passage stays kept and untranslated, with a retry.
            if !Task.isCancelled && !(error is CancellationError) { failedAccepts.insert(id) }
            onUpdate?()
        }
        recordTranslations()
    }

    /// Translation stopped with `error`: what is on screen stays, with a banner (FR-053); before
    /// anything was shown, the capture has failed.
    private func fail(_ error: Error) {
        guard !Task.isCancelled, !(error is CancellationError) else { return }
        if case .ready = state {
            self.error = error.localizedDescription
        } else {
            state = .failed(error.localizedDescription)
        }
    }

    /// `incoming` with the owner's taps applied: an accepted passage stays kept and keeps the
    /// translation it already has, whatever a stream that started before the tap says.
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

    /// The translations in `translated`, put on the passages already shown; nothing else changes.
    private func showTranslations(of translated: [Passage], _ availability: TranslationAvailability) {
        guard case .ready(let current, _) = state else { return }
        let translations = Dictionary(uniqueKeysWithValues: translated.map { ($0.id, $0.translation) })
        show(current.map { passage in
            var passage = passage
            passage.translation = translations[passage.id].flatMap { $0 } ?? passage.translation
            return passage
        }, availability)
    }

    /// Makes `passages` the state. Only passages that differ are handed to their models, at most every
    /// 100 ms (FR-048); one whose text differs is a re-read's correction and is applied to To Learn
    /// once collection has finished (008-recognition-quality FR-026, FR-028).
    private func show(_ passages: [Passage], _ availability: TranslationAvailability) {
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
            if let old = previous[passage.id], old.text != passage.text { applyCorrection(passage) }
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

    /// A re-read changed this passage's text: its sighting gets the new text, words, reading and
    /// translation, after collection has finished so the sighting exists (008-recognition-quality FR-028), whatever
    /// the owner has done with the passage since (FR-029).
    private func applyCorrection(_ passage: Passage) {
        let (language, native, store, telemetry) = (language, native, store, telemetry)
        let previous = collecting
        collecting = Task {
            await previous?.value
            let prepared = await Task.detached(priority: .userInitiated) {
                Collector.prepare(passage.text, language: language)
            }.value
            do {
                try store.replaceText(occasion: passage.id, with: passage.text, words: prepared.words,
                                      reading: prepared.reading, language: language.id, native: native)
            } catch {
                telemetry.record(error, stage: "replaceText")
            }
            tokens[passage.id] = prepared.words
            self.prepared[passage.id] = Prepared(cropJPEG: self.prepared[passage.id]?.cropJPEG, reading: prepared.reading)
            recordTranslations()
            onUpdate?()
        }
    }

    /// A passage's picture-filter numbers as recorded (008-recognition-quality FR-007), for a word report.
    public func record(for id: Passage.ID) -> PassageRecord? {
        guard case .ready(let passages, _) = state, let index = passages.firstIndex(where: { $0.id == id }),
              let records = telemetry.event.passages, records.indices.contains(index) else { return nil }
        return records[index]
    }

    /// What a report filed now carries from this capture (006-error-and-feature-reports FR-005, FR-014): the passages as
    /// they are (translation and words when ready) and the original screenshot (encoded when the report is saved).
    public func reportContent() -> ReportCapture {
        guard case .ready(let passages, _) = state else { return ReportCapture(passages: [], original: .pixels(image)) }
        return ReportCapture(passages: passages.map { passage in
            CapturedPassage(text: passage.text, translation: passage.translation, rejection: passage.rejection?.rawValue,
                            words: tokens[passage.id].map { $0.map { CapturedWord(text: $0.text, readings: $0.readings) } })
        }, original: .pixels(image))
    }

    /// Waits until collection into To Learn has finished (or returns at once if it never started).
    public func collection() async {
        await collecting?.value
    }

    /// Prepares every passage and adds its words to To Learn. Starts as soon as passages are
    /// recognized; segmentation and crops run off the main actor, then one store save (001-screenshot-translate-and-capture
    /// research R3). Not tied to the caller's lifetime, so a started collection always completes.
    private func collect(_ passages: [Passage]) {
        let (image, language, telemetry) = (image, language, telemetry)
        telemetry.collectStarted()
        let previous = collecting
        collecting = Task {
            await previous?.value
            let preparing = telemetry.elapsed
            let occasions = await Task.detached(priority: .userInitiated) {
                await Collector.occasions(for: passages, in: image, language: language)
            }.value
            let crops = occasions.count { $0.cropJPEG != nil }
            telemetry.add(TelemetryStep(.crop, crops == occasions.count ? .succeeded : .partial,
                                        at: telemetry.elapsed, took: telemetry.elapsed - preparing,
                                        done: crops, total: occasions.count))
            for occasion in occasions {
                prepared[occasion.id] = Prepared(cropJPEG: occasion.cropJPEG, reading: occasion.reading)
                tokens[occasion.id] = occasion.words
            }
            onUpdate?()
            let saving = telemetry.elapsed
            do {
                var summary = try await store.collect(occasions, language: language, native: native)
                if let earlier = self.summary {
                    summary = CollectionSummary(words: earlier.words + summary.words, new: earlier.new + summary.new)
                }
                self.summary = summary
                telemetry.collected(summary)
                telemetry.add(TelemetryStep(.collect, .succeeded, at: telemetry.elapsed, took: telemetry.elapsed - saving,
                                            done: summary.words))
                recordTranslations()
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
        Logger(subsystem: "com.davidshi.literacy", category: "perf").notice("\(self.timings, privacy: .public)")
    }

    /// Saves the translation of every translated passage with its sighting (001-screenshot-translate-and-capture FR-026). Called
    /// after collection and again when translation ends, whichever order they finish in.
    private func recordTranslations() {
        guard summary != nil, case .ready(let passages, _) = state else { return }
        let translations = Dictionary(uniqueKeysWithValues: passages.compactMap { passage in
            passage.translation.map { (passage.id, $0) }
        })
        do {
            try store.setTranslations(translations)
        } catch {
            telemetry.record(error, stage: "saveTranslations")
        }
    }

    private static func format(_ d: Duration) -> String {
        let ms = d.milliseconds
        return ms < 1000 ? "\(ms)ms" : String(format: "%.1fs", Double(ms) / 1000)
    }
}
