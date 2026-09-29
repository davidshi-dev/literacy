# Contract: LiteracyKit telemetry API (007)

```swift
public enum TelemetryOutcome: String, Codable, Sendable { case ready, noLearnableText, failed }

public struct TelemetryEvent: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let languagePairID: String
    public let stages: [String: Duration]     // CapturePipeline.Stage.rawValue -> duration
    public let passageCount: Int
    public let outcome: TelemetryOutcome
    public let appVersion: String

    public init(languagePairID: String, stages: [CapturePipeline.Stage: Duration],
                passageCount: Int, outcome: TelemetryOutcome, appVersion: String,
                id: UUID = UUID(), createdAt: Date = .now)
}

public struct TelemetryErrorEntry: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let stage: CapturePipeline.Stage?
    public let message: String                // truncated to 200 chars on init
    public let languagePairID: String
    public let appVersion: String

    public init(stage: CapturePipeline.Stage?, error: Error, languagePairID: String,
                appVersion: String, id: UUID = UUID(), createdAt: Date = .now)
}

/// Files under Documents/Telemetry: `<id>.event.json` / `<id>.error.json`. Caps and evicts oldest
/// on add (500 events, 200 errors). Mirrors FeedbackStore's file-per-entry shape (spec 007 US4).
public struct TelemetryStore: Sendable {
    public static var app: TelemetryStore { get }   // Documents/Telemetry in the app container
    public init(folder: URL)

    public func record(_ event: TelemetryEvent) throws
    public func record(_ error: TelemetryErrorEntry) throws

    /// All events, newest first.
    public func events() throws -> [TelemetryEvent]
    /// All errors, newest first.
    public func errors() throws -> [TelemetryErrorEntry]
    /// Newest `limit` events and errors combined, newest first — for attaching to a Feedback report.
    public func recent(_ limit: Int) throws -> [TelemetrySnapshotEntry]
}

public struct TelemetrySnapshotEntry: Codable, Sendable {
    public let createdAt: Date
    public let summary: String
}
```

## CapturePipeline additions (existing type, new hook)

```swift
public struct CapturePipeline: Sendable {
    // existing `report` callback for stage durations, unchanged.

    /// Fired once, right before an error is re-thrown from `updates(on:report:onError:)`.
    public func updates(on image: CGImage,
                        report: @escaping @Sendable (Stage, Duration) -> Void = { _, _ in },
                        onError: @escaping @Sendable (Stage?, Error) -> Void = { _, _ in })
        -> AsyncThrowingStream<Result, Error>
}
```

`Stage?` is `nil` when the error happens outside a named stage (shouldn't occur today, but keeps
the hook honest rather than guessing a stage).

## FeedbackStore changes (existing type, spec 007 US4)

```swift
public struct FeedbackReport: Codable, Identifiable, Hashable, Sendable {
    // `timings: String?` removed.
    public let telemetry: [TelemetrySnapshotEntry]?   // new, replaces `timings`
    // all other fields unchanged
}
```

`FeedbackStore.add`/`update`/`all` are unchanged (same file-per-report shape); only the payload
field changes.

## tools/pull_telemetry.sh (new script contract)

```text
Usage: tools/pull_telemetry.sh [device-id]
Copies Documents/Telemetry from the connected iPhone (via devicectl, same pattern as
pull_diagnostics.sh) to a local temp dir and prints a summary: event count, error count,
oldest/newest timestamps, then the errors in full (they're rarer and most diagnostic).
Exits with "No telemetry yet." (not an error) if the folder is empty or absent.
```
