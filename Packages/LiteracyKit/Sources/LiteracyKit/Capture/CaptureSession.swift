import CoreGraphics
import Foundation
import Observation
import os

/// One screenshot from capture to To Learn, shared by every way of showing it (the full-screen
/// overlay and the card over the source app): recognize and translate (streamed), prepare each
/// passage (crop, reading, words), collect every word into To Learn (001 FR-021), save the
/// translations with their sightings (001 FR-026), and record telemetry (spec 007).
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
    /// Each passage's words as collected, then as corrected in the word sheet (collection research R4).
    public var tokens: [Passage.ID: [WordToken]] = [:]
    /// Debug mode's timing line: startup, each step, and the total so far.
    public private(set) var timings = ""
    /// Called after every change, for a view that isn't observing (the card's redraw).
    @ObservationIgnored public var onUpdate: (@MainActor () -> Void)?

    public let image: CGImage
    /// Fixed at capture time, so a language change mid-capture can't mix languages (005 FR-007).
    public let language: any LearningLanguage
    /// BCP-47 id of the native language: with `language`, picks the To Learn list.
    public let native: String
    public let telemetry: CaptureTelemetry

    private let pipeline: CapturePipeline
    private let store: VocabularyStore
    private let created = ContinuousClock.now
    @ObservationIgnored private var collecting: Task<Void, Never>?
    @ObservationIgnored private var started = false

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
            onUpdate?()
        }
        do {
            for try await update in pipeline.updates(
                on: image, onStep: telemetry.add, onFirstTranslation: telemetry.firstTranslation,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                switch update {
                case .noLearnableText: state = .noLearnableText
                case .ready(let passages, let availability):
                    if case .loading = state { collect(passages) }
                    state = .ready(passages, translationAvailability: availability)
                }
                onUpdate?()
            }
        } catch {
            state = .failed(error.localizedDescription)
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
                    state = .ready(passages, translationAvailability: availability)
                    onUpdate?()
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Waits until collection into To Learn has finished (or returns at once if it never started).
    public func collection() async {
        await collecting?.value
    }

    /// Prepares every passage and adds its words to To Learn. Starts as soon as passages are
    /// recognized; segmentation and crops run off the main actor, then one store save (collection
    /// research R5). Not tied to the caller's lifetime, so a started collection always completes.
    private func collect(_ passages: [Passage]) {
        let (image, language, telemetry) = (image, language, telemetry)
        telemetry.collectStarted()
        collecting = Task {
            let occasions = await Task.detached(priority: .userInitiated) {
                Collector.occasions(for: passages, in: image, language: language)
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
                let summary = try store.collect(occasions, language: language, native: native)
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

    /// Saves the translation of every translated passage with its sighting (001 FR-026). Called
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
