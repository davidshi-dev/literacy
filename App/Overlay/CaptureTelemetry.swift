import Foundation
import LiteracyKit
import os

/// One capture's telemetry event (spec 007), built step by step and saved after each step so a
/// crash mid-capture still leaves its trail (FR-003). Its overall outcome is set once both the
/// pipeline and auto-collect have ended. Steps arrive from the pipeline's task and the main
/// actor; the lock keeps them, and the order they're saved in, consistent.
final class CaptureTelemetry: Sendable {
    private struct State {
        var event: TelemetryEvent
        var pipelineDone = false
        var collecting = false
    }

    let languagePairID: String
    private let writer: TelemetryWriter
    private let start = ContinuousClock.now
    private let state: OSAllocatedUnfairLock<State>

    init(languagePairID: String, writer: TelemetryWriter = .app) {
        self.languagePairID = languagePairID
        self.writer = writer
        state = OSAllocatedUnfairLock(initialState: State(event: TelemetryEvent(
            languagePairID: languagePairID, appVersion: AppVersion.current, session: writer.session)))
        save()
    }

    var event: TelemetryEvent { state.withLock { $0.event } }

    /// Since this capture's recognition started, for steps timed outside the pipeline.
    var elapsed: Duration { .now - start }

    func add(_ step: TelemetryStep) {
        update { event in
            event.steps.append(step)
            if step.name == .recognize, let done = step.done { event.passageCount = done }
        }
    }

    /// Which path showed this capture, and how long before recognition started.
    func started(mode: String, after startup: Duration) {
        update {
            $0.mode = mode
            $0.startupMs = startup.milliseconds
        }
    }

    func firstTranslation(at time: Duration) {
        update { $0.firstTranslationMs = time.milliseconds }
    }

    func collected(_ summary: CollectionSummary) {
        update {
            $0.wordsCollected = summary.words
            $0.wordsNew = summary.new
        }
    }

    func collectStarted() { state.withLock { $0.collecting = true } }
    func collectFinished() { update(collectFinished: true) { _ in } }
    func pipelineFinished() { update(pipelineFinished: true) { _ in } }

    func record(_ error: Error, stage: String) {
        writer.record(TelemetryErrorEntry(stage: stage, error: error, languagePairID: languagePairID,
                                          appVersion: AppVersion.current))
    }

    private func update(pipelineFinished: Bool = false, collectFinished: Bool = false,
                        _ change: (inout TelemetryEvent) -> Void) {
        // Unchecked: `change` runs synchronously inside the lock and is never stored.
        state.withLockUnchecked { state in
            change(&state.event)
            if pipelineFinished { state.pipelineDone = true }
            if collectFinished { state.collecting = false }
            // Recomputed on every change: a step reported after the view closed still counts.
            if state.pipelineDone && !state.collecting {
                state.event.outcome = TelemetryEvent.overall(state.event.steps)
            }
            writer.record(state.event)
        }
    }

    private func save() { state.withLock { writer.record($0.event) } }
}
