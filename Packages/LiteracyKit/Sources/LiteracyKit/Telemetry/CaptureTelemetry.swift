import Foundation
import os

/// One capture's telemetry event (007-telemetry-logging), built step by step and saved after each step so a
/// crash mid-capture still leaves its trail (FR-003). Its overall outcome is set once both the
/// pipeline and auto-collect have ended. Steps arrive from the pipeline's task and the main
/// actor; the lock keeps them, and the order they're saved in, consistent.
public final class CaptureTelemetry: Sendable {
    private struct State {
        var event: TelemetryEvent
        var pipelineDone = false
        var collecting = false
    }

    public let languagePairID: String
    private let appVersion: String
    private let writer: TelemetryWriter
    private let start = ContinuousClock.now
    private let state: OSAllocatedUnfairLock<State>

    public init(languagePairID: String, appVersion: String, writer: TelemetryWriter = .app) {
        self.languagePairID = languagePairID
        self.appVersion = appVersion
        self.writer = writer
        state = OSAllocatedUnfairLock(initialState: State(event: TelemetryEvent(
            languagePairID: languagePairID, appVersion: appVersion, session: writer.session)))
        save()
    }

    public var event: TelemetryEvent { state.withLock { $0.event } }

    /// Since this capture's recognition started, for steps timed outside the pipeline.
    public var elapsed: Duration { .now - start }

    public func add(_ step: TelemetryStep) {
        update { event in
            event.steps.append(step)
            if step.name == .recognize, let done = step.done { event.passageCount = done }
        }
    }

    /// Which path showed this capture, and how long before recognition started.
    public func started(mode: String, after startup: Duration) {
        update {
            $0.mode = mode
            $0.startupMs = startup.milliseconds
        }
    }

    public func firstShown(at time: Duration) {
        update { $0.firstShownMs = time.milliseconds }
    }

    public func firstTranslation(at time: Duration) {
        update { $0.firstTranslationMs = time.milliseconds }
    }

    /// Each recognized passage's numbers (008-recognition-quality FR-007), in screen order.
    public func recognized(_ passages: [Passage]) {
        update { $0.passages = passages.map(PassageRecord.init) }
    }

    /// What the re-read did with each recognized passage, in screen order (007-telemetry-logging FR-025).
    public func rereads(_ records: [RereadRecord]) {
        update { $0.rereads = records }
    }

    /// The owner kept the passage at `index` of `recognized` (008-recognition-quality FR-004).
    public func accepted(at index: Int) {
        update { event in
            guard let passages = event.passages, passages.indices.contains(index) else { return }
            event.passages?[index].accepted = true
        }
    }

    public func collected(_ summary: CollectionSummary) {
        update {
            $0.wordsCollected = summary.words
            $0.wordsNew = summary.new
        }
    }

    public func collectStarted() { state.withLock { $0.collecting = true } }
    public func collectFinished() { update(collectFinished: true) { _ in } }
    public func pipelineFinished() { update(pipelineFinished: true) { _ in } }

    public func record(_ error: Error, stage: String) {
        writer.record(TelemetryErrorEntry(stage: stage, error: error, languagePairID: languagePairID,
                                          appVersion: appVersion))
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
