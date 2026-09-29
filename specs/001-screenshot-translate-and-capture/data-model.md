# Data Model: Screenshot Translate & Save to "To Learn"

## Persistent (SwiftData, App Group container)

### VocabEntry

| Field | Type | Rules |
|---|---|---|
| `simplified` | String | Unique. Non-empty, Han characters only. |
| `readings` | [Reading] | ≥ 0 (empty when not in dictionary). First reading is the display reading. |
| `createdAt` | Date | Set on first save; never changes. |
| `tier` | PriorityTier | Default `.now`. |
| `learningStatus` | LearningStatus | Always `.new` in this feature. Owned by Phase 2. |
| `sources` | [VocabSource] | ≥ 1. Cascade with entry. |

`Reading` (Codable value): `pinyin` (tone marks, e.g. "tiān qì"), `pinyinPlain` (toneless,
lowercase, no spaces, e.g. "tianqi" — for search), `definitions` ([String], CC-CEDICT order).

### VocabSource

| Field | Type | Rules |
|---|---|---|
| `sentence` | String | The passage text as recognized. |
| `cropJPEG` | Data | External storage. ≤ 600 px long side. |
| `origin` | CaptureOrigin | `.screenshot` in this feature; `.keyboard` reserved. |
| `capturedAt` | Date | Time of save. |
| `entry` | VocabEntry | Inverse relationship. |

### Enums

- `PriorityTier`: `now` (0), `later` (1), `rarely` (2). Stored as Int so Phase 2 can order by it.
- `LearningStatus`: `new`. Further cases are added by Phase 2.
- `CaptureOrigin`: `screenshot`, `keyboard`.

### State transitions (tier)

```
        pushBack          pushBack          pushBack
  now ───────────▶ later ───────────▶ rarely ─────┐
   ▲                 │                   │  ◀──────┘ (stays rarely)
   └──── bringForward ┴──── bringForward ─┘
```

- Re-saving an existing word appends a `VocabSource`; tier and learningStatus are unchanged.
- No deletion of entries or sources in this feature.

## Transient (in memory only, never persisted)

- **Capture**: screenshot `CGImage` + pixel size. Released when the view closes or a new capture
  arrives.
- **Passage**: `id`, `text`, `boundingBox` (normalized, top-left origin after conversion),
  `translation: String?` (nil until translated or when the pack is missing).
- **WordToken**: `text`, `range` in passage, `readings: [Reading]`, `isSaved: Bool` (derived from
  store), `isSelected: Bool`.

## Bundled read-only dictionary (`cedict.sqlite`)

```
entries(
  id INTEGER PRIMARY KEY,
  simplified TEXT NOT NULL,
  traditional TEXT NOT NULL,
  pinyin TEXT NOT NULL,        -- tone marks
  pinyin_plain TEXT NOT NULL,  -- toneless, no spaces
  definitions TEXT NOT NULL    -- JSON array of strings
)
INDEX entries_simplified ON entries(simplified)
meta(key TEXT PRIMARY KEY, value TEXT)  -- cedict_release, build_date, entry_count
```
