---

> Formerly spec 003 (auto-collect), merged into 001 (2026-09-29). Requirement IDs below are 001's (see `collection-id-map.md`); "US1–US4" of the old spec are 001 US5–US8. Other text is kept as written.

description: "Task list for 003 Auto-collect Words, Sightings & Familiarity"
---

# Tasks: Auto-collect Words, Sightings & Familiarity

**Input**: Design documents from `/specs/003-auto-collect/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Required for all LiteracyKit code (constitution IV — test-first: write the failing
test, then implement). App/UI behaviour is verified by the device checklist in quickstart.md.

**Paths**: `Kit/` = `Packages/LiteracyKit/Sources/LiteracyKit/`, `KitTests/` =
`Packages/LiteracyKit/Tests/LiteracyKitTests/`. Run tests with `cd Packages/LiteracyKit && swift test`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on incomplete tasks)
- **[Story]**: US5–US8 from spec.md
- ⚑ = needs a physical iPhone

---

## Phase 1: Setup

- [X] T001 Remove the Sync Impact Report comment from `.specify/memory/constitution.md` (v2.0.0 approved 2026-09-28) and commit the constitution + specs 003/004 docs on branch `003-auto-collect`

## Phase 2: Foundational (blocks all stories)

- [X] T002 Create `Kit/Vocabulary/LegacySchemaV1.swift`: `enum LegacySchemaV1: VersionedSchema` (version 1.0.0) with nested `@Model` classes `VocabEntry` and `VocabSource`, copied field-for-field from today's `Kit/Vocabulary/VocabModels.swift` (including `@Attribute(.unique) simplified`, `tierRaw: Int`, `learningStatusRaw`, `sources` cascade relationship, `@Attribute(.externalStorage) cropJPEG: Data`, `originRaw`, `capturedAt`, `sentence`). Frozen: never edited again
- [X] T003 Rewrite `Kit/Vocabulary/VocabModels.swift` as `enum SchemaV2: VersionedSchema` (2.0.0) plus top-level typealiases `VocabEntry`/`Occasion`, per data-model.md: `VocabEntry` fields `languageRaw: String` ("zh-Hans"), `text: String`, `readings`, `createdAt`, `familiarityRaw: Int` ("1–5, default 1"), `learningStatusRaw`, `sightingCount: Int`, `occasions: [Occasion]` (many-to-many, inverse `Occasion.entries`), with `#Unique<VocabEntry>([\.languageRaw, \.text])`; `Occasion` fields `@Attribute(.unique) id: UUID`, `text`, `@Attribute(.externalStorage) cropJPEG: Data?`, `originRaw`, `capturedAt`, `entries: [VocabEntry]`. Add `public enum Familiarity: Int, CaseIterable, Codable, Sendable { case unfamiliar = 1, recognize, know, confident, fullyFamiliar }`. Remove `PriorityTier`, `VocabSource`, `NewSource`. Add `NewOccasion` and `CollectionSummary` per contracts/literacykit-api.md
- [X] T004 Update `Kit/Vocabulary/VocabularyStore.swift` factories to open `SchemaV2` with store name `Vocabulary` (`ModelConfiguration("Vocabulary", schema:, groupContainer:)` / `url:` / in-memory); remove `save`, `savedSet`, `pushBack`, `bringForward`; change `entry(for:)` to `entry(for text: String, language: String = "zh-Hans")`; keep `count()`
- [X] T005 Delete obsolete tests in `KitTests/VocabularyStoreTests.swift` and `KitTests/VocabularyQueryTests.swift` that use `save`/tiers, keeping a test that `inMemory()` opens and `count()` is 0; make `swift test` compile and pass
- [X] T006 Stub the app so it compiles against the new API (to be completed in later phases): `App/WordSheet/WordSheetModel.swift` (drop selection/save), `App/WordSheet/WordSheetView.swift` (drop checkboxes, Save/Add all), `App/Overlay/CaptureViewModel.swift` (drop `addAllOnScreen`), `App/Overlay/TranslatedScreenView.swift` (drop the "Add all on screen" menu + alert), `App/ToLearn/*.swift` (`entry.text`, remove tier UI/`TierBadge`); verify `xcodegen generate && xcodebuild -scheme Literacy -destination 'generic/platform=iOS' build`

**Checkpoint**: new schema compiles in package and app; tests pass.

---

## Phase 3: User Story 1 — Every word is collected automatically (P1) 🎯 MVP

**Goal**: translating a screen adds all its dictionary words with no tap.

**Independent Test**: quickstart D2–D6.

