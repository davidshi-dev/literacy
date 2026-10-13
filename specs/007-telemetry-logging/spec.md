# Spec 007: Telemetry

**Status**: Approved · Partly met (1 of 5 stories met). On-device telemetry is implemented; its
simulator checks are partly written. Delivery to the owner's server, the daily limits and the
"what is sent" screen are approved, not built.

The app records what it did on every capture (timings, outcomes, stats, errors and their details)
so problems can be diagnosed after the fact. Telemetry is sent on its own to the owner's server,
where the owner queries it, and is held on the phone only until the server confirms receipt. A
wired pull tool is the interim route.

**Decisions** (owner): a network connection is the normal case when sending, and being offline is
a temporary gap to ride out, not a mode to design for. The owner's server receives telemetry and
reports; the phone identifies itself with a per-install key, not an account. Every install sends
telemetry, always on, with no consent step and no off switch; the app states what is sent.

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

### Story 4: Telemetry arrives without pulling (P1) · Not met

The owner reads captures and errors from a computer, with the phone untouched.

- Recorded telemetry is sent to the owner's server automatically when the phone is online, in
  batches.
- When offline, unsent telemetry and reports stay on the phone, survive relaunch and force-quit, and
  are retried when the connection returns and when the app opens.
- Sending is idempotent: every telemetry entry and report has a stable id, and one sent twice arrives
  once.
- Unsent telemetry is never evicted; the storage cap counts and evicts only entries the server has
  confirmed. A build with no server set up sends nothing and keeps the usual cap on all telemetry.
- The server accepts a request only if it carries a valid install key; any other request is rejected
  and nothing is stored.
- Each install has a random id created on first launch and sent with everything; no account, name or
  device identifier is sent.
- The owner can list telemetry events and errors from a computer, filtered by time, install, stage
  and outcome, without touching the phone.
- The server deletes telemetry 90 days after receipt.
- The phone sends at most 1,000 telemetry entries per UTC day and holds the rest for the next day;
  the server enforces the same 1,000 per install as a backstop.
- Targets: online, telemetry is queryable on the server within 1 minute of recording, over 20
  trials; telemetry recorded offline arrives within 1 minute of the connection returning, with none
  lost in 20 trials that include a force-quit; no duplicate entries across 20 sends whose
  confirmation was dropped; 5 of 5 requests without a valid install key are rejected and store
  nothing; the phone sends no more than 1,000 entries in a UTC day, however many are recorded, and a
  server that is sent a 1,001st that day refuses it and keeps the first 1,000.

**Open:** the phone side and the Worker are built and their unit, Worker and simulator checks pass. Not done:
the deployed Worker with Grafana (the owner's one-time setup), the 1-minute and 20-trial targets against it, the
install id and 90-day retention checked live, and removing the wired pull.

### Story 5: See what is sent (P2) · Met

- A screen reachable in one tap from More says in plain words what telemetry sends (counts,
  timings, language ids, how the capture started, short error strings, the install id and app
  version), that it is always
  on, and that a report sends the capture showing when it is filed.
- Targets: every field the app sends is named on the screen (checked against the fields the app
  sends); the screen is readable at large Dynamic Type and every control has a VoiceOver label.

## Edge Cases

- Log grows between pulls or sends → capped; oldest sent entries dropped first.
- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- Telemetry write fails → the app carries on normally.
- No events yet → the tool says "no telemetry yet".
- Server unreachable for a long time → all unsent telemetry stays on the phone until sent.
- A batch the server rejects as malformed → set aside on the phone, recorded as an error entry, and
  never resent.
- The phone's clock is wrong → the server orders by its receipt time.
- The install key is replaced in a new build → older builds are rejected until updated.
- An install is over its daily limit → nothing is lost; the phone holds the rest until the next UTC day.

## Key Entities

- **Telemetry event**: one capture: timestamp, pair, per-step results, passage count, outcome.
- **Telemetry error entry**: timestamp, operation/stage, short message.
- **Telemetry snapshot**: the most recent events and errors as one-line summaries, for anything
  that wants to attach them.

## Assumptions

- Every install sends telemetry, the owner's and everyone else's. There is no account and no
  consent step; Story 5 says what is sent.
- Until delivery is built, the wired pull is the only route; the pull tools are removed once it is.
- Telemetry is a separate store from bug reports because it is written automatically.

## Platform Notes (iOS)

- Pull tool: `tools/pull_telemetry.sh` over USB via `xcrun devicectl`.
- "Availability" is the Translation framework's language-pack status.
- The server is a Cloudflare Worker with R2 storage and Analytics Engine, queried from Grafana. The
  install key is a build setting; the install id is created on first launch. Upload uses a
  background-capable session so items send when the app is not open.
