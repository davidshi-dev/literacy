# Tasks: Recognition Quality — Picture Filter, Word Reports, Backtest & Re-read

**Input**: plan.md, research.md, data-model.md, contracts/literacykit-api.md, quickstart.md

Kit tasks are test-first (constitution IV): write the failing test, see it fail, implement. Paths
below are relative to `Packages/LiteracyKit/` (`Sources/LiteracyKit/…`, `Tests/LiteracyKitTests/…`)
unless they start with `App/`.

## Phase 1: Foundational — passage fields and the filter (blocks all stories)

- [x] T001 Add to `Passage` in `Sources/LiteracyKit/Recognition/Passage.swift`: `confidence: Float`
  (default 1), `relativeHeight: Double` (default 1), `rejection: PassageRejection?` (default nil;
  "nil = kept"), `isKept`; and `public enum PassageRejection: String, Codable, Sendable { case
  lowConfidence, pictureLike }`. Existing call sites keep compiling. `swift build` passes.
- [x] T002 Add `minimumRecognitionConfidence: Float` to `LearningLanguage` in
  `Sources/LiteracyKit/Languages/LearningLanguage.swift`; `SimplifiedChinese` returns 0.3 (R1); the
  test stand-in language(s) in `Tests/LiteracyKitTests/Support/` return 0.3.
- [x] T003 Write failing `Tests/LiteracyKitTests/PictureFilterTests.swift` on synthetic passages and
  line boxes (no Vision):
  - sets `relativeHeight` = box height ÷ median height of `lines` on every passage;
  - confidence below `minimumConfidence` → `.lowConfidence` (FR-002);
  - ≤ 2 characters (whitespace ignored), ≥ 2.5× median, no line of 0.5–2× its height within one of
    its own heights above/below/beside, confidence < 1.0 → `.pictureLike` (FR-003, R2);
  - same big glyph with confidence 1.0 → kept (edge case: real heading);
  - big 2-char passage next to another big line → kept (not isolated);
  - 3-character big passage → kept; small 1-character passage → kept;
  - order of passages unchanged.
- [x] T004 Implement `PictureFilter` (`init(minimumConfidence:)`,
  `apply(to:lines:) -> [Passage]`, pure) in `Sources/LiteracyKit/Recognition/PictureFilter.swift`
  until T003 passes.

**Checkpoint**: `swift test` green; the rule exists and is tested, nothing uses it yet.

---

## Phase 2: User Story 1 — pictures are not treated as text (P1) 🎯 MVP

**Goal**: logo glyphs show as faint tappable outlines, never translated or collected, in the
overlay and hidden-with-a-count on the card.

**Independent Test**: capture the `cad80bb9` home screen; no translation over the Taobao,
Translate or Facebook icons; nothing collected from them; tapping an outline translates and
collects it (spec US1 1–3).

- [x] T005 [US1] Failing test in `Tests/LiteracyKitTests/VisionTextRecognizerTests.swift`: render a
  synthetic screen (normal Chinese lines at ~48 pt plus a ~240 pt white 淘 on an orange square,
  like research R2) — extend `TextImage.render` in `Tests/LiteracyKitTests/Support/` with per-line
  font size and optional background only as far as needed; expect the logo passage `.pictureLike`
  and the normal lines kept with `confidence` set.
