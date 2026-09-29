# Feature Specification: Reports & Telemetry

**Feature Branch**: `007-telemetry-logging` · **Created**: 2026-09-28 · **Merged with 002 (in-app
feedback)**: 2026-09-29

**Status**: Telemetry and reports on the device (US1–US4, FR-001–FR-009, FR-011–FR-019):
Implemented; device checklist open. Automatic delivery (US5, FR-020–FR-025, SC-008–SC-011): Draft,
awaiting owner approval; it also needs the server spec. Merges 002, which is removed; its wired
pull is FR-006 here. Amended by 009 (card mode also records telemetry).

**Input**: "On-device logging and telemetry so I can diagnose problems after switching my iPhone to
Chinese and using Screenshot Translate a lot more. I want bug reports/logs and telemetry metrics
(e.g. capture latency, recognition/translation timings and failures, language used, crash-adjacent
errors)." Plus, from 002: "A feature / testing method where I can input issues directly in the
app, and next time I implement features I can go through the feature list / bug list to know what
to work on next."

**Decisions (2026-09-29)**: reports and telemetry are held on the phone only until they reach the
owner; they will be sent automatically when the phone is online and staged on the phone until
then (the wired pull is an interim stopgap, not the final route). A report attaches both the
translated and the untranslated view of the capture. A network connection is the normal case when
submitting; being offline is a temporary gap to ride out.

## User Scenarios & Testing

### US1 - Diagnose a bad capture after the fact (P1)

Every capture silently records stage timings, language pair, failures and handled errors. Later
the owner gets the log and spots patterns without reproducing them.

**Independent Test**: Capture, then get the log; the capture's event shows timings, pair and
outcome.

1. **When** a capture runs, **Then** an event records per-stage timings, language pair, passage
   count and per-stage outcome.
2. **Given** a stage fails, **Then** the event records which stage and why, without crashing or
   blocking the UI.
3. **When** the owner pulls, **Then** all events and error entries arrive in a searchable form.

### US2 - Bug reports carry their technical context (P2)

Filing a report attaches recent telemetry automatically, so the owner needn't type timings.

**Independent Test**: Capture a few times (one failing), file a bug; the report includes those
events.

1. **When** a report is filed, **Then** recent events are attached.
2. **When** the owner receives it, **Then** those events are readable with the report.

### US3 - Crash-adjacent errors are never lost (P2)

Unusual conditions (caught top-level errors, impossible states, stages that never finish) are
written durably with what the app was doing, so a crash right after keeps the lead-up.

**Independent Test**: Force a translation failure, relaunch, pull; the error entry is there with
time, stage and details.

1. **When** an error is caught in the pipeline, **Then** an entry is on disk before the app
   continues and survives a force-quit.
2. **Then** each pulled entry shows the operation in progress, with no image and no full sentence
   of captured text.

### US4 - Report a bug or idea from any screen (P2)

The owner taps Report, picks Bug or Feature, describes it (plus the expected result for a bug),
and saves. If a capture is showing, its translated and untranslated views go with the report.

**Independent Test**: File a bug from a translated view and a feature from the To Learn list; both
appear in Reports, the bug with two images.

1. **Given** a main screen, **When** Report is tapped, **Then** a form offers Bug/Feature,
   description and (for bugs) expected result.
2. **Given** a capture is showing, **Then** the form shows that the translated view and the
   original screenshot, as they were when Report was tapped, will be attached, warns that they may
   show private content, and lets the user remove them before saving.
3. **When** saved, **Then** the report keeps date, kind, text, screen name, app version, recent
   telemetry (US2) and the images.
4. **When** Reports is opened, **Then** reports can be read and deleted; a report not yet sent can
   be edited; each shows whether it is waiting or sent.

### US5 - Reports and telemetry reach the owner automatically (P2, planned)

Once saved, a report or telemetry is sent to the owner's server without the owner doing anything.
With no connection it stays on the phone and goes when the connection returns.

**Independent Test**: File a report online; it reaches the server. Switch to airplane mode, file
another, force-quit, reconnect; it arrives once.

1. **Given** the phone is online, **When** a report or telemetry is saved, **Then** it is sent
   without user action.
2. **Given** no connection, **Then** it is held on the phone and sent automatically when the
   connection returns or the app next opens.
3. **Given** the server confirms receipt, **Then** the report's images and data are removed from
   the phone and the report shows as sent.
4. **Given** a send whose reply was lost, **Then** the retry does not create a duplicate.

### Edge Cases

- Log grows between pulls or sends → capped; oldest dropped first.
- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- Telemetry write fails → the app carries on normally.
- No events yet → the tool says "no telemetry yet".
- Empty description → Save disabled.
- No capture showing → the report has no images.
- Server unreachable for a long time → reports stay until sent and are never dropped to make room;
  telemetry stays within its cap (FR-007).
- A report is edited after it was sent → not allowed; file a new one.

## Requirements

**Telemetry**

- **FR-001**: Record an event for every capture: timestamp, language pair, passage count, and a
  result per step (recognize, availability with the status the system reported, translate, crop,
  collect), each with outcome (succeeded / partial / failed / skipped / cancelled), end time and
  units done out of total. The overall outcome (succeeded / partial / noLearnableText / failed /
  cancelled / interrupted) is derived from the steps. *(Revised 2026-09-29.)*
