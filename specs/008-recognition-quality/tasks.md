# Tasks: Recognition Quality — Pictures Are Not Text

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

- [ ] T014 [P] [US2] Failing tests in `Tests/LiteracyKitTests/TelemetryStoreTests.swift`:
  `PassageRecord` (`confidence`, `relativeHeight` rounded to 2 decimals, `characters` whitespace
  excluded, `kept`, `reason` = rejection raw value or nil, `accepted: Bool?`) round-trips; an event
  JSON **without** `passages` still decodes; `PassageRecord` has no text field and its initializer
  takes a `Passage` but stores no string from it (007 FR-005).
- [ ] T015 [US2] Implement `PassageRecord` and `TelemetryEvent.passages: [PassageRecord]?` in
  `Sources/LiteracyKit/Telemetry/TelemetryEvent.swift`; `TelemetrySnapshotEntry` summary adds
  `· N rejected` when N > 0 (test in the same file's existing snapshot tests).
- [ ] T016 [US2] Failing test in `Tests/LiteracyKitTests/CaptureSessionTests.swift`: after
  recognition the session's telemetry event has one record per passage; `accept` sets that record's
  `accepted` to true. Implement via a `CaptureTelemetry` method in
  `Sources/LiteracyKit/Telemetry/CaptureTelemetry.swift` called from `CaptureSession`.
- [ ] T017 [US2] Debug label in `App/Overlay/TranslatedScreenView.swift`: with debug mode on, a
  rejected outline shows e.g. `picture ×4.5 · 0.5` / `low confidence · 0.3` (FR-006).

**Checkpoint**: `swift test` green; device build succeeds.

---

## Phase 4: Reference set, device checks, tuning

- [ ] T018 Extend `Tests/LiteracyKitTests/ReferenceSetTests.swift`: optional `pictures: [String]`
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

## Dependencies

- Phase 1 blocks everything. US1 (Phase 2) before US2 (Phase 3): T016/T017 need `accept` and the
  outline from T010/T011. Phase 4 needs both.
- Within US1: T005→T006, T007→T008, T009→T010, then T011–T013. T007 can start once T001 is done.

## Parallel opportunities

- T002 ∥ T003 (different files). T005 ∥ T007 (recognizer vs pipeline tests). T014 ∥ T009–T013.

## Strategy

MVP = Phases 1–2: logos stop being translated or collected, with starting thresholds. Phase 3 then
supplies the data to tune them; Phase 4 closes SC-001/SC-002 once the owner's reference screenshots
exist.
