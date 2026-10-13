import Foundation

/// How a capture ended overall (007-telemetry-logging), derived from its steps by `TelemetryEvent.overall`.
public enum TelemetryOutcome: String, Codable, Sendable {
    /// Still running; written so a crash mid-capture leaves a trail (FR-003).
    case inProgress
    /// Every step that ran succeeded.
    case succeeded
    /// Something showed, but a later step failed or did only part of its work
    /// (e.g. no translations because the pack is missing, or some crops failed).
    case partial
    case noLearnableText
    /// Nothing usable: recognition failed.
    case failed
    /// The owner closed the screen before every step finished.
    case cancelled
    /// Left `inProgress` by an earlier launch: the app was killed mid-capture.
    case interrupted
}

/// One step of a capture (007-telemetry-logging FR-001): recognize, reread (008-recognition-quality
/// FR-027: `done` = passages changed of `total` re-read), availability, engine (001-screenshot-translate-and-capture FR-043: when the translation
/// engine was ready), translate, crop, collect.
public struct TelemetryStep: Codable, Sendable, Equatable {
    public enum Name: String, Codable, Sendable { case recognize, reread, availability, engine, translate, crop, collect }

    public enum Outcome: String, Codable, Sendable {
        case succeeded
        /// Finished, but only `done` of `total` units worked.
        case partial
        case failed
        /// Not needed this time (e.g. translate with no passages).
        case skipped
        case cancelled
    }

    public let name: Name
    public let outcome: Outcome
    /// When the step ended, in milliseconds from the start of recognition.
    public let atMs: Int?
    /// How long the step itself took (007-telemetry-logging FR-024), so a step that runs beside others shows its cost.
    /// Missing in events written before it.
    public let durationMs: Int?
    /// Units the step handled, out of `total`: passages recognized or translated, crops made,
    /// words collected.
    public let done: Int?
    public let total: Int?
    /// Short technical detail, never on-screen text: the availability status reported,
    /// `notInstalled`, an error type.
    public let note: String?

    public init(_ name: Name, _ outcome: Outcome, at: Duration? = nil, took: Duration? = nil, done: Int? = nil,
                total: Int? = nil, note: String? = nil) {
        self.name = name
        self.outcome = outcome
        atMs = at.map(\.milliseconds)
        durationMs = took.map(\.milliseconds)
        self.done = done
        self.total = total
        self.note = note
    }
}

/// One capture attempt (007-telemetry-logging FR-001): each step's result and timing, the overall outcome,
/// language pair, passage count and what auto-collect saved. Its initializer never takes
/// recognized text or a screenshot, so it structurally cannot carry either (FR-005).
public struct TelemetryEvent: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    /// The app launch that wrote it; an `inProgress` event from another launch was interrupted.
    public let session: UUID
    /// e.g. `"zh-Hans>en"` — identifiers only, never a display name.
    public let languagePairID: String
    public let appVersion: String
    public var outcome: TelemetryOutcome
    /// In the order they finished.
    public var steps: [TelemetryStep]
    public var passageCount: Int
    /// Milliseconds from the start of recognition to the recognized passages first shown (007-telemetry-logging FR-024).
    public var firstShownMs: Int?
    /// Milliseconds from the start of recognition to the first translation shown.
    public var firstTranslationMs: Int?
    /// Collection (001-screenshot-translate-and-capture): distinct words added to To Learn, and how many were new.
    public var wordsCollected: Int?
    public var wordsNew: Int?
    /// Each recognized passage's numbers, for tuning the picture filter (008-recognition-quality FR-007).
    /// Missing in events written before 008-recognition-quality.
    public var passages: [PassageRecord]?
    /// What the re-read did with each recognized passage, in the same order as `passages`
    /// (007-telemetry-logging FR-025). Nil when no re-read ran.
    public var rereads: [RereadRecord]?
    /// How the result was shown: `"overlay"` (the full-screen view) or `"card"` (the background
    /// snippet over the source app, backlog `return-to-source`). Absent in events before it.
    public var mode: String?
    /// Milliseconds from the screenshot reaching the app to recognition starting: decoding, plus
    /// opening the view (overlay) or loading settings (card). Step times are after this.
    public var startupMs: Int?

    public init(languagePairID: String, appVersion: String, session: UUID, id: UUID = UUID(),
                createdAt: Date = .now) {
        self.id = id
        self.createdAt = createdAt
        self.session = session
        self.languagePairID = languagePairID
        self.appVersion = appVersion
        outcome = .inProgress
        steps = []
        passageCount = 0
    }

    public func step(_ name: TelemetryStep.Name) -> TelemetryStep? {
        steps.last { $0.name == name }
    }

    /// The overall outcome once no more steps will run. A step run again (translate after the
    /// pack is downloaded) counts only its last attempt.
    public static func overall(_ all: [TelemetryStep]) -> TelemetryOutcome {
        var latest: [TelemetryStep.Name: TelemetryStep] = [:]
        for step in all { latest[step.name] = step }
        let steps = Array(latest.values)
        let recognize = latest[.recognize]
        switch recognize?.outcome {
        case .failed: return .failed
        // Closed before recognition finished.
        case .cancelled, nil: return .cancelled
        default: break
        }
        if recognize?.done == 0 { return .noLearnableText }
        if steps.contains(where: { $0.outcome == .cancelled }) { return .cancelled }
        if steps.contains(where: { $0.outcome == .failed || $0.outcome == .partial }) { return .partial }
        return .succeeded
    }
}

