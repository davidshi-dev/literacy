# Spec 007: Telemetry

**Status**: On-device telemetry (US1, US3, FR-001–FR-014): Implemented; device checklist open.
Automatic delivery (US5, FR-020–FR-022, SC-008, SC-009, SC-011): Draft, awaiting owner approval and
the server spec.

The app records what it did on every capture (timings, outcomes, stats, errors and their details)
so problems can be diagnosed after the fact. Telemetry is held on the phone only until it reaches
the owner: automatically when the phone is online, staged on the phone until then. A wired pull
tool is the interim route. Filing bug reports and feature ideas is spec 010, which attaches recent
telemetry.

**Decision** (owner, 2026-09-29): a network connection is the normal case when sending, and being
offline is a temporary gap to ride out, not a mode to design for.

## User Stories

### US1 - Diagnose a bad capture after the fact (P1)

Every capture silently records stage timings, language pair, failures and handled errors. Later
the owner gets the log and spots patterns without reproducing them.

1. **When** a capture runs, **Then** an event records per-stage timings, language pair, passage
   count and per-stage outcome.
2. **Given** a stage fails, **Then** the event records which stage and why, without crashing or
   blocking the UI.
3. **When** the owner pulls, **Then** all events and error entries arrive in a searchable form.

### US3 - Crash-adjacent errors are never lost (P2)

Unusual conditions (caught top-level errors, impossible states, stages that never finish) are
written durably with what the app was doing, so a crash right after keeps the lead-up.

1. **When** an error is caught in the pipeline, **Then** an entry is on disk before the app
   continues and survives a force-quit.
2. **Then** each pulled entry shows the operation in progress, with no image and no full sentence
   of captured text.

### US5 - Telemetry reaches the owner automatically (P2, planned)

Once recorded, telemetry is sent to the owner's server without the owner doing anything. With no
connection it stays on the phone and goes when the connection returns.

1. **Given** the phone is online, **When** telemetry is recorded, **Then** it is sent without user
   action.
2. **Given** no connection, **Then** it is held on the phone and sent automatically when the
   connection returns or the app next opens.
3. **Given** a send whose reply was lost, **Then** the retry does not create a duplicate.

### Edge Cases

- Log grows between pulls or sends → capped; oldest dropped first.
- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- Telemetry write fails → the app carries on normally.
- No events yet → the tool says "no telemetry yet".
- Server unreachable for a long time → telemetry stays within its cap (FR-007).

## Requirements

- **FR-001**: Record an event for every capture: timestamp, language pair, passage count, and a
  result per step (recognize, availability with the status the system reported, translate, crop,
  collect), each with outcome (succeeded / partial / failed / skipped / cancelled), end time and
  units done out of total. The overall outcome (succeeded / partial / noLearnableText / failed /
  cancelled / interrupted) is derived from the steps.
- **FR-002**: Record an error entry for every handled error or unexpected condition in the
  pipeline: operation/stage and a short message.
- **FR-003**: Telemetry is durable; a crash right after an event keeps it.
- **FR-004**: Recording and delivery never block, delay or fail a capture; their own failures are
  swallowed.
- **FR-005**: Telemetry holds only counts, timings, language ids and short error strings, with no
  images and no full sentences of captured text.
- **FR-006**: Until automatic delivery exists, a tool copies all telemetry off the phone over a
  wired connection without foregrounding the app and prints a summary.
- **FR-007**: Storage is capped by count per kind, oldest evicted first. Eviction runs while the
  app is open and idle (on open, periodically, after a capture closes), never while recording.
- **FR-009**: Pulled output is structured: filterable by stage, outcome and time.
- **FR-010**: The event includes collection (001 FR-021–FR-040): crop and collect results, words
  collected and new.
- **FR-011**: Every event carries the active language pair.
- **FR-012**: Failing to save words or translations is an error entry.
- **FR-013**: A capture is saved as in progress at start and after each step; one left in progress
  is marked `interrupted` on next launch. Closing the screen mid-capture is `cancelled`, not an
  error.
- **FR-014**: **Debug mode** (More → Debug mode, off by default, every build) gates the on-screen
  timing line and the translation benchmark in Setup; benchmark results go to telemetry.

**Delivery (planned)**

- **FR-020**: Recorded telemetry is sent to the owner's server automatically when the phone is
  online, with no user action.
- **FR-021**: When offline, unsent telemetry stays on the phone, survives relaunch and
  force-quit, and is retried automatically when the connection returns and when the app opens.
- **FR-022**: Sending is idempotent: an entry sent twice arrives once.

### Key Entities

- **Telemetry Event**: one capture: timestamp, pair, per-step results, passage count, outcome.
- **Telemetry Error Entry**: timestamp, operation/stage, short message.
- **Telemetry snapshot**: the most recent events and errors as one-line summaries, for other
  specs to attach (010).

## Success Criteria

- **SC-001**: A week's pull contains every capture and handled error, with no gaps.
- **SC-002**: A reported problem can be diagnosed from the pull alone in < 5 minutes.
- **SC-003**: No measurable latency added against 001 SC-001.
- **SC-004**: Storage never exceeds its cap.
- **SC-005**: No telemetry event or entry contains an image or full sentence of captured text.
- **SC-008**: Online, telemetry reaches the server within 1 minute of recording.
- **SC-009**: Telemetry recorded offline arrives within 1 minute of the connection returning,
  with 0 lost in 20 trials that include a force-quit (within the FR-007 cap).
- **SC-011**: 0 duplicates on the server across 20 sends whose confirmation was dropped.

## Assumptions

- Sole owner/developer; no consent UI (single-owner device).
- The server, its API, its retention and its authentication are specified separately; that spec
  amends constitution principle I where needed. Until it exists, FR-006's wired pull is the only
  route.
- Telemetry is a separate store from reports (010) because it is written automatically.

## Platform Notes (iOS)

- Pull tool: `tools/pull_telemetry.sh` over USB via `xcrun devicectl`.
- "Availability" is the Translation framework's language-pack status.
- Automatic delivery will need a background-capable upload so telemetry sends when the app isn't
  open; the choice belongs in the plan.