- [x] T006 [US1] `VisionTextRecognizer.passages(in:)` in
  `Sources/LiteracyKit/Recognition/VisionTextRecognizer.swift`: record `observation.confidence`,
  collect every observation's box (learnable or not), run `PictureFilter(minimumConfidence:
  language.minimumRecognitionConfidence)` over the learnable passages; return kept and rejected in
  screen order. T005 and existing recognizer tests pass.
- [x] T007 [US1] Failing tests in `Tests/LiteracyKitTests/CapturePipelineTests.swift` (fake
  recognizer returning kept + rejected passages): `.ready` carries all passages; the translator is
  asked only for kept ones; translate step `total` = kept count; all rejected → `.ready`, translate
  `skipped`; none at all → `.noLearnableText`; `retranslate` sends only kept passages.
- [x] T008 [US1] Implement T007 in `Sources/LiteracyKit/Recognition/CapturePipeline.swift`
  (`recognize.done` stays kept + rejected — data-model "State rules").
- [x] T009 [US1] Failing tests in `Tests/LiteracyKitTests/CaptureSessionTests.swift`: collection
  gets only kept passages; `hiddenCount` = rejected not yet accepted; `accept(id)` clears the
  rejection, translates that passage (merged by id into `state`, other translations untouched),
  collects its words with `summary` counts adding up, decrements `hiddenCount`; `accept` on a kept
  or unknown id does nothing; accepting while translations are still streaming keeps the passage
  kept and translated after later updates (the session re-applies accepted ids to every update);
  accepting with the pack missing still collects its words, leaves it untranslated and sets
  availability `.downloadable`.
- [x] T010 [US1] Implement T009 in `Sources/LiteracyKit/Capture/CaptureSession.swift` (reuse
  `collect` and `pipeline.retranslate`; no copy of either). Add `CollectionSummary` addition in
  `Sources/LiteracyKit/Vocabulary/VocabModels.swift` only if needed.
- [x] T011 [US1] Overlay in `App/Overlay/TranslatedScreenView.swift`: a rejected passage draws as a
  faint outline (no fill, no translation); tapping it calls `session.accept(id)` instead of opening
  the word sheet; after acceptance it behaves like any passage. When every passage is rejected,
  show a note that nothing was translated (spec edge case).
- [x] T012 [US1] Card in `App/Capture/TranslateScreenshotCardIntent.swift`: rows and paging use kept
  passages only; when `hiddenCount > 0` add one line "N hidden as pictures — Open to see them"
  (FR-008). When every passage is rejected, the card shows only that line. Open is unchanged (it
  already shows the overlay).
- [x] T013 [US1] `xcodegen generate` and the device build command from CLAUDE.md succeed.

**Checkpoint**: US1 works end to end with the starting thresholds.

---

## Phase 3: User Story 2 — tune the filter from real captures (P2)

**Goal**: debug labels on outlines; per-passage numbers in pulled telemetry (FR-006, FR-007).

**Independent Test**: debug mode on, capture `cad80bb9`; outlines show reason and confidence; the
pulled event lists every passage's numbers with no text.

- [x] T014 [P] [US2] Failing tests in `Tests/LiteracyKitTests/TelemetryStoreTests.swift`:
  `PassageRecord` (`confidence`, `relativeHeight` rounded to 2 decimals, `characters` whitespace
  excluded, `kept`, `reason` = rejection raw value or nil, `accepted: Bool?`) round-trips; an event
  JSON **without** `passages` still decodes; `PassageRecord` has no text field and its initializer
  takes a `Passage` but stores no string from it (007 FR-005).
- [x] T015 [US2] Implement `PassageRecord` and `TelemetryEvent.passages: [PassageRecord]?` in
  `Sources/LiteracyKit/Telemetry/TelemetryEvent.swift`; `TelemetrySnapshotEntry` summary adds
  `· N rejected` when N > 0 (test in the same file's existing snapshot tests).
- [x] T016 [US2] Failing test in `Tests/LiteracyKitTests/CaptureSessionTests.swift`: after
  recognition the session's telemetry event has one record per passage; `accept` sets that record's
  `accepted` to true. Implement via a `CaptureTelemetry` method in
  `Sources/LiteracyKit/Telemetry/CaptureTelemetry.swift` called from `CaptureSession`.
- [x] T017 [US2] Debug label in `App/Overlay/TranslatedScreenView.swift`: with debug mode on, a
  rejected outline shows e.g. `picture ×4.5 · 0.5` / `low confidence · 0.3` (FR-006).

**Checkpoint**: `swift test` green; device build succeeds.

---

## Phase 4: Reference set, device checks, tuning

- [x] T018 Extend `Tests/LiteracyKitTests/ReferenceSetTests.swift`: optional `pictures: [String]`
  per case; coverage counts kept passages only (SC-002 ≥ 90%); new test: every `pictures` text is
  rejected (SC-001) and ≤ 1 expected passage rejected per screenshot (SC-002). Skipped when no
  fixtures, as today.
- [ ] T019 **Owner**: add ordinary system screenshots (home screen with Taobao/Translate/Facebook
  icons; 5+ Chinese app screens) and `expected.json` to the gitignored
  `Tests/LiteracyKitTests/Fixtures/reference/` (R3). Never commit them. Run `swift test`; record
  results here.
- [ ] T020 Device checklist D1–D8 in quickstart.md on the iPhone; record each result in
  quickstart.md. Never mark one passed without running it.
- [ ] T021 D9: after a few days, pull telemetry, set `minimumRecognitionConfidence` and the FR-003
  numbers from the data, re-run T018/T019, and record the final thresholds in spec.md FR-005 (spec
  first, then code). Update spec Status to Implemented; update `docs/backlog.md` `cad80bb9`.

---

## Phase 5: User Story 3 — report a wrong word while reviewing (P1)

**Goal**: a word report from the word sheet or a To Learn sighting fixes To Learn at once and is
saved as a report of kind "word" (FR-009–FR-018).

**Independent Test**: In To Learn, report a word from a logo as not text; its sighting is gone and
Reports lists a word report with the crop (spec US3).

- [x] T022 [US3] Failing tests in `Tests/LiteracyKitTests/FeedbackStoreTests.swift`: a report of
  kind `.word` with a `WordReport` (fields per data-model.md) round-trips with its attachment; a
  report JSON without `word` still decodes.
- [x] T023 [US3] Implement `WordReport` in `Sources/LiteracyKit/Feedback/WordReport.swift` and
  `FeedbackReport.Kind.word` + `word: WordReport?` in `Sources/LiteracyKit/Feedback/FeedbackStore.swift`.
- [x] T024 [US3] Failing tests in `Tests/LiteracyKitTests/VocabularyStoreTests.swift`:
  `removeOccasion` unlinks the occasion from every entry, removes entries left with no sightings,
  keeps entries with other sightings, deletes the occasion; `replaceText` sets text and reading and
  moves sightings from old to new words, removing emptied entries; unknown id is a no-op.
- [x] T025 [US3] Implement both in `Sources/LiteracyKit/Vocabulary/VocabularyStore.swift` (reuse the
  link/unlink/orphan logic of `correct`; no copy).
- [x] T026 [US3] Failing tests in `Tests/LiteracyKitTests/WordReporterTests.swift` (in-memory store,
  temp `FeedbackStore`): not text → sighting removed + report saved with image; misread → text
  replaced + report; misread with no learnable text → saved as not text; split → sightings follow
  `correctedSplit`; a split that doesn't join to the same characters throws and changes nothing;
  meaning → store unchanged + report; `occasion: nil` (keyboard) allows only meaning.
- [x] T027 [US3] Implement `WordReporter` in `Sources/LiteracyKit/Feedback/WordReporter.swift`; a
  JPEG crop is stored as PNG (helper in `Sources/LiteracyKit/Imaging/Crop.swift`, with a test in
  `CropTests.swift`).
- [x] T028 [US3] `App/WordSheet/WordReportView.swift`: kind picker (keyboard sightings: meaning
  only), corrected characters prefilled with the passage text (misread), corrected split prefilled
  with the words separated by spaces (split), note, image preview with a remove toggle on by
  default; Save calls `WordReporter.file`. "Not text" saves in ≤ 3 taps from the word (SC-005).
- [x] T029 [US3] Word sheet entry point in `App/WordSheet/WordSheetView.swift` /
  `WordSheetModel.swift`: Report word on each word; attaches the capture's original image as PNG and
  the passage's `PassageRecord` from `capture.telemetry.event.passages`; after saving, refresh the
  sheet's tokens and counts (not text → empty; misread/split → new words).
- [x] T030 [US3] To Learn entry point in `App/ToLearn/EntryDetailView.swift`: Report on each
  sighting, attaching its crop; the list reflects the fix without relaunching (SC-006).
- [x] T031 [US3] `App/Feedback/ReportsListView.swift` shows kind "word" (and the word) where it
  shows bug/feature.
- [x] T032 [US3] `tools/backlog.py` skips reports whose kind is "word" (R8); check by running it on
  a folder holding one word report and one bug report.
- [x] T033 [US3] `App/Feedback/ReportButton.swift` attaches the capture's content and lists it
  (006-error-and-feature-reports FR-005).
- [x] T034 [US3] `xcodegen generate` and the device build succeed.

**Checkpoint**: `swift test` green; word reports fix To Learn and appear in Reports.

---

## Phase 6: User Story 4 — backtest against every past mistake (P1)

**Goal**: replay every pulled word report and fail on a regression (FR-019–FR-022).

**Independent Test**: synthetic cases pass/fail as R7 says; flipping a passed case to failing
fails the run (spec US4).

- [x] T035 [US4] Failing tests in `Tests/LiteracyKitTests/BacktestTests.swift` on synthetic cases
  written to a temp folder (images from `TextImage.render`): not text with a rendered logo → pass;
  misread whose corrected text is rendered → pass, whose captured text is rendered instead → fail;
  split → pass/fail against the segmenter; not text with only a crop → `cropOnly`; meaning →
  `open`; a case marked `pass` in the results file that now fails → regression.
- [x] T036 [US4] Implement `Backtest` (`cases(in:)`, `run(_:)`, results file read/write, R7 rules)
  in `Tests/LiteracyKitTests/Support/Backtest.swift` until T035 passes.
- [x] T037 [US4] `BacktestTests.runsEveryPulledReport`: enabled only when `backlog/inbox/` (found
  from `#filePath`) holds word reports; prints results grouped by kind, writes
  `backlog/inbox/backtest-results.json`, and fails on any regression (FR-021). Time it on the pulled
  set and note it against SC-008.