/// One recognized passage, as numbers only (008-recognition-quality FR-007, 007-telemetry-logging FR-005): built from a `Passage`
/// without keeping any of its text.
public struct PassageRecord: Codable, Sendable, Hashable {
    public let confidence: Float
    /// Height ÷ the screen's median line height, to 2 decimals.
    public let relativeHeight: Double
    /// Characters, whitespace excluded.
    public let characters: Int
    /// Kept when recognized; a later tap sets `accepted` instead.
    public let kept: Bool
    /// The `PassageRejection` raw value when not kept.
    public let reason: String?
    /// True once the owner tapped the rejected passage to keep it.
    public var accepted: Bool?

    public init(confidence: Float, relativeHeight: Double, characters: Int, kept: Bool, reason: String?,
                accepted: Bool? = nil) {
        self.confidence = confidence
        self.relativeHeight = relativeHeight
        self.characters = characters
        self.kept = kept
        self.reason = reason
        self.accepted = accepted
    }

    public init(_ passage: Passage) {
        self.init(confidence: passage.confidence, relativeHeight: (passage.relativeHeight * 100).rounded() / 100,
                  characters: passage.text.count { !$0.isWhitespace }, kept: passage.isKept,
                  reason: passage.rejection?.rawValue)
    }
}

/// What the re-read did with one passage, as numbers only (008-recognition-quality FR-025, 007-telemetry-logging FR-025): never its text.
public struct RereadRecord: Codable, Sendable, Hashable {
    public enum Outcome: String, Codable, Sendable {
        /// Not read again; `reason` says why.
        case notAttempted
        /// Read again; the first text stands (the same text, or nothing read).
        case unchanged
        /// Read again and took the new text.
        case changed
        /// Read again to a different text that a guard refused (FR-025).
        case keptFirst
    }

    public let outcome: Outcome
    /// `rejected`, `noLearnableText` or `confident` when not attempted.
    public let reason: String?
    public let confidenceBefore: Float
    public let charactersBefore: Int
    /// What the re-read read, when it read anything; characters exclude whitespace.
    public let confidenceAfter: Float?
    public let charactersAfter: Int?

    public init(outcome: Outcome, reason: String?, confidenceBefore: Float, charactersBefore: Int,
                confidenceAfter: Float? = nil, charactersAfter: Int? = nil) {
        self.outcome = outcome
        self.reason = reason
        self.confidenceBefore = confidenceBefore
        self.charactersBefore = charactersBefore
        self.confidenceAfter = confidenceAfter
        self.charactersAfter = charactersAfter
    }

    public static func notAttempted(reason: String, confidence: Float, characters: Int) -> RereadRecord {
        RereadRecord(outcome: .notAttempted, reason: reason, confidenceBefore: confidence, charactersBefore: characters)
    }
}

/// One handled error or unexpected condition (007-telemetry-logging FR-002). `message` is built from the
/// error's own description, never from recognized/translated text, and is capped so a runaway
/// error description can't grow the store.
public struct TelemetryErrorEntry: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    /// The step in progress when the error occurred, if known.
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

/// A translation benchmark run from Debug mode (007-telemetry-logging), kept so it can be pulled like the
/// rest of telemetry. Its text is the benchmark's own fixed sentences, never on-screen text.
public struct TelemetryBenchmark: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let appVersion: String
    public let lines: [String]

    public init(lines: [String], appVersion: String, id: UUID = UUID(), createdAt: Date = .now) {
        self.id = id
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.lines = lines
    }
}

extension Duration {
    /// Whole milliseconds, for telemetry that reads well once pulled.
    public var milliseconds: Int {
        Int(components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000)
    }
}

/// A recent event or error copied into a `FeedbackReport` at filing time (007-telemetry-logging FR-008), so
/// the report stays meaningful after the telemetry store later evicts the originals (R6).
public struct TelemetrySnapshotEntry: Codable, Sendable, Hashable {
    public let createdAt: Date
    public let summary: String

    public init(createdAt: Date, summary: String) {
        self.createdAt = createdAt
        self.summary = summary
    }

    /// e.g. `capture succeeded · recognize ok @554ms 23 · translate partial @934ms 20/23 · 23 passages · 12 words, 3 new`
    public init(_ event: TelemetryEvent) {
        var parts = ["capture \(event.outcome.rawValue)"]
        parts += event.steps.map { step in
            var s = "\(step.name.rawValue) \(step.outcome == .succeeded ? "ok" : step.outcome.rawValue)"
            if let ms = step.atMs { s += " @\(Self.format(ms))" }
            if let done = step.done { s += " \(done)" + (step.total.map { "/\($0)" } ?? "") }
            if let note = step.note { s += " (\(note))" }
            return s
        }
        parts.append("\(event.passageCount) passages")
        if let rejected = event.passages?.count(where: { !$0.kept }), rejected > 0 { parts.append("\(rejected) rejected") }
        if let words = event.wordsCollected { parts.append("\(words) words, \(event.wordsNew ?? 0) new") }
        createdAt = event.createdAt
        summary = parts.joined(separator: " · ")
    }

    public init(_ error: TelemetryErrorEntry) {
        createdAt = error.createdAt
        summary = "error @\(error.stage ?? "?"): \(error.message)"
    }

    static func format(_ ms: Int) -> String {
        ms < 1000 ? "\(ms)ms" : String(format: "%.1fs", Double(ms) / 1000)
    }
}
