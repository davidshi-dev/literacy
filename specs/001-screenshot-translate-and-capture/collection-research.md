# Research: Auto-collect Words, Sightings & Familiarity

> Formerly spec 003 (auto-collect), merged into 001 (2026-09-29). Requirement IDs below are 001's (see `collection-id-map.md`); "US1–US4" of the old spec are 001 US5–US8. Other text is kept as written.

Builds on 001's research (R1–R7). Only decisions new to this feature are recorded here.

## R1. What a sighting is stored as

- **Decision**: a new `Occasion` model holds what was seen once: its id, the passage text, one
  cropped image, origin and date. `VocabEntry` ↔ `Occasion` is many-to-many; one link is one
  sighting. Every word in a passage links to the same occasion.
- **Rationale**: a recognized line holds ~8 words. A crop per word (001's `VocabSource` shape)
  stores the same image ~8×: at ~10 KB per line crop and ~10 screens a day that is ~70 MB/week
  against ~9 MB shared (SC-013). The shared occasion is also the natural key for corrections
  (R4): "this passage's sightings" = the links to one occasion. Many-to-many makes "one
  sighting per passage" (FR-024) structural rather than checked.
- **Alternatives considered**: keep `VocabSource` per word and add an occasion id (simplest
  migration, 8× storage, duplicate passage text); an explicit `Sighting` join model (needed only
  if a sighting gets its own fields — none do in this spec; keyboard mode in 004 belongs to the
  occasion).

## R2. Sorting by "Most seen"

- **Decision**: denormalized `sightingCount: Int` on `VocabEntry`, maintained by every store
  method that links or unlinks.
- **Rationale**: SwiftData `SortDescriptor` cannot sort on a relationship's count; sorting in
  memory would fetch every entry's relationships for each list load.
- **Alternatives considered**: in-memory sort (fine at hundreds of entries, degrades with
  thousands of occasions); a computed property (not sortable in a fetch).

## R3. Migrating 001 data

- **Decision**: freeze 001's models as `LegacySchemaV1`, define the new models as `SchemaV2`,
  and open V2 as a **new store file**. On launch, if the 001 store exists, import it into the new
  store in one save, verify entry and source counts, then delete the 001 files. Import rules:
  sources with the same `(sentence, capturedAt)` become one occasion (001's "Add all" saved one
  source per word with identical values); each entry keeps `createdAt` and readings; tiers map
  Now → 1, Later → 3, Rarely → 5 (FR-040); `sightingCount` = number of linked occasions.
- **Rationale**: the change is not lightweight (tier → familiarity mapping, one entity split into
  two with de-duplication). SwiftData's custom `MigrationStage` would need the old data carried
  between `willMigrate` and `didMigrate` and is hard to test; an explicit import between two
  containers is plain code, runs in `swift test` against a real V1 file, and leaves the V1 file
  untouched if anything throws.
- **Alternatives considered**: `SchemaMigrationPlan` with a custom stage (opaque failures,
  unit-testing needs on-disk fixtures anyway); keeping `tierRaw` as a dead column and migrating
  lightweight (leaves cruft and still needs the mapping somewhere).
- **Found in implementation**: (1) SwiftData maps entity names to classes per process, so a
  V2 class also named `VocabEntry` crashes the import (`NSUnknownKeyException` for
  `simplified`). The V2 class is `WordEntry`, with `public typealias VocabEntry` keeping the API
  name. (2) The import opens a temporary copy of the 001 files, never the originals: read-only
  opening fails without WAL files, and read-write could rewrite the owner's file. (3) Tests run
  against `Tests/LiteracyKitTests/Fixtures/legacy-v1`, a store written by 001's own code
  (commit f8b7115), including a crop held in external storage.
- **Safety**: the owner's real list is on the phone. The device checklist pulls a copy of the
  app container before the first install of this feature (quickstart D0).

## R4. Corrections after collection (merge / split)

- **Decision**: `VocabularyStore.correct(occasion:removing:adding:)` unlinks the old words from
  that occasion, links the new ones (creating entries as needed), updates counts, and deletes
  entries left with no sightings (FR-030), in one save. The capture view model keeps each
  passage's corrected token list in memory, so reopening the word sheet shows the correction.
- **Words the user creates by merging that have no dictionary entry** (typically names) are
  collected anyway: a merge is the user saying "this is a word". Automatic collection still
  skips words without an entry (spec edge case). 001 also allowed saving "no definition" words.
- **Alternatives considered**: re-segmenting on every sheet open (loses corrections); persisting
  token lists on the occasion (only needed while the transient passage exists — YAGNI).

## R5. When and where collection runs

- **Decision**: on the first `.ready` update from `CapturePipeline` (recognition done, before
  translation), the view model starts one task that segments every passage and encodes one crop
  per passage off the main actor (`Segmenter` and `Crop` are pure and `Sendable`), then calls
  `VocabularyStore.collect(_:)` on the main actor: one fetch of existing entries, inserts, one
  save. The task is not cancelled when the view closes, so a started collection completes (the
  screenshot is held in memory until then, never written).
- **Rationale**: keeps the translated view's appearance unchanged (SC-009) and starts as early as
  possible (SC-010); one save makes collection all-or-nothing (spec edge case). Occasion ids
  are the `Passage.id`s, which are unique per capture and stable across translation updates, and
  `Occasion.id` is unique, so a repeated `collect` for the same passages is a no-op.
- **Risk**: ~100 inserts on the main context while translations stream in could drop frames. It
  is measured in the timing line ("collect @…") and D5. Fallback: a `@ModelActor` writer on a
  background context, with the list refreshing on save.

## R6. Familiarity

- **Decision**: `Familiarity: Int` 1–5 (Unfamiliar, Recognize, Know, Confident, Fully familiar),
  stored as `familiarityRaw`, default 1. `PriorityTier`, `pushBack` and `bringForward` are
  removed. In the list, a menu on each row sets the level (2 taps, SC-012); the detail view uses
  a segmented picker.
- **Rationale**: an Int keeps it sortable and filterable in a fetch predicate. The learning phase
  can read it without knowing the labels.

## R8. Learning-language key (requested by spec 005)

- **Decision**: `VocabEntry` gains `languageRaw` (BCP-47, `"zh-Hans"` for all data here), its
  word field is renamed `simplified` → `text`, and uniqueness becomes compound,
  `#Unique<VocabEntry>([\.languageRaw, \.text])`. Store methods take
  `language: String = "zh-Hans"`; the 001 import sets `"zh-Hans"`.
- **Rationale**: spec 005 (language selection, developed in parallel) needs per-language entries.
  Folding the field into SchemaV2 means the owner's data is migrated once, not again for 005.
  A data-model field is the kind of hook constitution V allows; no language UI is built here.
- **Alternatives considered**: adding it in 005 with a second migration (a second import of the
  owner's data); keeping the name `simplified` (misleading once other languages exist, and free
  to rename now, before any SchemaV2 code exists).

## R9. Integration with 005 (2026-09-28)

- **Decision**: 005 merged first, so 003 integrated it. Learnability (`isLearnable`), search
  (`matches`), segmentation and the passage reading (`sentenceReading(of:words:)`, new) all go
  through `LearningLanguage`, so the store and collector make no Chinese-specific decisions.
  `Occasion.pinyin` is `reading`. Per the owner (005 FR-007a), each (learning, native) pair has its
  own list: `VocabEntry.nativeRaw`, unique on (language, native, text), with every store query
  filtered by both. A list's translations are all in its native language, so `Occasion` stores
  no translation language.
- **Rationale**: SchemaV2 had not been installed, so all of this cost no migration.

## R7. Deleting an entry

- **Decision**: `VocabularyStore.delete(_:)` removes the entry and then deletes any occasion left
  with no entries, so no orphaned crop remains on disk (constitution I). The detail view asks for
  confirmation first.