**Checkpoint**: `swift test` green; the run skips cleanly with no pulled reports.

---

## Phase 7: Word report device checks

- [ ] T038 Device checklist D10–D17 in quickstart.md; record each result there. Never mark one
  passed without running it.

---

## Phase 8: User Story 5 — re-read uncertain text (P1)

- [x] T039 [US5] Failing tests in `Tests/LiteracyKitTests/PassageRereadTests.swift`: the re-read
  wins only with learnable text and confidence ≥ the first (FR-025); box, size and order never
  change (FR-024); rejected and fully confident passages are not re-read (FR-023); reads run
  concurrently and one failing read keeps the first text.
- [x] T040 [US5] `Sources/LiteracyKit/Recognition/PassageReread.swift` (rule + apply) and
  `TextRecognizing.reread(_:in:)` with a default that returns the passages unchanged, until T039
  passes.
- [x] T041 [US5] Extract the padded region from `Crop.jpeg` into a shared helper; test-first in
  `CropTests`. `VisionTextRecognizer.reread` crops each box with the margin and reads it; test on a
  rendered synthetic screen in `VisionTextRecognizerTests`.
- [x] T042 [US5] Failing pipeline tests with a fake recognizer: a `reread` step with `done` =
  changed and `total` = attempted, and translation and collection use the final text (FR-026,
  FR-027). Add `TelemetryStep.Name.reread`; run the step in `CapturePipeline` after recognize.
