# Tasks: On-Device Telemetry & Diagnostic Logging

**Input**: plan.md, research.md, data-model.md, contracts/literacykit-api.md, quickstart.md

Kit tasks are test-first (constitution IV): write the failing test, see it fail, implement.

## Phase 1: Foundational — telemetry types & store (blocks all stories)

- [x] T001 Add `TelemetryOutcome`, `TelemetryEvent`, `TelemetryErrorEntry` (Codable, Identifiable,
  Sendable; error `message` capped at 200 chars; neither type accepts a `Passage` or `CGImage` in
  its initializer — R4/FR-005) in `Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/TelemetryEvent.swift`
- [x] T002 Test + add `TelemetryStore` (`record(_:TelemetryEvent)`, `record(_:TelemetryErrorEntry)`,
  `events()`/`errors()` newest-first, folder = `Documents/Telemetry`, one `<uuid>.json` per entry,
  atomic write) in `Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/TelemetryStore.swift` and
  `Packages/LiteracyKit/Tests/LiteracyKitTests/TelemetryStoreTests.swift`
- [x] T003 [P] Test cap-and-evict-oldest-first: adding a 501st event/201st error deletes the
  oldest of that kind, keeping exactly the cap (R2/FR-007) — `TelemetryStoreTests.swift`
- [x] T004 [P] Test durability: write via one `TelemetryStore` instance, read via a second instance
  pointed at the same folder (simulates relaunch after a crash) — `TelemetryStoreTests.swift`

**Checkpoint**: `TelemetryStore` compiles, is capped, and survives being reopened. No app wiring yet.

---

## Phase 2: User Story 1 — diagnose a bad capture after the fact (P1) 🎯 MVP

**Goal**: every capture writes a telemetry event (timings, language pair, passage count, outcome);
every handled pipeline failure writes an error entry; both are pullable over USB.

**Independent Test**: trigger a capture, connect the iPhone, run the pull tool, confirm an event
with timings/language pair/outcome appears (spec.md US1 Acceptance Scenario 1–3).

- [x] T005 [US1] `CapturePipeline` gains `onError: @Sendable (Stage?, Error) -> Void = { _, _ in }`,
  fired from the existing `catch` right before re-throwing (stage is the last stage that started, or
  `nil`); update `Packages/LiteracyKit/Sources/LiteracyKit/Recognition/CapturePipeline.swift` and
  `Packages/LiteracyKit/Tests/LiteracyKitTests/CapturePipelineTests.swift`
- [x] T006 [US1] `CaptureViewModel.load()`: in the existing timing `defer` block
  (`App/Overlay/CaptureViewModel.swift:40-51`), build a `TelemetryEvent` from `laps.all`,
  `passages.count`, `state`'s outcome and the active language pair, and call
  `TelemetryStore.app.record(_:)` — in both DEBUG and RELEASE, replacing the
  `Diagnostics.append("capture " + timings)` call at line 49
- [x] T007 [US1] `CaptureViewModel.load()`: wire `pipeline.updates(on:report:onError:)`'s new
  `onError` to build and record a `TelemetryErrorEntry` (stage, `error`, language pair, app version)
  before `state = .failed(...)` is set
- [x] T008 [US1] Remove `App/Diagnostics.swift`; drop its two remaining
  `Diagnostics.append("benchmark\n" + ...)` calls in `App/LiteracyApp.swift:31` and
  `App/Setup/SetupView.swift:46`, keeping the existing `os.Logger` output there (R5). Also removed
  `tools/pull_diagnostics.sh`, now dead since nothing writes `diagnostics.log` any more.
