# Implementation Plan: On-Device Telemetry & Diagnostic Logging

**Branch**: `007-telemetry-logging` | **Date**: 2026-09-28 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/007-telemetry-logging/spec.md`

## Summary

Replace the DEBUG-only `Diagnostics.append` timing line with a structured `TelemetryStore` in
LiteracyKit: one small JSON file per capture event (stage durations, language pair, passage count,
outcome) and per error entry, written in RELEASE too, capped by count with oldest-first eviction.
`CapturePipeline` gains an error-reporting hook alongside its existing stage `report` callback so
handled failures are recorded the same way successes are. Filing a Feedback report (spec 002)
attaches the store's recent events instead of the free-text `timings` string. A new
`tools/pull_telemetry.sh` (same `devicectl` pull pattern as `pull_feedback.sh` /
`pull_diagnostics.sh`) copies the on-device folder to the Mac. No network code is added.

## Technical Context

**Language/Version**: Swift 6 (Xcode 27, iOS 27 SDK), strict concurrency

**Primary Dependencies**: Apple only — Foundation (`FileManager`, `JSONEncoder`), `os.Logger`
(kept alongside, unchanged). No third-party dependency.

**Storage**: Flat files under `Documents/Telemetry` in the app container (events + errors as
`<id>.json`), mirroring `Documents/Feedback` from spec 002. Not SwiftData: telemetry is
write-once/append, pulled and deleted like feedback, not queried in-app.

**Testing**: Swift Testing in LiteracyKit (`swift test`, macOS host) for `TelemetryStore`
(add/list/cap-eviction/all-time-ordering); device checklist in quickstart.md for the pull tool and
RELEASE-build recording.

**Target Platform**: iOS 26+ iPhone; LiteracyKit also macOS 26 for tests

**Project Type**: mobile app + local Swift package

**Performance Goals**: telemetry write is fire-and-forget off the main actor; adds no measurable
latency to capture-to-translated-view (spec 001 SC-001 timings unaffected — SC-003)

**Constraints**: on-device only, no network transmission (constitution I; spec FR-010); events
never contain screenshot/crop images or full recognized/translated sentence text (FR-005); bounded
storage, oldest evicted first (FR-007)

**Scale/Scope**: 2 new file-backed stores worth of code (events, errors) sharing one folder and cap
policy; 1 new pull script; edits to `CapturePipeline`, `CaptureViewModel`, and the Feedback report
flow

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Telemetry never leaves the device in this feature (FR-010); content is restricted to timings/counts/language ids/short error strings, never screenshots, crops, or full sentence text (FR-005) |
| II. Apple frameworks first | ✅ | Foundation + `os.Logger` only, same as the existing `Diagnostics.swift`/`FeedbackStore` code it extends |
| III. Shared core | ✅ | `TelemetryStore`/`TelemetryEvent`/`TelemetryErrorEntry` live in LiteracyKit next to `FeedbackStore`; app targets only call it and render nothing new (no telemetry UI in scope) |
| IV. Test-first core | ✅ | `TelemetryStore` tests (add/cap/order) written first; RELEASE-build recording + pull script verified by device checklist in quickstart.md |
| V. Simplicity | ✅ | One store shape reused for both event kinds; no in-app viewer, no network client — exactly what the spec asks for, nothing speculative beyond the pull-path shape FR-010 requires |

Post-design re-check: ✅ no violations. `TelemetryEvent`/`TelemetryErrorEntry` (data-model.md)
structurally exclude passage/image data (R4); the store lives in LiteracyKit next to
`FeedbackStore`; no network client or new UI target was introduced by the design.

## Project Structure

### Documentation (this feature)

```text
specs/007-telemetry-logging/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/literacykit-api.md
└── tasks.md
```

### Source Code

```text
Packages/LiteracyKit/Sources/LiteracyKit/
├── Telemetry/
│   ├── TelemetryEvent.swift        # TelemetryEvent (capture), TelemetryErrorEntry, shared Stage/Outcome types
│   └── TelemetryStore.swift        # file-backed store: add, recent(_:), all, evict-over-cap, folder = Documents/Telemetry
├── Recognition/CapturePipeline.swift   # add error-reporting alongside existing stage `report` callback
└── Feedback/FeedbackStore.swift        # FeedbackReport.timings: String? → FeedbackReport.telemetry: [TelemetrySnapshotEntry]?
Packages/LiteracyKit/Tests/LiteracyKitTests/
├── TelemetryStoreTests.swift        # add/list-newest-first/cap-eviction/durability-across-instances
└── (updated) CapturePipelineTests.swift  # error path reports a Stage + message

App/
├── Overlay/CaptureViewModel.swift   # writes a TelemetryEvent in the existing `defer` block (replaces Diagnostics.append call; RELEASE too)
├── Feedback/ReportButton.swift      # passes TelemetryStore.app.recent(_:) instead of a typed-in timings string
└── Diagnostics.swift                # removed; superseded by TelemetryStore (Assumptions)

tools/
└── pull_telemetry.sh                # devicectl pull of Documents/Telemetry, mirrors pull_feedback.sh
```

**Structure Decision**: existing app + package layout; one new `Telemetry/` folder in LiteracyKit
paralleling the existing `Feedback/` folder, no new UI target or screen.

## Build Order (feeds /speckit-tasks)

1. Kit: `TelemetryEvent`, `TelemetryErrorEntry`, `TelemetryStore` (add/all/recent/cap-eviction) —
   tests first.
2. Kit: `CapturePipeline` gains an error-reporting hook (stage + message) fired from its existing
   `catch`, alongside the current stage `report` callback.
3. App: `CaptureViewModel` writes a `TelemetryEvent` from its existing timing `defer` block (both
   DEBUG and RELEASE); writes a `TelemetryErrorEntry` on the `.failed` path. Remove
   `App/Diagnostics.swift` and its two remaining call sites (`LiteracyApp.swift`,
   `Setup/SetupView.swift`) once the benchmark line has an equivalent telemetry home (research.md
   decides whether the benchmark becomes its own error-free "info" entry or is dropped as
   superseded).
4. Kit: `FeedbackReport.timings: String?` → `telemetry: [TelemetrySnapshotEntry]?`; `FeedbackStore`
   encodes/decodes the array field.
5. App: `ReportButton`/`ReportView` pass `TelemetryStore.app.recent(_:)` instead of the typed-in
   timings string; `ReportsListView` renders the attached events instead of a raw string.
6. `tools/pull_telemetry.sh` (new) mirrors `pull_feedback.sh`'s `devicectl` copy, pulling
   `Documents/Telemetry` as a whole; `tools/pull_feedback.sh` output already carries a report's
   attached telemetry since it's now part of the JSON.
7. Device checklist: trigger captures (including a forced failure), relaunch, pull both tools,
   confirm events/errors present, cap holds under heavy use, no screenshot/crop/sentence content in
   the pulled files, no regression in capture timings (quickstart.md D1–D6).

## Complexity Tracking

Not needed — no constitution violations.
