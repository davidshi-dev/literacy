# Data Model: Recognition Quality

Nothing persisted in SwiftData changes, so no migration. Telemetry is JSON; the new field is
optional, so older events still decode.

## Passage (transient, LiteracyKit) — changed

| Field | Type | Notes |
|---|---|---|
| `confidence` | `Float` | Vision's observation confidence (FR-001). Default 1. |
| `relativeHeight` | `Double` | Box height ÷ median height of all lines on the screen. Default 1. |
| `rejection` | `PassageRejection?` | nil = kept. Cleared when the owner taps the outline (FR-004). |

`PassageRejection`: `.lowConfidence` (FR-002) · `.pictureLike` (FR-003). Raw values are the
telemetry `reason` strings.

## LearningLanguage — changed

| Member | Notes |
|---|---|
| `minimumRecognitionConfidence: Float` | FR-002. Simplified Chinese: 0.3 (R1). |

## PassageRecord (telemetry) — new

One per recognized learnable passage, in screen order. No text (007 FR-005).

| Field | Type |
|---|---|
| `confidence` | `Float` |
| `relativeHeight` | `Double`, 2 decimals |
| `characters` | `Int`, whitespace excluded |
| `kept` | `Bool` |
| `reason` | `String?` — rejection raw value |
| `accepted` | `Bool?` — true when the owner tapped a rejected outline |

## TelemetryEvent — changed

- `passages: [PassageRecord]?` — set when recognition finishes; `accepted` updated on tap.
- Snapshot summary (`TelemetrySnapshotEntry`) adds `· N rejected` when N > 0.

## State rules

- Recognized → kept | rejected(reason). Rejected → kept (tap, one capture only). No other moves.
- `recognize.done` stays the count of learnable passages, kept + rejected, so 007's
  `noLearnableText` still means "nothing to show at all".
- `translate.total` and the collected occasions count kept passages only; a tap adds one.
