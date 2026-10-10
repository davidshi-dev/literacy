# Data Model: Recognition Quality

Nothing persisted in SwiftData changes, so no migration. Telemetry is JSON; the new field is
optional, so older events still decode.

## Passage (transient, LiteracyKit) — changed

A passage is a line, or the joined lines of one paragraph (FR-031): `text` is the lines' text in reading order,
`boundingBox` covers them all, `confidence` is the lowest of the lines', `relativeHeight` the tallest line's.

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
- `recognize.done` stays the count of learnable passages (a paragraph counts once), kept + rejected, so 007's
  `noLearnableText` still means "nothing to show at all".
- `translate.total` and the collected occasions count kept passages only; a tap adds one.

## Word reports (US3) — new, JSON reports, no migration

`FeedbackReport.Kind` gains `.word`; `FeedbackReport` gains `word: WordReport?` (absent in older
reports, which still decode).

| `WordReport` field | Type | Notes |
|---|---|---|
| `mistake` | `notText` · `misread` · `split` · `meaning` | FR-010 |
| `word` | `String` | the word the report was started from |
| `passageText` | `String` | as captured |
| `split` | `[String]` | learnable words as captured |
| `correctedText` | `String?` | required for `misread` (FR-011) |
| `correctedSplit` | `[String]?` | required for `split`; must join to the same characters as `split` |
| `note` | `String?` | any kind |
| `numbers` | `PassageRecord?` | from the capture's telemetry (FR-007); nil from To Learn |
| `languagePairID` | `String` | |
| `source` | `capture` · `toLearn` | capture ⇒ attachment is the full original screen |

A `misread` correction with no learnable text is saved as `notText` (edge case).

## To Learn changes (US3)

- **Remove a sighting** (not text): unlink the occasion from every entry, delete entries left
  with no sightings (001 FR-030), delete the occasion and its crop.
- **Replace passage text** (misread): set the occasion's text and reading, then move its sightings
  from the old words to the words of the corrected text (as `correct`, 001 FR-029).
- Occasion text already exists as a stored field; only its value changes, so no schema change.

## Backtest (US4) — Mac only

- **Case**: one pulled word report + its image; id = report id.
- **Result file** `backlog/inbox/backtest-results.json`: `{ "<report id>": "pass" | "fail" }` from
  the last run. Regression = `pass` there, `fail` now.
