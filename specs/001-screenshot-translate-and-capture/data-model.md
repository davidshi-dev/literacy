# Data Model

## Persistent (SwiftData `SchemaV3`, `Vocabulary.store`)

**VocabEntry** (class `WordEntry`, aliased):

| Field | Notes |
|---|---|
| `languageRaw`, `nativeRaw` | BCP-47 ids; each (learning, native) pair is its own list |
| `text` | The word as written; unique on (`languageRaw`, `nativeRaw`, `text`) |
| `readings` | `[Reading]` from the dictionary; empty for words made by merging |
| `createdAt` | First sighting; the "Newest" order |
| `familiarityRaw` | 1–5, default 1; changes only through `setFamiliarity` |
| `learningStatusRaw` | Always `new` (reserved for the learning phase) |
| `sightingCount` | Equals `occasions.count`, kept by the store; the "Most seen" order |
| `occasions` | Many-to-many with `Occasion.entries` |

**Occasion**: `id` (unique; the `Passage.id`), `text` (indexed, Story 2; a lightweight migration), `reading?`, `translation?`, `cropJPEG?`
(external storage, ≤ 600 px long side, set for screenshots; retention deferred, Story 2), `originRaw`
(`screenshot` | `keyboard`), `capturedAt`, `entries`.

**Reading**: `pinyin` (tone-marked), `pinyinPlain` (toneless, for search), `definitions`.

Rules: an entry with no occasions does not exist (Story 3), unless its last sighting was deleted by the owner (Story 12: the word stays in To Learn); deleting an entry deletes occasions
left with no entries; `collect` skips occasion ids already stored.

## Transient

- **Passage**: `id`, `text`, normalized top-left `boundingBox`, `translation?`.
- **WordToken**: `text`, `readings`.
- **NewOccasion**: a prepared passage (id, text, reading, crop, origin, date, words).
- **CollectionSummary**: `words`, `new` (Story 2).

## Bundled dictionary (`cedict.sqlite`, read-only, committed)

`entries(id, simplified, traditional, pinyin, pinyin_plain, definitions JSON, frequency, sense_count, hsk_level)` indexed on
`simplified`; `meta(key, value)` holds the CC-CEDICT release, build date, entry count and the level list's source
(`level_source`, 024-word-levels) and the example-sentence pass lines (`sentence_lines`, 011-word-practice Story 2).
