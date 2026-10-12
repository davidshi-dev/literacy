# Spec 007: Telemetry

**Status**: Approved · Partly met (0 of 4 stories met). On-device telemetry is implemented; its
simulator checks are partly written. Automatic delivery is Draft, awaiting owner approval and the
server spec.

The app records what it did on every capture (timings, outcomes, stats, errors and their details)
so problems can be diagnosed after the fact. Telemetry is held on the phone only until it reaches
the owner: automatically when the phone is online, staged on the phone until then. A wired pull
tool is the interim route.

**Decisions** (owner): a network connection is the normal case when sending, and being offline is
a temporary gap to ride out, not a mode to design for.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Diagnose a bad capture after the fact (P1) · Partly met

Every capture silently records stage timings, language pair and failures, so the owner spots
patterns from the log without reproducing them.

- An event is recorded for every capture: timestamp, language pair, passage count, and a result per
  step (recognize, availability with the status the system reported, translate, crop, collect), each
  with outcome (succeeded / partial / failed / skipped / cancelled), end time and units done out of
  total. The overall outcome (succeeded / partial / noLearnableText / failed / cancelled /
  interrupted) is derived from the steps.
- The event includes collection: crop and collect results, words collected and new.
- A capture is saved as in progress at start and after each step; one left in progress is marked
  `interrupted` on next launch. Closing the screen mid-capture is `cancelled`, not an error.
- Recording never blocks, delays or fails a capture; its own failures are swallowed.
- Until automatic delivery exists, a tool copies all telemetry off the phone over a wired connection
  without foregrounding the app and prints a summary. The pulled output is structured: filterable by
  stage, outcome and time.
- Storage is capped by count per kind, oldest evicted first, while the app is open and idle, never
  while recording.
- Targets: a week's pull contains every capture and handled error with no gaps; a reported problem
  can be diagnosed from the pull alone in under 5 minutes; no measurable latency is added to a
  capture; storage never exceeds its cap.

**Open:** the event, collection data, in-progress marking and cap are met by unit tests; the pull
tool and structured output are built, with their simulator checks not written. The no-latency, week
and 5-minute targets are open.

### Story 2: Errors are never lost (P2) · Partly met

Caught errors, impossible states and stages that never finish are written durably with what the app
was doing.

- An error entry is recorded for every handled error or unexpected condition in the pipeline:
  operation/stage and a short message. Failing to save words or translations is an error entry.
- Telemetry is durable: a crash right after an event keeps it.
- Telemetry holds only counts, timings, language ids and short error strings, with no images and no
  full sentences of captured text.

**Open:** the error entries, durability and no-text rule are met (the types cannot hold text; a
simulator scan confirms no image or sentence is stored). The failing-to-save entry is built, its
simulator check not written.

### Story 3: Judge whether a slow step earns its time (P2) · Partly met

Each step's cost and what it changed are in the log, so the owner keeps, tightens or drops it from
data.

- Every step records its duration (not only its end time), and the event records when the
  recognized passages were first shown, so a step off the critical path still shows what it cost.
- For each passage the re-read considered, the event records, as numbers only: not attempted (with
  the reason), unchanged, changed or kept-first because a guard refused it; the confidence before and
  after; and the character counts before and after.
- Reading the most recent events for a report reads only the newest files by file date, off the UI
  thread, and never waits on pending writes on it. With 700 events stored, reading the 10 most recent
  takes at most 50 ms and decodes at most 10 files.
- **Debug mode** (More → Debug mode, off by default, every build) gates the on-screen timing line and
  the translation benchmark in Setup; benchmark results go to telemetry.

**Open:** built and unit-tested; the simulator checks, including the debug-mode toggle and the 50 ms
read, are not written or measured.

### Story 4: Telemetry reaches the owner automatically (P2) · Not met

- Recorded telemetry is sent to the owner's server automatically when the phone is online.
- When offline, unsent telemetry stays on the phone, survives relaunch and force-quit, and is
  retried when the connection returns and when the app opens.
- Sending is idempotent: an entry sent twice arrives once.
- Targets: online, telemetry arrives within 1 minute of recording; telemetry recorded offline arrives
  within 1 minute of the connection returning, with none lost in 20 trials that include a force-quit
  (within the storage cap); no duplicates across 20 sends whose confirmation was dropped.

## Edge Cases

- Log grows between pulls or sends → capped; oldest dropped first.
- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- Telemetry write fails → the app carries on normally.
- No events yet → the tool says "no telemetry yet".
- Server unreachable for a long time → telemetry stays within its cap.

## Key Entities

- **Telemetry event**: one capture: timestamp, pair, per-step results, passage count, outcome.
- **Telemetry error entry**: timestamp, operation/stage, short message.
- **Telemetry snapshot**: the most recent events and errors as one-line summaries, for anything
  that wants to attach them.

## Assumptions

- Sole owner/developer; no consent UI.
- The server, its API, retention and authentication are specified separately, and that spec
  amends constitution principle I where needed. Until then the wired pull is the only route.
- Telemetry is a separate store from bug reports because it is written automatically.

## Platform Notes (iOS)

- Pull tool: `tools/pull_telemetry.sh` over USB via `xcrun devicectl`.
- "Availability" is the Translation framework's language-pack status.
- Automatic delivery needs a background-capable upload so telemetry sends when the app isn't open.