- [X] T007 [US5] Test + implement `VocabularyStore.collect(_ occasions: [NewOccasion], language: String = "zh-Hans") -> CollectionSummary` in `Kit/Vocabulary/VocabularyStore.swift` (tests in `KitTests/CollectTests.swift`): skip words with empty `readings` or not `Han.isAllHan`; new word → entry at familiarity 1, `learningStatus .new`, `createdAt` = occasion date, `sightingCount` 1; existing word → link + count +1, familiarity unchanged; word repeated within one occasion linked once; same word in two occasions → 2; occasion whose `id` is already stored is skipped entirely; occasions with no collectable words are not stored; summary counts distinct words and new entries; exactly one `context.save()`
- [X] T008 [P] [US5] Test + implement `Collector.occasions(for passages: [Passage], in image: CGImage, segmenter: Segmenter, at date: Date) throws -> [NewOccasion]` in `Kit/Vocabulary/Collector.swift` (tests in `KitTests/CollectorTests.swift`, using the `TextImage` support helper and a fake `DictionaryLookup`): one occasion per passage, `id` = `passage.id`, `text` = passage text, `cropJPEG` = `Crop.jpeg(from:box:)` of `passage.boundingBox`, origin `.screenshot`, words = `segmenter.words(in:)`; nonisolated and callable off the main actor
- [X] T009 [US5] Test + implement `sightingCounts(for texts: [String], language: String = "zh-Hans") -> [String: Int]` in `Kit/Vocabulary/VocabularyStore.swift` (words not stored are absent from the result)
- [X] T010 [US5] `App/Overlay/CaptureViewModel.swift`: on the first `.ready` update, start one unstructured `Task` (not cancelled with the view) that runs `Collector.occasions` via `Task.detached`, then `store.collect` on the main actor; publish `summary: CollectionSummary?`; add a `collect @…` entry to the timing line; keep `tokens: [UUID: [WordToken]]` per passage (filled from the collected occasions) for the word sheet
- [X] T011 [US5] `App/Overlay/TranslatedScreenView.swift`: show an unobtrusive capsule "N words · M new" when `summary` is set (hidden for 0 words); do not block taps
- [X] T012 [US5] `App/WordSheet/WordSheetModel.swift` + `WordSheetView.swift`: tokens from the view model's per-passage tokens (fallback `segmenter.words(in:)`); each row shows "new" when its count is 1, "seen N×" when > 1, "no definition" when not collected; no selection, Save or Add all (FR-028); keep swipe Merge/Split (wired in US6)
- [X] T013 [US5] Update empty-state copy in `App/ToLearn/ToLearnListView.swift` ("Press your Translate Screen shortcut on any Chinese text — its words are added here automatically.")

## Phase 3b: Import from 001 (with US5, before any device install)