- **FR-002**: Record an error entry for every handled error or unexpected condition in the
  pipeline: operation/stage and a short message.
- **FR-003**: Telemetry is durable; a crash right after an event keeps it.
- **FR-004**: Recording and delivery never block, delay or fail a capture; their own failures are
  swallowed.
- **FR-005**: Telemetry holds only counts, timings, language ids and short error strings, with no
  images and no full sentences of captured text.
- **FR-006**: Until automatic delivery exists, a tool copies all telemetry and reports (with
  their images) off the phone over a wired connection without foregrounding the app, adds each
  report to the backlog list without duplicates, and tells the phone which were copied so it
  deletes their images and marks them sent.
- **FR-007**: Storage is capped by count per kind, oldest evicted first. Eviction runs while the
  app is open and idle (on open, periodically, after a capture closes), never while recording.
  *(Revised 2026-09-29.)*
- **FR-008**: Filing a report attaches recent telemetry.
- **FR-009**: Pulled output is structured: filterable by stage, outcome and time.
- **FR-011**: Every event carries the active language pair.
- **FR-012**: The event includes auto-collect (003): crop and collect results, words collected and
  new. Failing to save words or translations is an error entry.
- **FR-013**: A capture is saved as in progress at start and after each step; one left in progress
  is marked `interrupted` on next launch. Closing the screen mid-capture is `cancelled`, not an
  error.
- **FR-014**: **Debug mode** (More → Debug mode, off by default, every build) gates the on-screen
  timing line and the translation benchmark in Setup; benchmark results go to telemetry.

**Reports**

- **FR-015**: A Report entry point on the translated view and the To Learn list.
- **FR-016**: Fields: kind (bug or feature), description (required), expected result (bugs).
- **FR-017**: Automatic context: date, screen name, app version/build, recent telemetry (FR-008).
- **FR-018**: When a capture is showing, the report carries both its translated view and its
  original screenshot as they were when Report was tapped, unless the user removes them.
- **FR-019**: An in-app list to read and delete reports, and edit those not yet sent, each marked
  waiting or sent.

**Delivery (planned)**

- **FR-020**: A saved report or telemetry is sent to the owner's server automatically when the
  phone is online, with no user action.
- **FR-021**: When offline, unsent items stay on the phone, survive relaunch and force-quit, and
  are retried automatically when the connection returns and when the app opens.
- **FR-022**: Sending is idempotent: an item sent twice arrives once.
- **FR-023**: After confirmed receipt, a report's images and data are removed from the phone and
  the report is marked sent; telemetry is evicted under FR-007 as usual.
- **FR-024**: Reports are the only place a captured screenshot may leave the phone, and only when
  attached under FR-018 (001 FR-007).
- **FR-025**: Unsent reports are never evicted to make room.

### Key Entities

- **Telemetry Event**: one capture: timestamp, pair, per-step results, passage count, outcome.
- **Telemetry Error Entry**: timestamp, operation/stage, short message.
- **Telemetry snapshot**: recent events and errors attached to a report.
- **Report**: id, created date, kind, description, expected result?, screen, app version,
  telemetry snapshot, translated image?, original image?, delivery state (waiting / sent).

## Success Criteria

- **SC-001**: A week's pull contains every capture and handled error, with no gaps.
- **SC-002**: A reported problem can be diagnosed from the pull alone in < 5 minutes.
- **SC-003**: No measurable latency added against 001 SC-001.
- **SC-004**: Storage never exceeds its cap.
- **SC-005**: No telemetry event or entry contains an image or full sentence of captured text.
- **SC-006**: A report filed after a failing capture includes that capture's telemetry with nothing
  typed.
- **SC-007**: Filing a report takes < 30 s.
- **SC-008**: Online, a report reaches the server within 1 minute of saving.
- **SC-009**: A report filed offline arrives within 1 minute of the connection returning, with 0
  lost in 20 trials that include a force-quit.
- **SC-010**: After delivery, 0 report images remain on the phone.
- **SC-011**: 0 duplicates on the server across 20 sends whose confirmation was dropped.

## Assumptions

- Sole owner/developer; no consent UI (single-owner device).
- The server, its API, its retention and its authentication are specified separately; that spec
  amends constitution principle I where needed. Until it exists, FR-006's wired pull is the only
  route.
- Replaces the earlier debug-only timing log and records at least what it did.
- Telemetry is a separate store from reports because it is written automatically.
- A connection is normally available when a report is filed; offline staging covers gaps.
- The report list is available in every build (002 said it might be hidden in release builds).

## Platform Notes (iOS)

- Pull tools: `tools/pull_telemetry.sh` and `tools/pull_feedback.sh` (with `tools/backlog.py`)
  over USB via `xcrun devicectl`. `backlog/inbox/` may hold private images and is gitignored;
  `docs/backlog.md` is committed.
- Reports are stored in `Documents/Feedback/` (JSON plus images); "availability" is the Translation
  framework's language-pack status.
- Automatic delivery will need a background-capable upload so items send when the app isn't open;
  the choice belongs in the plan.
