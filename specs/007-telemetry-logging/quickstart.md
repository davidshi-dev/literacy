# Quickstart: On-Device Telemetry & Diagnostic Logging

## Automated

```sh
cd Packages/LiteracyKit && swift test
```

Expected: all tests pass, including `TelemetryStoreTests` (add, newest-first listing,
cap-and-evict-oldest for both events and errors, durability across two `TelemetryStore` instances
pointed at the same folder) and the updated `CapturePipelineTests` covering the new `onError` hook.

Content-restriction check (FR-005, SC-005) — confirm no passage/screenshot data can reach a
telemetry type:

```sh
grep -n "Passage\|CGImage" Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/*.swift
```

Expected: no matches — `TelemetryEvent`/`TelemetryErrorEntry`/`TelemetrySnapshotEntry` initializers
never take a `Passage` or `CGImage`.

## Manual device checklist (constitution IV)

- D1 Fresh install: trigger a normal capture (Chinese screen, some passages). Force-quit the app.
  Relaunch, `tools/pull_telemetry.sh` → one event present with language pair, passage count,
  steps recognize / availability / translate / crop / collect each `succeeded` with times and
  counts, words collected and new, overall `succeeded`.
- D2 Capture a screen with no Chinese text → event present with outcome `noLearnableText`,
  `passageCount` 0, translate `skipped`.
- D3 Force a failure (e.g. airplane mode mid-translation, or a known bad state) → an error entry is
  written before the UI shows its failure state; `tools/pull_telemetry.sh` shows it after relaunch
  even if the app was force-quit right after (FR-003).
- D4 File a bug report (More → Report) right after a capture → the saved report's telemetry field
  shows that capture's event without typing anything technical (SC-006); confirm via
  `tools/pull_feedback.sh`.
- D5 Trigger well over 500 captures worth of activity (or lower the cap temporarily for the test),
  then leave the app open on To Learn for a moment → `tools/pull_telemetry.sh` shows exactly the
  cap's worth of events, newest kept, oldest gone (SC-004, FR-007).
- D6 Compare capture-to-translated-view timing before/after this feature on the same reference
  screenshot → no perceptible regression (SC-003, no regression of spec 001 SC-001 numbers).
- D7 Inspect the pulled telemetry folder contents directly (not just the summarized output) →
  confirm zero screenshot images, cropped word images, or full recognized/translated sentence text
  anywhere in it (SC-005).
- D8 Close a capture while it's still translating → the event's translate step is `cancelled`
  with done/total, overall `cancelled`, and no error entry for it.
- D9 Start a capture and force-quit the app while it's translating, relaunch → that event is
  `interrupted` (FR-013).
- D10 Debug mode off (default): no timing line on the translated screen and no Debug section in
  Setup. Turn on More → Debug mode: both appear. Run the benchmark → `tools/pull_telemetry.sh`
  prints it (FR-014).
- D11 Pack reported missing: over ~20 captures with the phone in Chinese, no "download" banner
  appears while the pack is installed; any event whose availability note is `downloadable` still
  has translate `succeeded`.
- D12 Pack really missing: remove the pack (Settings → Apps → Translate → Downloaded Languages),
  capture → banner with a Download button; download → the same screen translates without
  capturing again; event shows translate `failed (notInstalled)` then `succeeded`, overall
  `succeeded`.
- D13 Setup step 3 and More → Languages show "downloaded and working" with a test translation
  (你好 → …). Delete the pack in Settings and come back: the row switches to Download without
  reopening Setup.
