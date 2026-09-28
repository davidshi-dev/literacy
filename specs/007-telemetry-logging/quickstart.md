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
  Relaunch, `tools/pull_telemetry.sh` → one event present with stage timings, language pair,
  passage count, outcome `ready`.
- D2 Capture a screen with no Chinese text → event present with outcome `noLearnableText`,
  `passageCount` 0.
- D3 Force a failure (e.g. airplane mode mid-translation, or a known bad state) → an error entry is
  written before the UI shows its failure state; `tools/pull_telemetry.sh` shows it after relaunch
  even if the app was force-quit right after (FR-003).
- D4 File a bug report (More → Report) right after a capture → the saved report's telemetry field
  shows that capture's event without typing anything technical (SC-006); confirm via
  `tools/pull_feedback.sh`.
- D5 Trigger well over 500 captures worth of activity (or lower the cap temporarily for the test) →
  `tools/pull_telemetry.sh` shows exactly the cap's worth of events, newest kept, oldest gone
  (SC-004, FR-007).
- D6 Compare capture-to-translated-view timing before/after this feature on the same reference
  screenshot → no perceptible regression (SC-003, no regression of spec 001 SC-001 numbers).
- D7 Inspect the pulled telemetry folder contents directly (not just the summarized output) →
  confirm zero screenshot images, cropped word images, or full recognized/translated sentence text
  anywhere in it (SC-005).
