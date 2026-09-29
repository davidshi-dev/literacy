import Foundation
import CoreGraphics
import LiteracyKit
import Observation
import os

@MainActor @Observable
final class CaptureViewModel {
    enum State: Equatable {
        case loading
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
        case failed(String)
    }

    private(set) var state: State = .loading
    /// Debug mode's timing line: each step, and the total since the screenshot arrived.
    private(set) var timings = ""
    /// True while translations are still streaming in.
    private(set) var translating = false
    /// Set once every word on the screen has been collected into To Learn (spec FR-006).
    private(set) var summary: CollectionSummary?
    private(set) var collectError: String?
    /// Each passage's words as collected, then as corrected in the word sheet (research R4).
    var tokens: [Passage.ID: [WordToken]] = [:]
    let image: CGImage
    /// Fixed at capture time, so a language change mid-capture can't mix languages (spec 005 FR-007).
    let language: any LearningLanguage
    /// BCP-47 id of the native language: with `language`, picks the To Learn list.
    let native: String
    private let capture: CaptureRouter.Capture
    private let services: AppServices
    private let languagePairID: String
    /// This capture's telemetry event (spec 007); replaced only by `retranslate`'s own steps.
    private var telemetry: CaptureTelemetry?
    private var viewStart: Duration = .zero

    init(capture: CaptureRouter.Capture, services: AppServices) {
        self.capture = capture
        self.image = capture.image
        self.services = services
        language = services.languages.language
        native = services.languages.native.minimalIdentifier
        languagePairID = services.languages.pairID
    }

    func load() async {
        viewStart = ContinuousClock.now - capture.receivedAt
        let telemetry = CaptureTelemetry(languagePairID: languagePairID)
        self.telemetry = telemetry
        telemetry.started(mode: "overlay", after: viewStart)
        // Runs when translation finishes or the view closes (the task is cancelled).
        defer { recordTranslations() }
        defer {
            telemetry.pipelineFinished()
            refreshTimings()
        }
        translating = true
        defer { translating = false }
        do {
            for try await update in services.pipeline.updates(
                on: image, onStep: telemetry.add, onFirstTranslation: telemetry.firstTranslation,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                switch update {
                case .noLearnableText: state = .noLearnableText
                case .ready(let passages, let availability):
                    if case .loading = state { collect(passages, telemetry) }
                    state = .ready(passages, translationAvailability: availability)
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Translates the passages on screen again, after the language pack has been downloaded.
    /// Recorded as another translate step of the same capture.
    func retranslate() async {
        guard case .ready(let passages, _) = state, let telemetry else { return }
        defer { recordTranslations() }
        defer { refreshTimings() }
        translating = true
        defer { translating = false }
        do {
            for try await update in services.pipeline.retranslate(
                passages, onStep: telemetry.add,
                onError: { telemetry.record($1, stage: $0?.rawValue ?? "pipeline") }
            ) {
                if case .ready(let passages, let availability) = update {
                    state = .ready(passages, translationAvailability: availability)
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Adds every word on the screen to To Learn (spec FR-001). Starts as soon as passages are
    /// recognized; segmentation and crops run off the main actor, then one store save (research
    /// R5). Not tied to the view's lifetime, so a started collection always completes.
    private func collect(_ passages: [Passage], _ telemetry: CaptureTelemetry) {
        let (image, language) = (image, language)
        telemetry.collectStarted()
        Task {
            let occasions = await Task.detached(priority: .userInitiated) {
                Collector.occasions(for: passages, in: image, language: language)
            }.value
            let crops = occasions.count { $0.cropJPEG != nil }
            telemetry.add(TelemetryStep(.crop, crops == occasions.count ? .succeeded : .partial,
                                        at: telemetry.elapsed, done: crops, total: occasions.count))
            for occasion in occasions { tokens[occasion.id] = occasion.words }
            do {
                let summary = try services.store.collect(occasions, language: language, native: native)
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
        }
    }

    /// `timings` from the telemetry event: e.g. "decode 1ms · to view 31ms · capture succeeded ·
    /// recognize ok @523ms 23 · … · total 2.0s".
    private func refreshTimings() {
        guard let telemetry else { return }
        let total = ContinuousClock.now - capture.receivedAt
        timings = (["decode \(Self.format(capture.decodeTime))", "to view \(Self.format(viewStart))",
                    TelemetrySnapshotEntry(telemetry.event).summary, "total \(Self.format(total))"])
            .joined(separator: " · ")
        Logger(subsystem: "com.davidshi.literacy", category: "perf").notice("\(self.timings, privacy: .public)")
    }

    /// Saves the English of every translated passage with its sighting (spec FR-005b). Called
    /// after collection and again when translation ends, whichever order they finish in.
    private func recordTranslations() {
        guard summary != nil, case .ready(let passages, _) = state else { return }
        let translations = Dictionary(uniqueKeysWithValues: passages.compactMap { passage in
            passage.translation.map { (passage.id, $0) }
        })
        do {
            try services.store.setTranslations(translations)
        } catch {
            telemetry?.record(error, stage: "saveTranslations")
        }
    }

    private static func format(_ d: Duration) -> String {
        let ms = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        return ms < 1000 ? "\(Int(ms))ms" : String(format: "%.1fs", ms / 1000)
    }
}
