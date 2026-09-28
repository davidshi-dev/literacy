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
    let image: CGImage
    private let capture: CaptureRouter.Capture
    private let pipeline: CapturePipeline
    private let languagePairID: String

    init(capture: CaptureRouter.Capture, pipeline: CapturePipeline, languagePairID: String) {
        self.capture = capture
        self.image = capture.image
        self.pipeline = pipeline
        self.languagePairID = languagePairID
    }

    func load() async {
        let viewStart = ContinuousClock.now - capture.receivedAt
        let laps = Laps()
        defer {
            var parts = ["decode \(Self.format(capture.decodeTime))", "to view \(Self.format(viewStart))"]
            // Stage times are cumulative from the start of recognition.
            parts += laps.all.map { "\($0.0.rawValue) @\(Self.format($0.1))" }
            var passageCount = 0
            if case .ready(let passages, _) = state { passageCount = passages.count; parts.append("\(passageCount) passages") }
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
            for try await update in pipeline.updates(on: image, report: { laps.add($0, $1) },
                                                      onError: { stage, error in
                try? TelemetryStore.app.record(TelemetryErrorEntry(stage: stage?.rawValue, error: error,
                    languagePairID: languagePairID, appVersion: AppVersion.current))
            }) {
                switch update {
                case .noLearnableText: state = .noLearnableText
                case .ready(let passages, let availability): state = .ready(passages, translationAvailability: availability)
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Saves every unsaved word in every passage, each with its own passage as source (FR-013b).
    /// Returns how many words were added.
    func addAllOnScreen(segmenter: any WordSegmenting, store: VocabularyStore) throws -> Int {
        guard case .ready(let passages, _) = state else { return 0 }
        var added = 0
        for passage in passages {
            let words = segmenter.words(in: passage.text)
            guard !words.isEmpty else { continue }
            let crop = try Crop.jpeg(from: image, box: passage.boundingBox)
            added += try store.save(words, source: NewSource(sentence: passage.text, cropJPEG: crop, origin: .screenshot))
        }
        return added
    }

    private static func format(_ d: Duration) -> String {
        let ms = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        return ms < 1000 ? "\(Int(ms))ms" : String(format: "%.1fs", ms / 1000)
    }
}