- [x] T043 [US5] `Support/Backtest.swift` calls `reread` after `passages`; a `BacktestTests` case
  proves a replay uses it (FR-020).
- [x] T044 [US5] Run `swift test --filter Backtest` with and without the re-read on pulled
  reports; record regressions (SC-011) and misreads gained (SC-012) in research.md R10.
- [ ] T045 [US5] Device checks D18–D19 in quickstart.md; record each result there. Tune the margin
  from the checks and record it in spec.md Assumptions. Never mark a check passed without running it.

**Checkpoint**: `swift test` green; SC-011 measured; D18–D19 run on the iPhone.

---

## Dependencies

- Phase 1 blocks everything. US1 (Phase 2) before US2 (Phase 3): T016/T017 need `accept` and the
  outline from T010/T011. Phase 4 needs both.
- Within US1: T005→T006, T007→T008, T009→T010, then T011–T013. T007 can start once T001 is done.

- US3: T022→T023, T024→T025, then T026→T027 (needs both), then T028–T030; T031–T033 any time.
- US4: T035 needs T023 (report format); T036→T037.
- US5: T039→T040, T041 (T040 first), T042→(T040), T043 needs T040–T041, T044 needs T043, T045 last.

## Parallel opportunities

- T002 ∥ T003 (different files). T005 ∥ T007 (recognizer vs pipeline tests). T014 ∥ T009–T013.
- T022 ∥ T024; T031 ∥ T032 ∥ T033; T035 ∥ T028–T030.

## Strategy

MVP = Phases 1–2: logos stop being translated or collected, with starting thresholds. Phase 3 then
supplies the data to tune them; Phase 4 closes SC-001/SC-002 once the owner's reference screenshots
exist.
