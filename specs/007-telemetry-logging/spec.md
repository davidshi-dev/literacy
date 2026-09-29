# Feature Specification: On-Device Telemetry & Diagnostic Logging

**Feature Branch**: `007-telemetry-logging` · **Created**: 2026-09-28

**Status**: Implemented; device checklist open.

**Input**: "On-device logging and telemetry so I can diagnose problems after switching my iPhone to
Chinese and using Screenshot Translate a lot more. I want bug reports/logs and telemetry metrics
(e.g. capture latency, recognition/translation timings and failures, language used, crash-adjacent
errors) captured on-device for now, since there is no server yet. I want to be able to plug the
iPhone in and pull these logs/metrics next time to diagnose issues. This should be built to later
point at a server that receives metrics and bug reports once I set one up, but for now everything
stays on-device (similar to how the existing in-app feedback/backlog pull mechanism works via
tools/pull_feedback.sh)."

## User Scenarios & Testing

### US1 - Diagnose a bad capture after the fact (P1)

Every capture silently records stage timings, language pair, failures and handled errors. Later
the owner connects the phone and pulls a structured log to spot patterns without reproducing them.

**Independent Test**: Capture, connect, pull; the capture's event shows timings, pair and outcome.

1. **When** a capture runs, **Then** an event records per-stage timings, language pair, passage
   count and per-stage outcome.
2. **Given** a stage fails, **Then** the event records which stage and why, without crashing or
   blocking the UI.
3. **When** the owner pulls, **Then** all events and error entries arrive in a searchable form.

### US2 - Bug reports carry their technical context (P2)

Filing a report (002) attaches recent telemetry automatically, replacing the typed timing line.

**Independent Test**: Capture a few times (one failing), file a bug; the pulled report includes
those events.

1. **When** a report is filed, **Then** recent events are attached.
2. **When** feedback is pulled, **Then** those events are readable with the report.

### US3 - Crash-adjacent errors are never lost (P2)

Unusual conditions (caught top-level errors, impossible states, stages that never finish) are
written durably with what the app was doing, so a crash right after keeps the lead-up.

**Independent Test**: Force a translation failure, relaunch, pull; the error entry is there with
time, stage and details.

1. **When** an error is caught in the pipeline, **Then** an entry is on disk before the app
   continues and survives a force-quit.
2. **Then** each pulled entry shows the operation in progress, with no image and no full sentence
   of captured text.

### Edge Cases

- Log grows between pulls → capped; oldest dropped first.
- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- Telemetry write fails → the app carries on normally.
- No events yet → the tool says "no telemetry yet".
- A server exists later → an additional path; pulling and the on-device format are unchanged.

## Requirements

- **FR-001**: Record an event for every capture: timestamp, language pair, passage count, and a
  result per step (recognize, availability with the status the system reported, translate, crop,
  collect), each with outcome (succeeded / partial / failed / skipped / cancelled), end time and
  units done out of total. The overall outcome (succeeded / partial / noLearnableText / failed /
  cancelled / interrupted) is derived from the steps. *(Revised 2026-09-29.)*
- **FR-002**: Record an error entry for every handled error or unexpected condition in the
  pipeline: operation/stage and a short message.
- **FR-003**: Telemetry is durable; a crash right after an event keeps it.
- **FR-004**: Telemetry never blocks, delays or fails a capture; its own failures are swallowed.
- **FR-005**: Telemetry holds only counts, timings, language ids and short error strings — no
  images and no full sentences of captured text.
- **FR-006**: A tool pulls all telemetry off the phone over a wired connection, app not
  foregrounded, like feedback (002).
- **FR-007**: Storage is capped by count per kind, oldest evicted first. Eviction runs while the
  app is open and idle (on open, periodically, after a capture closes), never while recording.
  *(Revised 2026-09-29.)*
- **FR-008**: Filing a report (002) attaches recent telemetry, replacing the typed timings.
- **FR-009**: Pulled output is structured: filterable by stage, outcome and time.
- **FR-010**: Events on disk can later be forwarded to a server without changing what is recorded;
  no network sending in this feature.
- **FR-011**: Every event carries the active language pair.
- **FR-012**: The event includes auto-collect (003): crop and collect results, words collected and
  new. Failing to save words or translations is an error entry.
- **FR-013**: A capture is saved as in progress at start and after each step; one left in progress
  is marked `interrupted` on next launch. Closing the screen mid-capture is `cancelled`, not an
  error.
- **FR-014**: **Debug mode** (More → Debug mode, off by default, every build) gates the on-screen
  timing line and the translation benchmark in Setup; benchmark results go to telemetry.

### Key Entities

- **Telemetry Event**: one capture — timestamp, pair, per-step results, passage count, outcome.
- **Telemetry Error Entry**: timestamp, operation/stage, short message.
- **Telemetry snapshot**: recent events and errors attached to a feedback report.

## Success Criteria

- **SC-001**: A week's pull contains every capture and handled error, with no gaps.
- **SC-002**: A reported problem can be diagnosed from the pull alone in < 5 minutes.
- **SC-003**: No measurable latency added against 001 SC-001.
- **SC-004**: Storage never exceeds its cap.
- **SC-005**: No event or entry contains an image or full sentence of captured text.
- **SC-006**: A report filed after a failing capture includes that capture's telemetry with nothing
  typed.

## Assumptions

- Sole owner/developer; no remote transport yet (a server is planned for reports and telemetry).
- No consent UI (single-owner device).
- Replaces the earlier debug-only timing log and records at least what it did.
- Telemetry is a separate store from feedback because it is written automatically.

## Platform Notes (iOS)

- Pull tool: `tools/pull_telemetry.sh` over USB via `xcrun devicectl`, like
  `tools/pull_feedback.sh`. "Availability" is the Translation framework's language-pack status.