- [x] T009 [US1] Add `tools/pull_telemetry.sh`: `devicectl device copy from` of
  `Documents/Telemetry` (mirrors the removed `pull_diagnostics.sh`'s device-lookup and copy), then
  print event count, error count, oldest/newest timestamp, and the errors in full; prints
  "No telemetry yet." and exits 0 if the folder is empty or missing
- [ ] T010 [US1] ⚑ Device checklist quickstart.md D1–D3, D6: fresh capture → event pulled with
  timings/language/outcome; no-Chinese capture → `noLearnableText` event; forced failure →
  error entry pulled even after force-quit; capture timing shows no regression vs. spec 001

**Checkpoint**: User Story 1 fully functional — every capture and every handled failure is on disk
and pullable.

---

## Phase 3: User Story 2 — bug report with technical context attached (P2)

**Goal**: filing a Feedback report (US4) attaches recent telemetry automatically instead of a
typed-in timings string.

**Independent Test**: trigger a few captures (one failing), file a report, confirm the saved report
carries those telemetry entries and they survive a `pull_feedback.sh` pull (spec.md US2 Acceptance
Scenario 1–2).

- [x] T011 [US2] Add `TelemetrySnapshotEntry` (`createdAt`, one-line `summary`) and
  `TelemetryStore.recent(_ limit: Int) throws -> [TelemetrySnapshotEntry]` (events + errors
  interleaved, newest first) in `Telemetry/TelemetryStore.swift`; test in `TelemetryStoreTests.swift`
- [x] T012 [US2] `FeedbackReport.timings: String?` → `telemetry: [TelemetrySnapshotEntry]?` in
  `Packages/LiteracyKit/Sources/LiteracyKit/Feedback/FeedbackStore.swift` (Codable field swap only;
  store logic unchanged); updated `tools/backlog.py` to render the new field
- [x] T013 [US2] `App/Feedback/ReportButton.swift`: `ReportDraft` fetches
  `TelemetryStore.app.recent(10)` when Report is tapped (replacing the typed-in `timings` param);
  pass through to the saved `FeedbackReport`
- [x] T014 [US2] `App/Feedback/ReportsListView.swift`: render the attached
  `[TelemetrySnapshotEntry]` (summary lines) instead of the old raw timings string
- [ ] T015 [US2] ⚑ Device checklist quickstart.md D4: file a report right after a capture; confirm
  via `tools/pull_feedback.sh` that the saved report's telemetry field shows that capture

**Checkpoint**: User Stories 1 and 2 both work independently; filing a report needs no manual typing.

---

## Phase 4: User Story 3 — crash-adjacent errors are never silently lost (P2)

**Goal**: confirm the error-entry path from US1 is genuinely durable (written before continuing,
survives a force-quit) and that content restriction holds structurally, not by convention.

**Independent Test**: force a known error condition, relaunch, pull the log, confirm the entry with
its operation/stage and no screenshot/sentence content (spec.md US3 Acceptance Scenario 1–2).

- [x] T016 [US3] Test: after `TelemetryStore.record(_:TelemetryErrorEntry)` returns, the file is
  immediately present on disk (no async/deferred write) — `TelemetryStoreTests.swift`
  (`recordReturnsOnlyAfterTheFileIsOnDisk`)
- [x] T017 [US3] Structural content check: confirmed
  `Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/*.swift` contains no reference to `Passage` or
  `CGImage` (R4/FR-005; reworded a doc comment that had been tripping the literal grep on itself)
- [ ] T018 [US3] ⚑ Device checklist quickstart.md D3 (re-run, force-quitting immediately after the
  forced error rather than after) and D7 (inspect the raw pulled `Documents/Telemetry` files for
  zero screenshot/crop/sentence content — SC-005)

**Checkpoint**: All three user stories independently functional.

---

## Phase 5: Polish

- [x] T019 [P] `cd Packages/LiteracyKit && swift test` green; app builds (`xcodebuild`) green
- [ ] T020 Update spec.md Success Criteria with measured status (SC-001–SC-006), same style as
  001's "Status (date): met/unmet" lines
- [ ] T021 ⚑ Full device checklist quickstart.md D1–D12 sign-off; close out spec status

---

## Phase 6: Owner feedback, 2026-09-29

- [x] T022 Per-step results (FR-001 revised): `TelemetryStep` (recognize, availability, translate,
  crop, collect) with outcome, time, done/total and a short note; overall outcome from the steps
  (`TelemetryEvent.overall`, a retried step counts its last attempt). Times are stored as
  milliseconds so the pulled JSON reads well.
- [x] T023 Auto-collect in the event (FR-012): crop and collect steps, `wordsCollected`/`wordsNew`;
  collect and translation-save failures recorded as error entries.
- [x] T024 In-progress saves and `interrupted` (FR-013): `CaptureTelemetry` saves after each step
  through `TelemetryWriter` (serial, off the main thread); `TelemetryStore.maintain` marks an
  earlier launch's in-progress captures interrupted. Closing mid-capture is a cancelled step, not an
  error. Note: T016's "no async gap" still holds for `TelemetryStore.record`, but the app now
  writes through the queue, a few milliseconds behind.
- [x] T025 Eviction off the capture path (FR-007 revised): recording never evicts; `maintain`
  trims by file date on opening, every 10 minutes while open and idle, and after a capture closes.
- [x] T026 Debug mode (FR-014): More → Debug mode gates the timing line and Setup's benchmark;
  benchmark results saved as `<id>.benchmark.json` and printed by `tools/pull_telemetry.sh`.
- [x] T027 Language pack wrongly reported missing: telemetry showed 3 of 6 `zh-Hans>en` captures
  stopping after an availability check that said "downloadable" while the pack was installed
  (the same screen translated 17 s later). The pipeline now translates unless the pair is
  unsupported and shows the download banner only on `TranslationNotInstalled`; Languages/Setup
  verify with a real translation. The banner gets a Download button that translates in place
  once downloaded, and the download instructions are spelled out.
- [x] T029 Setup/Languages prove the pack works (`AppleTranslator.checkPack`): always a real test
  translation, shown as "Test translation: 你好 → Hello"; a pack reported installed that fails the
  test is flagged with how to fix it; "Check again", and re-checked on returning from Settings.
- [ ] T028 ⚑ Device checklist quickstart.md D8–D12.

---

## Dependencies & Execution Order

- **Phase 1 (Foundational)**: no dependencies; blocks every user story.
- **US1 (P1)**: depends only on Phase 1. This is the MVP — ship it alone and telemetry is useful.
- **US2 (P2)**: depends on Phase 1 (`TelemetryStore`/`recent`); independently testable with
  synthetic store entries, but only meaningful once US1 is producing real ones.
- **US3 (P2)**: depends on Phase 1 and on US1's error-writing path (T007) existing to verify; its
  own tasks are verification/hardening, not new plumbing.
- **Polish**: after whichever stories are in scope for this pass.

## Parallel Opportunities

- T003 and T004 (Foundational store tests) can run in parallel — different test methods, same file
  is fine to write together but logically independent.
- T019 (Polish) has no dependency on task order within Phase 5.
- Device-checklist tasks (⚑) are sequential real-device work, not parallelizable with each other.

## Implementation Strategy

**MVP = Phase 1 + Phase 2 (US1)**: on-device telemetry recording and the pull tool. This alone
answers the owner's immediate need — plug in the iPhone and see what happened. US2 and US3 are
incremental hardening on top and can ship in the same pass or a follow-up commit each.

## Status (2026-09-28)

All code tasks (T001–T009, T011–T014, T016–T017) are implemented: `TelemetryEvent`,
`TelemetryErrorEntry`, `TelemetrySnapshotEntry`, `TelemetryStore` (capped, atomic, oldest-evicted)
in `Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/`; `CapturePipeline`'s `onError` hook;
`CaptureViewModel` recording events/errors in place of `Diagnostics.append` (DEBUG and RELEASE);
`App/Diagnostics.swift` and the now-dead `tools/pull_diagnostics.sh` removed; new
`tools/pull_telemetry.sh`; `FeedbackReport.timings` → `telemetry`, with `ReportButton`,
`ReportsListView` and `tools/backlog.py` updated to match.

**This session's environment has no Swift toolchain** (Linux container, iOS-only project), so
T019's `swift test` / `xcodebuild` could not be run here — the code was reviewed by hand instead
(types, call sites, overload resolution, and one Swift 6 strict-concurrency fix in
`CapturePipelineTests` — a locked box in place of a bare captured `var` inside a `@Sendable`
closure). **Run `cd Packages/LiteracyKit && swift test` and an app build on the owner's Mac before
trusting this as done.**

Remaining, all require the owner's iPhone and cannot be done from here: T010, T015, T018, T021
(device checklist quickstart.md D1–D7) and T020 (spec.md Success Criteria status, which needs real
device measurements — left unfilled rather than guessed).

## Carried over from 002 (in-app feedback, merged 2026-09-29)

- [x] F001 Test + implement `FeedbackReport` and file-backed `FeedbackStore` (add, list newest first, update, delete, apply pulled manifest) in `Packages/LiteracyKit/Sources/LiteracyKit/Feedback/`
- [x] F002 [US1] `ReportView` form + ladybug button on translated view and To Learn list; window snapshot for "Attach this screen"
- [x] F003 [US1] `ReportsListView` (read, edit, delete, pulled badge) under More → Reports
- [x] F004 [US2] `tools/pull_feedback.sh` + `tools/backlog.py`: pull, dedupe into `docs/backlog.md`, push `pulled.json`
- [x] F005 [US2] App applies `pulled.json` on launch
- [x] F006 Device check: file two reports, pull, confirm backlog rows and image deletion

Not yet tasked (needs owner approval of US5 and the server spec): automatic delivery, FR-018's second
image (translated view), FR-019's sent state.
