import Foundation

/// How a capture ended (spec 007). Mirrors `CaptureViewModel.State` minus `.loading`.
public enum TelemetryOutcome: String, Codable, Sendable {
    case ready, noLearnableText, failed
}

/// One capture attempt (spec 007 FR-001): stage timings, language pair, passage count, outcome.
/// Its initializer never takes recognized text or a screenshot, so it structurally cannot carry
/// either (FR-005) — a guarantee, not a rule to remember at each call site.
public struct TelemetryEvent: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    /// e.g. `"zh-Hans>en"` — identifiers only, never a display name.
    public let languagePairID: String
    /// `CapturePipeline.Stage.rawValue` -> duration since capture start.
    public let stages: [String: Duration]
    public let passageCount: Int
    public let outcome: TelemetryOutcome
    public let appVersion: String

    public init(languagePairID: String, stages: [String: Duration], passageCount: Int,
                outcome: TelemetryOutcome, appVersion: String, id: UUID = UUID(), createdAt: Date = .now) {
        self.id = id
        self.createdAt = createdAt
        self.languagePairID = languagePairID
        self.stages = stages
        self.passageCount = passageCount
        self.outcome = outcome
        self.appVersion = appVersion
    }
}

/// One handled error or unexpected condition (spec 007 FR-002). `message` is built from the
/// error's own description, never from recognized/translated text, and is capped so a runaway
/// error description can't grow the store.
public struct TelemetryErrorEntry: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    /// The stage in progress when the error occurred, if known.
    public let stage: String?
    public let message: String
    public let languagePairID: String
    public let appVersion: String

    public init(stage: String?, error: Error, languagePairID: String, appVersion: String,
                id: UUID = UUID(), createdAt: Date = .now) {
        self.id = id
        self.createdAt = createdAt
        self.stage = stage
        self.message = String(describing: error).prefix(200).description
        self.languagePairID = languagePairID
        self.appVersion = appVersion
    }
}

/// A recent event or error copied into a `FeedbackReport` at filing time (spec 007 FR-008), so
/// the report stays meaningful after the telemetry store later evicts the originals (R6).
public struct TelemetrySnapshotEntry: Codable, Sendable, Hashable {
    public let createdAt: Date
    public let summary: String

    public init(createdAt: Date, summary: String) {
        self.createdAt = createdAt
        self.summary = summary
    }

    public init(_ event: TelemetryEvent) {
        let stageParts = event.stages.sorted { $0.key < $1.key }
            .map { "\($0.key) \(Self.format($0.value))" }
            .joined(separator: " ")
        createdAt = event.createdAt
        summary = "capture \(stageParts) · \(event.passageCount) passages · \(event.outcome.rawValue)"
    }

    public init(_ error: TelemetryErrorEntry) {
        createdAt = error.createdAt
        summary = "error @\(error.stage ?? "?"): \(error.message)"
    }

    private static func format(_ d: Duration) -> String {
        let ms = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        return ms < 1000 ? "\(Int(ms))ms" : String(format: "%.1fs", ms / 1000)
    }
}
