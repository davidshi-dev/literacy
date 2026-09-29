# Data Model: Auto-collect (SchemaV2)

> Formerly spec 003 (auto-collect), merged into 001 (2026-09-29). Requirement IDs below are 001's (see `collection-id-map.md`); "US1–US4" of the old spec are 001 US5–US8. Other text is kept as written.

`reading` (first named `pinyin`), `translation` and `VocabEntry.nativeRaw` were added to `Occasion` on 2026-09-28, before SchemaV2 was installed
anywhere, so SchemaV2 was changed in place (no migration).

Replaces 001's model (now frozen as `LegacySchemaV1`, used only by the import, research R3).
Stored with SwiftData in a new store file, `Vocabulary.store`, in the App Group container
(app container while signing with the Personal Team, as in 001).

## VocabEntry

One word in To Learn. The persisted class and entity are named `WordEntry` (research R3); the
public API calls it `VocabEntry` through a typealias.

| Field | Type | Notes |
|---|---|---|
| `languageRaw` | String | BCP-47 learning-language id; `"zh-Hans"` for everything in this feature (spec 005 adds others). |
| `nativeRaw` | String | BCP-47 native-language id. Each (learning, native) pair is its own list (spec 005 FR-007a); 001 imports get `"en"`. |
| `text` | String | The word as written (001's `simplified`). Unique per list: `#Unique([\.languageRaw, \.nativeRaw, \.text])`. |
| `readings` | [Reading] | From CC-CEDICT; empty for words the user created by merging (R4). |
| `createdAt` | Date | First sighting. The list's "Newest" order. |
| `familiarityRaw` | Int | `Familiarity`, 1–5, default 1. |
| `learningStatusRaw` | String | `LearningStatus`; always `new` in this feature. |
| `sightingCount` | Int | Equals `occasions.count`; kept by the store (R2). "Most seen" order. |
| `occasions` | [Occasion] | Many-to-many, inverse `Occasion.entries`. |

**Rules**: lookup and de-duplication are by `(languageRaw, nativeRaw, text)`. An entry with `sightingCount == 0` must not exist (FR-030); deleting an entry
deletes occasions it leaves without entries (R7). Familiarity changes only through
`setFamiliarity` (FR-035).

## Occasion

One time something was seen or typed. A link to an entry is one sighting.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | `@Attribute(.unique)`. The `Passage.id` for screenshots (R5). |
| `text` | String | Passage text (screenshot). In 004: the text typed. |
| `reading` | String? | `LearningLanguage.sentenceReading` of the passage (pinyin for Chinese: one tone-marked group per word, non-Chinese text kept). Set at collection, rewritten by `correct`. Nil for 001 imports (derived when shown). |
| `translation` | String? | The passage in the list's native language, recorded when translation finishes or the view closes. Nil if unavailable. |
| `cropJPEG` | Data? | `@Attribute(.externalStorage)`, ≤ 600 px long side. Always set for screenshots; nil for keyboard (004). |
| `originRaw` | String | `CaptureOrigin`: `screenshot` (`keyboard` in 004). |
| `capturedAt` | Date | Time of capture. |
| `entries` | [VocabEntry] | Many-to-many. |

## Enums

- `Familiarity: Int` — `unfamiliar = 1`, `recognize`, `know`, `confident`, `fullyFamiliar`.
- `LearningStatus` — `new` (unchanged).
- `CaptureOrigin` — `screenshot`, `keyboard` (unchanged).
- `PriorityTier` — **removed** (kept only inside `LegacySchemaV1`).

## Transient (not stored)

- `NewOccasion`: `id`, `text`, `pinyin`, `cropJPEG`, `origin`, `capturedAt`, `words: [WordToken]` — one
  passage prepared for collection.
- `CollectionSummary`: `words` (distinct words collected), `new` (entries created) — FR-027.

## Import from 001 (R3)

| 001 | SchemaV2 |
|---|---|
| `VocabEntry.simplified` | `text` |
| — | `languageRaw` = `"zh-Hans"`, `nativeRaw` = `"en"` |
| `VocabEntry.readings`, `createdAt` | same |
| `VocabEntry.tierRaw` now / later / rarely | `familiarityRaw` 1 / 3 / 5 |
| `VocabSource` rows with equal `(sentence, capturedAt)` | one `Occasion` (`text` = sentence, first row's crop, `id` = new UUID) |
| `VocabSource.entry` | link entry ↔ that occasion |
| — | `sightingCount` = linked occasions |

After import: entry count equals the 001 entry count, and each entry's `sightingCount` equals its
001 source count. Only then are the 001 files deleted.
