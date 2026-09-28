import Foundation
import CoreGraphics
import LiteracyKit
import Observation
import os

/// Collects stage durations reported from the pipeline.
private final class Laps: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: [(CapturePipeline.Stage, Duration)]())
    func add(_ stage: CapturePipeline.Stage, _ duration: Duration) { lock.withLock { $0.append((stage, duration)) } }
    var all: [(CapturePipeline.Stage, Duration)] { lock.withLock { $0 } }
}

@MainActor @Observable
final class CaptureViewModel {
    enum State: Equatable {
        case loading
        case noLearnableText
        case ready([Passage], translationAvailability: TranslationAvailability)
        case failed(String)
    }

    private(set) var state: State = .loading
    /// Debug timing line: stage durations and total since the screenshot arrived.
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
    private var collectLap: Duration?

    init(capture: CaptureRouter.Capture, services: AppServices) {
        self.capture = capture
        self.image = capture.image
        self.services = services
        language = services.languages.language
        native = services.languages.native.minimalIdentifier
        languagePairID = services.languages.pairID
    }

    func load() async {
        let viewStart = ContinuousClock.now - capture.receivedAt
        let laps = Laps()
        // Runs when translation finishes or the view closes (the task is cancelled).
        defer { recordTranslations() }
        defer {
            var parts = ["decode \(Self.format(capture.decodeTime))", "to view \(Self.format(viewStart))"]
            // Stage times are cumulative from the start of recognition.
            parts += laps.all.map { "\($0.0.rawValue) @\(Self.format($0.1))" }
            var passageCount = 0
            if case .ready(let passages, _) = state { passageCount = passages.count; parts.append("\(passageCount) passages") }
            if let collectLap { parts.append("collect @\(Self.format(collectLap))") }
            parts.append("total \(Self.format(.now - capture.receivedAt))")
            timings = parts.joined(separator: " · ")
            Logger(subsystem: "com.davidshi.literacy", category: "perf").notice("\(self.timings, privacy: .public)")
            let outcome: TelemetryOutcome = switch state {
            case .ready: .ready
            case .noLearnableText: .noLearnableText
            case .failed, .loading: .failed
            }
            let stages = Dictionary(laps.all.map { ($0.0.rawValue, $0.1) }, uniquingKeysWith: { _, last in last })
            try? TelemetryStore.app.record(TelemetryEvent(languagePairID: languagePairID, stages: stages,
                passageCount: passageCount, outcome: outcome, appVersion: AppVersion.current))
        }
        translating = true
        defer { translating = false }
        do {
            for try await update in services.pipeline.updates(on: image, report: { laps.add($0, $1) },
                                                               onError: { stage, error in
                try? TelemetryStore.app.record(TelemetryErrorEntry(stage: stage?.rawValue, error: error,
                    languagePairID: self.languagePairID, appVersion: AppVersion.current))
            }) {
                switch update {
                case .noLearnableText: state = .noLearnableText
                case .ready(let passages, let availability):
                    if case .loading = state { collect(passages) }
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
    private func collect(_ passages: [Passage]) {
        let (image, language, receivedAt) = (image, language, capture.receivedAt)
        Task {
            let occasions = await Task.detached(priority: .userInitiated) {
                Collector.occasions(for: passages, in: image, language: language)
            }.value
            for occasion in occasions { tokens[occasion.id] = occasion.words }
            do {
                summary = try services.store.collect(occasions, language: language, native: native)
                recordTranslations()
            } catch {
                collectError = "Couldn't add words: \(error.localizedDescription)"
            }
            let lap = ContinuousClock.now - receivedAt
            collectLap = lap
            if !timings.isEmpty { timings += " · collect @\(Self.format(lap))" }
            Logger(subsystem: "com.davidshi.literacy", category: "perf")
                .notice("collect @\(Self.format(lap), privacy: .public) · \(self.summary?.words ?? 0) words · \(self.summary?.new ?? 0) new")
        }
    }

    /// Saves the English of every translated passage with its sighting (spec FR-005b). Called
    /// after collection and again when translation ends, whichever order they finish in.
    private func recordTranslations() {
        guard summary != nil, case .ready(let passages, _) = state else { return }
        let translations = Dictionary(uniqueKeysWithValues: passages.compactMap { passage in
            passage.translation.map { (passage.id, $0) }
        })
        try? services.store.setTranslations(translations)
    }

    private static func format(_ d: Duration) -> String {
        let ms = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        return ms < 1000 ? "\(Int(ms))ms" : String(format: "%.1fs", ms / 1000)
    }
}
