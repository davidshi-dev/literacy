# LiteracyKit API changes (008)

Only additions and changed behaviour; everything else is as in 001/003/005/007/009.

```swift
public enum PassageRejection: String, Codable, Sendable { case lowConfidence, pictureLike }

public struct Passage {                      // + fields, all with defaults (existing call sites compile)
    public let confidence: Float
    public let relativeHeight: Double
    public var rejection: PassageRejection?
    public var isKept: Bool { rejection == nil }
}

public protocol LearningLanguage {
    var minimumRecognitionConfidence: Float { get }     // FR-002
}

/// Pure: decides which passages look like pictures (FR-002, FR-003). Tested without Vision.
public struct PictureFilter: Sendable {
    public init(minimumConfidence: Float)
    /// `lines`: the box of every recognized line on the screen, any language (R2), normalized
    /// top-left like `Passage.boundingBox`. Median height sets the scale; positions decide isolation.
    public func apply(to passages: [Passage], lines: [CGRect]) -> [Passage]
}

public struct PassageRecord: Codable, Sendable, Equatable { … }   // data-model.md
public struct TelemetryEvent { public var passages: [PassageRecord]? }
```

## Behaviour

- `VisionTextRecognizer.passages(in:)` returns kept **and** rejected passages, screen order.
- `CapturePipeline.updates`: `.ready` carries all passages; only kept ones are translated.
  `.noLearnableText` only when there are none at all. All rejected → `.ready`, translate `skipped`.
- `CapturePipeline.retranslate`: kept passages only.
- `CaptureSession` collects kept passages only and records `PassageRecord`s once recognized.
- `CaptureSession.accept(_ id: Passage.ID) async` (new): clears the rejection, translates that
  passage, collects its words (summary counts add up), marks the record `accepted`. No-op for a
  kept or unknown id.
- `CaptureSession.hiddenCount: Int` (new): rejected passages not yet accepted, for the card.

## Word reports and backtest (US3–US4)

```swift
public struct WordReport: Codable, Sendable, Equatable { … }        // data-model.md
public struct FeedbackReport { public var word: WordReport? }       // Kind gains .word

extension VocabularyStore {
    public func removeOccasion(_ id: UUID) throws                    // FR-014
    public func replaceText(occasion id: UUID, with text: String, words: [WordToken],
                            reading: String?, language: String, native: String) throws   // FR-015
}

/// Applies the To Learn fix for a word report, then saves the report (FR-012–FR-017).
public struct WordReporter {
    public init(store: VocabularyStore, feedback: FeedbackStore, language: any LearningLanguage, native: String)
    /// `image`: the capture's original screen (PNG) or the sighting's crop (JPEG, stored as PNG).
    public func file(_ report: WordReport, occasion: UUID?, image: Data?, appVersion: String,
                     telemetry: [TelemetrySnapshotEntry]?) throws
}
```

Backtest (test target, Mac only): `Backtest.cases(in: URL)`, `Backtest.run(_:) -> [CaseResult]`,
`CaseResult` = case id, mistake, status (`pass` · `fail` · `open` · `cropOnly`), expected, actual.
