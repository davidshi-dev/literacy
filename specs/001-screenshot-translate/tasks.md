---
description: "Task list for 001 Screenshot Translate & Save to To Learn"
---

# Tasks: Screenshot Translate & Save to "To Learn"

**Input**: Design documents from `/specs/001-screenshot-translate/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Required for all LiteracyKit code (constitution IV — test-first). App/UI behaviour is
verified by the device checklist in quickstart.md.

**Organization**: grouped by user story. Bundle ID `com.davidshi.literacy`, App Group
`group.com.davidshi.literacy`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on incomplete tasks)
- **[Story]**: US1–US4 from spec.md
- ⚑ = needs the paid developer account and/or a physical iPhone

---

## Phase 1: Setup

- [x] T001 Create repo layout (`App/`, `Packages/LiteracyKit/`, `tools/`, `docs/`) and `.gitignore` (ignore `*.xcodeproj`, `.build/`, `Packages/LiteracyKit/Tests/Fixtures/reference/`)
- [x] T002 Create `Packages/LiteracyKit/Package.swift` (Swift 6, platforms iOS 26 / macOS 26, resource `Resources/cedict.sqlite`, test target) with a placeholder source so `swift test` runs
- [x] T003 [P] Write `tools/build_dict.py`: download CC-CEDICT, parse, convert numbered pinyin to tone marks, compute `pinyin_plain`, write `entries` + `meta` tables per data-model.md to `Packages/LiteracyKit/Sources/LiteracyKit/Resources/cedict.sqlite`
- [x] T004 Run `tools/build_dict.py --download`, commit `cedict.sqlite`, record CEDICT release in `meta`
- [x] T005 [P] Write `docs/LICENSES.md` (CC-CEDICT CC BY-SA 4.0, attribution text, share-alike note)
- [x] T006 Write `project.yml` (XcodeGen): `Literacy` iOS app target, iOS 26, bundle ID `com.davidshi.literacy`, depends on LiteracyKit, App Group entitlement `group.com.davidshi.literacy`; `App/LiteracyApp.swift` stub; verify `xcodegen generate` + `xcodebuild build` for generic iOS

## Phase 2: Foundational

- [ ] T007 ⚑ Device spike: the real `TranslateScreenshotIntent` is already built, so the spike is just installing it; build Shortcut Take Screenshot → intent on Action button; confirm it captures the underlying app and arrives in < 1 s. Record result in `research.md` R1
- [x] T008 [P] Test + implement `Pinyin.plain` (search form; tone marks are produced by the build script, e.g. "Tiān qì" → "tianqi") in `Packages/LiteracyKit/Sources/LiteracyKit/Dictionary/Pinyin.swift`
- [x] T009 Test + implement `Reading`, `DictionaryLookup`, `CEDICTDictionary.bundled()` (SQLite3, read-only, multiple readings per simplified, `[]` when absent) in `Dictionary/`

**Checkpoint**: package builds and tests run on the Mac; spike confirms the trigger path.

---

## Phase 3: User Story 1 — Read any screen in English (P1) 🎯 MVP

**Goal**: press trigger → screenshot shown with English over each Chinese passage, toggle to original.

**Independent Test**: quickstart D1–D4.

- [x] T010 [P] [US1] Test + implement `Geometry.topLeft(fromVision:)` and normalized→view rect mapping in `Recognition/Geometry.swift`
- [x] T011 [US1] Test + implement `Passage` and `VisionTextRecognizer` (`.accurate`, `[zh-Hans, en-US]`, keep lines with ≥ 1 Han character, top-to-bottom) in `Recognition/`; fixtures: rendered-Chinese PNGs generated in tests
- [x] T012 [P] [US1] Test + implement `PassageTranslating`, `TranslationAvailability`, a `FakeTranslator` for tests, and `AppleTranslator` (`TranslationSession(installedSource:target:)`, one batch) in `Translation/`; real-translation test skipped unless the pack is installed
- [x] T013 [US1] Implement `CaptureRouter` (in-memory current capture; new capture replaces old; release on close) in `App/Capture/CaptureRouter.swift`
- [x] T014 [US1] Implement `TranslateScreenshotIntent` (`IntentFile` image, `supportedModes = .foreground`, undecodable → error state) and `LiteracyShortcuts` per contracts/app-intent.md in `App/Capture/`
- [x] T015 [US1] Implement `CaptureViewModel` (recognize → availability → translate; states: loading, noChinese, ready(passages, translated: Bool), error) in `App/Overlay/CaptureViewModel.swift`
- [x] T016 [US1] Implement `TranslatedScreenView` (image, overlay per passage with shrink-then-truncate English, toggle button + press-and-hold original, "No Chinese text found", pack-missing banner, close discards capture) in `App/Overlay/TranslatedScreenView.swift`
- [x] T017 [US1] Wire app root: capture present → translated view, else placeholder list, in `App/LiteracyApp.swift`
- [ ] T018 ⚑ [US1] Run quickstart D1–D4 on iPhone

**Checkpoint**: MVP — read any screen in English.

---

## Phase 4: User Story 2 — Save individual words (P2)

**Goal**: tap passage → word breakdown → save selected words with sentence and crop.

**Independent Test**: quickstart D5–D7.

- [x] T019 [P] [US2] Test + implement `WordToken` and `Segmenter.words(in:)` (NLTokenizer word unit, `.simplifiedChinese`, drop tokens with no Han characters, re-split unknown multi-char tokens by greedy longest dictionary match, else single characters) in `Segmentation/Segmenter.swift`
- [x] T020 [US2] Test + implement `Segmenter.merge(_:at:)` (index & index+1) and `split(_:at:)` (into characters) with refreshed readings
- [x] T021 [P] [US2] Test + implement `Crop.jpeg(from:box:)` (8 pt padding, clamp to image, "≤ 600 px long side", JPEG q 0.7) in `Imaging/Crop.swift`
- [x] T022 [US2] Test + implement SwiftData models `VocabEntry` (`simplified` unique, "Han characters only"; `readings`; `createdAt`; `tier` default `.now`; `learningStatus` `.new`; `sources` cascade, "≥ 1") and `VocabSource` (`sentence`, `cropJPEG` external storage, `origin`, `capturedAt`) plus `PriorityTier`, `LearningStatus`, `CaptureOrigin` in `Vocabulary/`
- [x] T023 [US2] Test + implement `VocabularyStore` `shared(appGroupID:)`, `inMemory()`, `save(_:source:)` (insert or append source; tier unchanged on re-save; one transaction), `savedSet(among:)` in `Vocabulary/VocabularyStore.swift`
- [x] T024 [US2] Implement `WordSheetModel` (tokens, saved marks, selection, merge/split, save selected with crop from current capture) in `App/WordSheet/WordSheetModel.swift`
- [x] T025 [US2] Implement `WordSheetView` (passage + translation, rows: characters, pinyin, first definition or "no definition", "✓ saved", select toggles, merge/split controls, Save selected) and present it on passage tap in `App/WordSheet/WordSheetView.swift`
- [ ] T026 ⚑ [US2] Run quickstart D5–D7 on iPhone

---

## Phase 5: User Story 3 — Review and reprioritize (P3)

**Goal**: list, search, tier filter, push back / bring forward, entry detail. No deletion.

**Independent Test**: quickstart D8–D9.

- [x] T027 [US3] Test + implement `VocabularyStore.entries(tier:matching:)` (newest first; match simplified substring, toneless pinyin, case-insensitive definitions), `pushBack` ("now→later→rarely→rarely"), `bringForward` (→ now)
- [x] T028 [US3] Implement `ToLearnListView` (count, search, tier filter, tier badge, swipe Push back / Bring forward, no delete) in `App/ToLearn/ToLearnListView.swift`
- [x] T029 [P] [US3] Implement `EntryDetailView` (all readings; sources with crop, sentence, date; push back / bring forward) in `App/ToLearn/EntryDetailView.swift`
- [x] T030 [US3] Make the list the root when no capture is present in `App/LiteracyApp.swift`
- [ ] T031 ⚑ [US3] Run quickstart D8–D9 on iPhone

---

## Phase 6: User Story 4 — First-run setup (P4)

**Goal**: guided Shortcut + trigger + language pack setup; attribution.

**Independent Test**: fresh install walkthrough, then trigger from another app.

- [x] T032 [US4] Implement `SetupView` (steps with completion state; Shortcut instructions + open Shortcuts; Action button / Back Tap instructions; language pack via `.translationTask` download prompt), shown on first launch and from settings, in `App/Setup/SetupView.swift`
- [x] T033 [P] [US4] Implement `AboutView` with CC-CEDICT attribution (FR-020) in `App/Setup/AboutView.swift`
- [ ] T034 ⚑ [US4] Fresh-install walkthrough on iPhone

---

## Phase 7: Polish & Cross-Cutting

- [x] T035 Add `ReferenceSetTests` (skipped when `Tests/Fixtures/reference/` is empty) reporting recognition coverage (≥ 90%) and split accuracy (≥ 85%)
- [ ] T036 ⚑ Collect 20 reference screenshots with owner; run T035; tune (paragraph grouping per R2, `.lowLatency` per R3) if targets missed
- [ ] T037 ⚑ Run full device checklist D1–D12 including D12 container inspection (SC-005) and timing (SC-001)
- [ ] T038 Update `research.md` with measured results; close out spec status

---

## Phase 8: Amendments (2026-09-28)

- [x] T039 [US2] Store skips words already saved and returns the number added (FR-012) in `Vocabulary/VocabularyStore.swift`
- [x] T040 [US2] Word sheet: saved rows locked; "Add all" when nothing is selected (FR-013a)
- [x] T041 [US2] Translated view: "Add all on screen" with added-count alert (FR-013b)
- [x] T042 Latency: availability check runs concurrently with recognition in `CapturePipeline`
- [x] T043 Latency: warm-up at launch + streaming translations (first English 1.1–1.5 s; see research.md)
- [x] T044 First launch: setup sheet attached to root so an arriving capture can replace the list (UI test passes 3/3 on fresh installs)

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → US1 → US2 → US3 → US4 → Polish.
- US2 depends on US1 (passages and capture). US3 depends on US2's store. US4 depends on US1.
- T007 (spike) gates T013–T018 only; LiteracyKit tasks (T008–T012, T019–T023, T027) can proceed
  without the developer account.

## Parallel Opportunities

- T003 ∥ T005; T008 ∥ T010 ∥ T012; T019 ∥ T021; T029 ∥ T028 after T027; T033 ∥ T032.

## Implementation Strategy

1. MVP = Phases 1–3 (read any screen in English) on the owner's phone.
2. Add US2 (saving) — the first point where the To Learn dictionary grows.
3. US3, US4, then polish against the reference set.
4. While the developer account is pending: complete all non-⚑ LiteracyKit tasks.
