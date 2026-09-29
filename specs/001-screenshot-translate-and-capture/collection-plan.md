# Implementation Plan: Auto-collect Words, Sightings & Familiarity

> Formerly spec 003 (auto-collect), merged into 001 (2026-09-29). Requirement IDs below are 001's (see `collection-id-map.md`); "US1–US4" of the old spec are 001 US5–US8. Other text is kept as written.

**Branch**: `003-auto-collect` (merged) | **Date**: 2026-09-28 | **Spec**: [spec.md](spec.md) FR-021–FR-040

**Input**: Feature specification from `/specs/003-auto-collect/spec.md`

## Summary

When a screenshot's passages are recognized, literacy segments each passage and crops its area
off the main actor, then records every dictionary word in one store save: new words become
entries at familiarity 1, known words gain a sighting. A sighting is a link between an entry and
an `Occasion` (one passage: text, crop, origin, date) shared by all the passage's words, so a
line's crop is stored once. The word sheet loses selection and saving; merge/split now moves
this passage's sightings. Tiers give way to a 1–5 familiarity the user sets by hand; the list
gains sighting counts, a "Most seen" sort and entry deletion. 001's store is imported into a new
`SchemaV2` store file on first launch. All store logic lives in LiteracyKit, test-first.

## Technical Context

**Language/Version**: Swift 6 (Xcode 27), strict concurrency

**Primary Dependencies**: unchanged from 001 (Apple frameworks only); no new dependencies

**Storage**: SwiftData `SchemaV2` in a new `Vocabulary.store` (App Group, or app container under
Personal Team signing); 001 store imported then deleted (research R3)

**Testing**: Swift Testing in LiteracyKit (`swift test`, macOS host); device checklist
D0–D12 in quickstart.md

**Target Platform**: iOS 26+ (iPhone); LiteracyKit also on macOS 26 for tests

**Project Type**: mobile app + local Swift package

**Performance Goals**: translated view no slower than 001 (SC-009); collection done ≤ 2 s after
the view appears for ≤ 20 passages (SC-010)

**Constraints**: offline; full screenshot never persisted; one save per collection
(all-or-nothing); import must never lose 001 data

**Scale/Scope**: single user; thousands of entries, tens of thousands of occasions over time;
~5 screens touched

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution **v2.0.0** (amended for this feature; owner approval pending).

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ (v2.0.0) | Words collected automatically with passage text and a crop per occasion (as amended); screenshot stays in memory; entry deletion removes orphaned crops (R7); nothing networked |
| II. iOS native, Apple first | ✅ | SwiftData, no new dependencies |
| III. Shared core | ✅ | Collector, collect/correct/familiarity/delete/import in LiteracyKit; `Occasion` serves the keyboard (004) unchanged |
| IV. Test-first core | ✅ | Every store method and the import written test-first; device checklist D0–D12 |
| V. One channel at a time | ✅ | Screenshot channel only; hooks are data-model fields only: optional `cropJPEG` (004) and `languageRaw` (005, R8) |
| Licensing | ✅ | No new data or dependencies |

Gate: passes **only with v2.0.0**. Under v1.1.0, principle I ("only what the user explicitly
saves") fails; the amendment must be approved before implementation.

Post-design re-check: ✅ no further violations; Complexity Tracking not needed.

## Project Structure

### Documentation (this feature)

```text
specs/003-auto-collect/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/literacykit-api.md
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
Packages/LiteracyKit/Sources/LiteracyKit/
├── Vocabulary/
│   ├── VocabModels.swift        # SchemaV2: VocabEntry, Occasion, Familiarity (tiers removed)
│   ├── LegacySchemaV1.swift     # new: frozen 001 models, import only
│   ├── VocabularyStore.swift    # collect, correct, setFamiliarity, delete, entries(sort:), sightingCounts
│   ├── LegacyImport.swift       # new: importLegacy(from:)
│   └── Collector.swift          # new: passages + image → [NewOccasion]
Packages/LiteracyKit/Tests/LiteracyKitTests/
├── VocabularyStoreTests.swift   # rewritten for collect / correct / delete
├── VocabularyQueryTests.swift   # familiarity filter, Most seen sort
├── CollectorTests.swift         # new
└── LegacyImportTests.swift      # new
App/
├── AppServices.swift            # opens Vocabulary.store; runs the import once
├── Overlay/CaptureViewModel.swift   # collects on first .ready; keeps corrected tokens; summary
├── Overlay/TranslatedScreenView.swift  # summary chip; "Add all on screen" removed
├── WordSheet/WordSheetModel.swift / WordSheetView.swift  # no selection; status; correct()
└── ToLearn/ToLearnListView.swift / EntryDetailView.swift # familiarity, sort, counts, delete
```

**Structure Decision**: same two-part layout as 001 (app target + LiteracyKit); no new targets.

## Build Order (feeds /speckit-tasks)

1. **Foundation (blocks all)**: SchemaV2 models + `Familiarity`, tiers removed, `languageRaw` +
   `simplified` → `text` with compound unique (R8); store factories on
   `Vocabulary.store`; frozen `LegacySchemaV1`. Existing tests updated to compile.
2. **US5 (P1)**: `collect` (new / existing / repeat in one passage / multi-passage / no readings
   skipped / occasion id idempotent) → `Collector` → `sightingCounts` → capture view model
   collects on first `.ready` + timing lap → summary chip → word sheet without selection.
3. **Import (with US5, before any device install)**: `importLegacy` (dedupe by sentence + date,
   tier mapping, language `"zh-Hans"`, count verification, V1 untouched on failure) → AppServices runs it once and
   deletes V1 files on success.
4. **US6 (P2)**: `correct` (merge, split, orphan entry deletion, counts) → word sheet uses it;
   view model keeps corrected tokens per passage.
5. **US7 (P3)**: `setFamiliarity`, familiarity filter → row menu, detail picker, filter UI.
6. **US8 (P4)**: `entries(sort: .mostSeen)` → sort picker, counts in rows, sightings in detail.
7. **Deletion**: `delete` with orphan-occasion cleanup → detail button + confirmation.
8. **Polish**: device checklist D0–D12 (D0 before the first install), update 001 docs that
   describe selection/tiers as superseded.

## Risks

| Risk | Mitigation |
|---|---|
| Import loses or garbles the owner's 001 words | Tested against a real V1 file; count verification before deleting V1; D0 backup before install |
| Main-actor inserts stutter the view while translations stream | Crops and segmentation off-main; measure (D5); fall back to a `@ModelActor` writer (R5) |
| SwiftData many-to-many quirks (inverse, cascade) | Explicit tests for link/unlink/delete; orphan cleanup in code, not delete rules |
| Collected list fills with junk from bad segmentation | Merge/split correction (US6) and deletion; measure via 001's SC-011 reference set |
| Storage growth beyond estimate | Shared crop per occasion (R1); check at D12 |

## Complexity Tracking

Not needed — no violations under constitution v2.0.0.
