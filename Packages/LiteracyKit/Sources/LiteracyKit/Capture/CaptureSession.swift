import CoreGraphics
import Foundation
import Observation
import os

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
    /// True while translations are still streaming in.
    public private(set) var translating = false
    /// Set once every word on the screen has been collected into To Learn.
    public private(set) var summary: CollectionSummary?
    public private(set) var collectError: String?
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

    public let source: CaptureSource
    /// The picture, for a capture of one; nil for shared text.
    public var image: CGImage? { source.image }
    /// How the words are recorded: a screenshot is Reading, a photo is Viewing.
    public let origin: CaptureOrigin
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

    public convenience init(image: CGImage, origin: CaptureOrigin = .screenshot, pipeline: CapturePipeline,
                language: any LearningLanguage, native: String, store: VocabularyStore, telemetry: CaptureTelemetry) {
        self.init(source: .image(image), origin: origin, pipeline: pipeline, language: language, native: native,
                  store: store, telemetry: telemetry)
    }

    /// Shared text (002-viewing-capture FR-017): Reading, like a screenshot.
    public convenience init(text: String, pipeline: CapturePipeline, language: any LearningLanguage, native: String,
                            store: VocabularyStore, telemetry: CaptureTelemetry) {
        self.init(source: .text(text), origin: .screenshot, pipeline: pipeline, language: language, native: native,
                  store: store, telemetry: telemetry)
    }

    private init(source: CaptureSource, origin: CaptureOrigin, pipeline: CapturePipeline,
                 language: any LearningLanguage, native: String, store: VocabularyStore, telemetry: CaptureTelemetry) {
        self.source = source
        self.origin = origin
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
            onUpdate?()
        }
        do {
            for try await update in updates() {
                switch update {
                case .noLearnableText: state = .noLearnableText
                case .ready(let passages, let availability):
                    if case .loading = state {
                        telemetry.recognized(passages)
                        collect(passages.filter(\.isKept))
                    }
                    state = .ready(merged(passages), translationAvailability: availability)
                }
                onUpdate?()
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// The pipeline's stream for this source: recognize a picture, or split shared text (002-viewing-capture FR-017).
    private func updates() -> AsyncThrowingStream<CapturePipeline.Result, Error> {
        let telemetry = telemetry
        let (onStep, onFirst) = (telemetry.add, telemetry.firstTranslation)
        let onError: @Sendable (CapturePipeline.Stage?, Error) -> Void = { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
        switch source {
        case .image(let image):
            return pipeline.updates(on: image, onStep: onStep, onFirstTranslation: onFirst, onError: onError)
        case .text(let text):
            return pipeline.updates(for: TextPassages.split(text, language: language), onStep: onStep,
                                    onFirstTranslation: onFirst, onError: onError)
        }
    }

    /// Translates the passages again, after the language pack has been downloaded. Recorded as
    /// another translate step of the same capture.
    public func retranslate() async {
        guard case .ready(let passages, _) = state else { return }
        let telemetry = telemetry
        defer { recordTranslations() }
        defer { refreshTimings() }
        translating = true
        defer {
            translating = false
            onUpdate?()
        }
        do {
            for try await update in pipeline.retranslate(
                passages, onStep: telemetry.add,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                if case .ready(let passages, let availability) = update {
                    state = .ready(merged(passages), translationAvailability: availability)
                    onUpdate?()
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Keeps a passage that was rejected as a picture (008-recognition-quality FR-004): translates it and adds its
    /// words to To Learn, for this capture only. Does nothing for a kept or unknown passage.
    public func accept(_ id: Passage.ID) async {
        guard case .ready(let passages, let availability) = state,
              let index = passages.firstIndex(where: { $0.id == id }), !passages[index].isKept else { return }
        let passage = passages[index]
        accepted.insert(id)
        telemetry.accepted(at: index)
        state = .ready(merged(passages), translationAvailability: availability)
        onUpdate?()
        var kept = passage
        kept.rejection = nil
        collect([kept])
        let telemetry = telemetry
        do {
            for try await update in pipeline.retranslate(
                [kept], onStep: telemetry.add,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                guard case .ready(let translated, let availability) = update,
                      case .ready(let current, _) = state else { continue }
                let translation = translated.first?.translation
                state = .ready(current.map { $0.id == id ? Self.with(translation, $0) : $0 },
                               translationAvailability: availability)
                onUpdate?()
            }
        } catch {
            // Recorded by the pipeline; the passage stays untranslated.
        }
        recordTranslations()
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

    private static func with(_ translation: String?, _ passage: Passage) -> Passage {
        var passage = passage
        passage.translation = translation ?? passage.translation
        return passage
    }

    /// A passage's picture-filter numbers as recorded (008-recognition-quality FR-007), for a word report.
    public func record(for id: Passage.ID) -> PassageRecord? {
        guard case .ready(let passages, _) = state, let index = passages.firstIndex(where: { $0.id == id }),
              let records = telemetry.event.passages, records.indices.contains(index) else { return nil }
        return records[index]
    }

    /// What a report filed now carries from this capture (006-error-and-feature-reports FR-005, FR-014): the passages as
    /// they are (translation and words when ready) and the original screenshot as PNG.
    public func reportContent() -> ReportCapture {
        guard case .ready(let passages, _) = state else { return ReportCapture(passages: [], original: image.flatMap(Crop.png)) }
        return ReportCapture(passages: passages.map { passage in
            CapturedPassage(text: passage.text, translation: passage.translation, rejection: passage.rejection?.rawValue,
                            words: tokens[passage.id].map { $0.map { CapturedWord(text: $0.text, readings: $0.readings) } })
        }, original: image.flatMap(Crop.png))
    }

    /// Waits until collection into To Learn has finished (or returns at once if it never started).
    public func collection() async {
        await collecting?.value
    }

    /// Prepares every passage and adds its words to To Learn. Starts as soon as passages are
    /// recognized; segmentation and crops run off the main actor, then one store save (001-screenshot-translate-and-capture
    /// research R3). Not tied to the caller's lifetime, so a started collection always completes.
    private func collect(_ passages: [Passage]) {
        let (source, language, origin, telemetry) = (source, language, origin, telemetry)
        telemetry.collectStarted()
        let previous = collecting
        collecting = Task {
            await previous?.value
            let occasions = await Task.detached(priority: .userInitiated) {
                Collector.occasions(for: passages, in: source.image, language: language, origin: origin)
            }.value
            let crops = occasions.count { $0.cropJPEG != nil }
            telemetry.add(TelemetryStep(.crop, crops == occasions.count ? .succeeded : .partial,
                                        at: telemetry.elapsed, done: crops, total: occasions.count))
            for occasion in occasions {
                prepared[occasion.id] = Prepared(cropJPEG: occasion.cropJPEG, reading: occasion.reading)
                tokens[occasion.id] = occasion.words
            }
            onUpdate?()
            do {
                var summary = try store.collect(occasions, language: language, native: native)
                if let earlier = self.summary {
                    summary = CollectionSummary(words: earlier.words + summary.words, new: earlier.new + summary.new)
                }
                self.summary = summary
                telemetry.collected(summary)
                telemetry.add(TelemetryStep(.collect, .succeeded, at: telemetry.elapsed, done: summary.words))
                recordTranslations()
            } catch {
                collectError = "Couldn't add words: \(error.localizedDescription)"
                telemetry.add(TelemetryStep(.collect, .failed, at: telemetry.elapsed,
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
