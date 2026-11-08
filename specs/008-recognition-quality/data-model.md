# Data Model: Recognition Quality

Nothing persisted in SwiftData changes, so no migration. Telemetry is JSON; the new field is
optional, so older events still decode.

## Passage (transient, LiteracyKit) — changed

A passage is a line, or the joined lines of one paragraph (Story 5): `text` is the lines' text in reading order,
`boundingBox` covers them all, `confidence` is the lowest of the lines', `relativeHeight` the tallest line's.

| Field | Type | Notes |
|---|---|---|
| `confidence` | `Float` | Vision's observation confidence (Story 1). Default 1. |
| `relativeHeight` | `Double` | Box height ÷ median height of all lines on the screen. Default 1. |
| `rejection` | `PassageRejection?` | nil = kept. Cleared when the owner taps the outline (Story 1). |

`PassageRejection`: `.lowConfidence` (Story 1) · `.pictureLike`. Raw values are the
telemetry `reason` strings.

## LearningLanguage — changed

| Member | Notes |
|---|---|
| `minimumRecognitionConfidence: Float` | Story 1. Simplified Chinese: 0.3 (R1). |

## PassageRecord (telemetry) — new

One per recognized learnable passage, in screen order. No text (007-telemetry-logging Story 2).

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

## Word reports (Story 2) — new, JSON reports, no migration

`FeedbackReport.Kind` gains `.word`; `FeedbackReport` gains `word: WordReport?` (absent in older
reports, which still decode).

| `WordReport` field | Type | Notes |
|---|---|---|
| `mistake` | `notText` · `misread` · `split` · `meaning` | Story 2 |
| `words` | `[String]` | the picked words in passage order, at least one (Story 2); the opening word starts picked. A report filed before this has one `word` and no `words`; it decodes as `words = [word]` |
| `passageText` | `String` | as captured |
| `split` | `[String]` | learnable words as captured |
| `correctedText` | `String?` | required for `misread` (Story 2) |
| `correctedSplit` | `[String]?` | required for `split`; must join to the same characters as `split` |
| `note` | `String?` | any kind |
| `numbers` | `PassageRecord?` | from the capture's telemetry (Story 1); nil from To Learn |
| `languagePairID` | `String` | |
| `source` | `capture` · `toLearn` · `practice` | capture ⇒ attachment is the full original screen; the others carry the sighting's crop |

A `misread` correction with no learnable text is saved as `notText` (edge case).

## To Learn changes (Story 2)

- **Remove a sighting** (not text): unlink the occasion from every entry, delete entries left
  with no sightings (001-screenshot-translate-and-capture Story 3), delete the occasion and its crop.
- **Replace passage text** (misread): set the occasion's text and reading, then move its sightings
  from the old words to the words of the corrected text (as `correct`, 001-screenshot-translate-and-capture Story 3).
- Occasion text already exists as a stored field; only its value changes, so no schema change.

## Backtest (Story 3) — Mac only

- **Case**: one pulled word report + its image; id = report id.
- **Result file** `backlog/inbox/backtest-results.json`: `{ "<report id>": "pass" | "fail" }` from
  the last run. Regression = `pass` there, `fail` now.