- [X] T014 [US5] Test + implement `VocabularyStore.importLegacy(from url: URL) throws -> Int` in `Kit/Vocabulary/LegacyImport.swift` (tests in `KitTests/LegacyImportTests.swift` build a real `LegacySchemaV1` store file in a temp folder): `simplified` → `text`; `languageRaw` = "zh-Hans"; tier now/later/rarely → familiarity 1/3/5; sources with equal `(sentence, capturedAt)` → one `Occasion` (first row's crop, new UUID); links + `sightingCount`; one save; verify entry count equals V1 entry count and each entry's `sightingCount` equals its V1 source count, else throw and leave the new store without the imported data; the V1 file is never modified
- [X] T015 [US5] `App/AppServices.swift`: locate the 001 store (group: `default.store` in the group container's `Library/Application Support`; local: `Application Support/Literacy.store`); if present, `importLegacy`, and on success delete the V1 store files (`.store`, `-shm`, `-wal`, and the `.<name>_SUPPORT` external-storage folder); on failure keep them and log via `Diagnostics`

**Checkpoint**: MVP — screens fill the list by themselves; 001 data carried over.

---

## Phase 4: User Story 2 — Correct a wrong split (P2)

**Goal**: merge/split moves this passage's sightings.

**Independent Test**: quickstart D7.

- [X] T016 [US6] Test + implement `correct(occasion id: UUID, removing: [String], adding: [WordToken], language: String = "zh-Hans")` in `Kit/Vocabulary/VocabularyStore.swift` (tests in `KitTests/CorrectTests.swift`): unlink `removing` from the occasion (count −1), link `adding` (creating entries even with empty readings, research R4; count +1; no double link), delete entries left with `sightingCount == 0`, one save; unknown occasion id → no-op
- [X] T017 [US6] `App/WordSheet/WordSheetModel.swift`: merge/split update the tokens via `Segmenter`, call `store.correct` with the old and new words, write the new tokens back to the capture view model's per-passage tokens, refresh counts

## Phase 5: User Story 3 — Rate familiarity (P3)

**Goal**: set 1–5 familiarity; filter by it.

**Independent Test**: quickstart D8–D9 (filter part).

- [X] T018 [US7] Test + implement `setFamiliarity(_:for:)` and the `familiarity:` filter of `entries(language:familiarity:matching:sort:)` in `Kit/Vocabulary/VocabularyStore.swift` (tests in `KitTests/VocabularyQueryTests.swift`; keep existing search behaviour for characters, toneless pinyin, English)
- [X] T019 [US7] `App/ToLearn/ToLearnListView.swift`: familiarity filter (All + 1–5) replacing the tier picker; each row shows a `FamiliarityBadge` that is a `Menu` of the 5 levels (2 taps, SC-012); labels Unfamiliar / Recognize / Know / Confident / Fully familiar
- [X] T020 [US7] `App/ToLearn/EntryDetailView.swift`: segmented familiarity picker; remove push back / bring forward

## Phase 6: User Story 4 — How often words turn up (P4)

**Goal**: counts, "Most seen" sort, sightings list.

**Independent Test**: quickstart D4, D9 (sort part).

- [X] T021 [US8] Test + implement `sort: EntrySort` (`.newest` by `createdAt` desc, default; `.mostSeen` by `sightingCount` desc, then `createdAt` desc) in `entries(...)` in `Kit/Vocabulary/VocabularyStore.swift`
- [X] T022 [US8] `App/ToLearn/ToLearnListView.swift`: sort menu (Newest / Most seen) in the toolbar; sighting count in each row
- [X] T023 [US8] `App/ToLearn/EntryDetailView.swift`: "Seen \(count)×" section listing occasions newest first with crop (when present), text, origin, date

## Phase 7: Deletion (FR-039)

- [X] T024 Test + implement `delete(_ entry:)` in `Kit/Vocabulary/VocabularyStore.swift` (tests in `KitTests/DeleteTests.swift`): removes the entry, then deletes occasions left with no entries; occasions shared with other entries remain
- [X] T025 `App/ToLearn/EntryDetailView.swift`: destructive "Delete word" button with confirmation dialog, then pop back and reload the list

## Phase 7b: Examples with pinyin and English (amendment 2026-09-28)

- [X] T029 Test + implement `Pinyin.sentence(_ text: String, words: [WordToken]) -> String` in `Kit/Dictionary/Pinyin.swift` (tests in `KitTests/PinyinTests.swift`): first reading per word with spaces removed ("tiān qì" → "tiānqì"), words joined by single spaces, non-Han text between words kept as is (trimmed, e.g. "iPhone 很好" → "iPhone hěn hǎo"), a word without readings kept as its characters
- [X] T030 Add `pinyin: String?` and `translation: String?` to `SchemaV2.Occasion` and `pinyin` to `NewOccasion` in `Kit/Vocabulary/VocabModels.swift` (in place, SchemaV2 never shipped); `collect` stores `pinyin`; `Collector.occasions` fills it with `Pinyin.sentence(passage.text, words:)` (tests in `KitTests/CollectorTests.swift`, `KitTests/VocabularyStoreTests.swift`)
- [X] T031 Test + implement `setTranslations(_ translations: [UUID: String])` (unknown ids ignored, one save) and `correct(..., pinyin:)` rewriting the occasion's pinyin in `Kit/Vocabulary/VocabularyStore.swift`
- [X] T032 [US5] `App/Overlay/CaptureViewModel.swift`: record translated passages with `setTranslations` right after collection and in `load()`'s `defer` (runs when translation finishes or the view closes)
- [X] T033 [US6] `App/WordSheet/WordSheetModel.swift`: pass `Pinyin.sentence(passage.text, words: corrected)` to `correct`
- [X] T034 [US8] `App/ToLearn/EntryDetailView.swift`: each example shows passage, pinyin (`occasion.pinyin` or derived with `Pinyin.sentence(text, words: segmenter.words(in: text))`), English when present, crop, origin, date

## Phase 8: Polish

- [X] T026 [P] Mark superseded parts of `specs/001-screenshot-translate-and-capture/spec.md` (then FR-010–FR-013b, FR-016/016a/018 tiers, SC-003) with "Superseded by 003-auto-collect"
- [X] T027 Run `swift test` and `xcodebuild` for generic iOS; both pass
- [ ] T028 ⚑ Run quickstart D0 (back up the phone's store) **before** installing, then D1–D12 on the iPhone; record results in quickstart.md

---

## Dependencies

- Phase 2 blocks everything. T002 → T003 → T004 → T005 → T006.
- US5: T007 → T009 → T010 → T011/T012; T008 parallel with T007. T014 needs T002 + T007's linking code; T015 needs T014.
- US6 needs US5 (occasions exist). US7, US8 and Deletion need only Phase 2 in the kit, but
  their UI tasks touch the same `ToLearn` files: do T019 → T022 and T020 → T023 → T025 in order.
- T028 last; D0 before the first device install of anything from this branch.

## Parallel examples

- T007 (store) with T008 (Collector): different files.
- T018, T021, T024 are kit tests in different test files but the same store file: implement
  sequentially, write tests in parallel.

## Implementation strategy

MVP = Phases 1–3b (auto-collect + import): the owner's goal of accumulating the list is met.
Then US6 (keeps the list accurate), US7, US8, Deletion. Device checklist at the end.
