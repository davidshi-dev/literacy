# Contract: LiteracyKit error and feature reports API (006)

```swift
public struct FeedbackReport: Codable, Identifiable, Hashable, Sendable {
    public let telemetry: [TelemetrySnapshotEntry]?   // from TelemetryStore.recent(_:) (007)
    // id, createdAt, kind, text, expected, screen, appVersion, images: unchanged
}
```

`FeedbackStore.add`/`update`/`all` keep the file-per-report shape under `Documents/Feedback/`.
