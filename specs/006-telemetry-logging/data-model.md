# Data Model: On-Device Telemetry & Diagnostic Logging

No SwiftData/UserDefaults model. Two file-backed entities under `Documents/Telemetry/`, one JSON
file per instance (`<uuid>.json`), read/written by `TelemetryStore` (see contracts).

## TelemetryEvent (one per capture attempt — FR-001)

| Field | Type | Rule |
|---|---|---|
| `id` | UUID | primary key / filename |
| `createdAt` | Date | ISO-8601 encoded |
| `languagePairID` | String | e.g. `"zh-Hans>en"`; identifiers only, never display names or text (R4) |
| `stages` | `[Stage: Duration]` (encoded as array of `{stage, milliseconds}`) | one entry per `CapturePipeline.Stage` reached before completion/failure |
| `passageCount` | Int | 0 for `.noLearnableText` |
| `outcome` | `Outcome` | `.ready`, `.noLearnableText`, or `.failed` |
| `appVersion` | String | same format as `FeedbackReport.appVersion` |

## TelemetryErrorEntry (one per handled error — FR-002)

| Field | Type | Rule |
|---|---|---|
| `id` | UUID | primary key / filename |
| `createdAt` | Date | ISO-8601 encoded |
| `stage` | `CapturePipeline.Stage?` | which stage the error occurred in, if known |
| `message` | String | ≤ 200 chars, built from the error's type/description only — never from passage/recognized text (R4, FR-005) |
| `languagePairID` | String | same as above |
| `appVersion` | String | |

## Shared

- **`Outcome`**: `ready`, `noLearnableText`, `failed` — mirrors `CaptureViewModel.State` cases
  minus `.loading`.
- **Cap**: `TelemetryStore` keeps at most 500 `TelemetryEvent` and 200 `TelemetryErrorEntry` files;
  `add` evicts the oldest of that kind first once over cap (R2, FR-007).

## TelemetrySnapshotEntry (embedded in a Feedback report — FR-008)

A small Codable projection stored *inside* `FeedbackReport`, not a separate file:

| Field | Type | Rule |
|---|---|---|
| `createdAt` | Date | copied from the source event/error at filing time |
| `summary` | String | one line, e.g. `"capture recognize 210ms translate 640ms · 4 passages · ready"` or `"error @translate: <message>"` |

`FeedbackReport.telemetry: [TelemetrySnapshotEntry]?` replaces `FeedbackReport.timings: String?`.
Snapshots are copied, not referenced, so a filed report stays meaningful after the telemetry store
later evicts the originals (R6).
