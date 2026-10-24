# Spec 007: Telemetry

**Status**: Approved · Partly met (0 of 7 stories met). Capture telemetry, delivery to the server and the
"what is sent" screen are built on dedicated types; the general event library and feature-usage events are not.

Telemetry is a small library. Code declares an event once, as a name and a few named values, and records it
at the place it happens. Recorded events are kept on the phone until the server confirms them, then stored
by a swappable backend where the owner queries them. The same mechanism records what a capture did, what
failed, how long each step took and which features are used, so a new thing to measure is one declaration.

**Decisions** (owner): a network connection is the normal case when sending, and being offline is a
temporary gap to ride out, not a mode to design for. The owner's server receives events; the phone
identifies itself with a per-install key, not an account. Every install sends telemetry, always on, with
no consent step and no off switch; the app states what is sent. The backend sits behind the server, never
in the app, and is replaceable without an app release. Events are declared with typed fields, not
free-form dictionaries.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Diagnose a bad capture after the fact (P1) · Partly met

Every capture silently records stage timings, language pair and failures, so the owner spots
patterns from the log without reproducing them.

- One event is recorded for every capture: language pair, passage count, how it started, and a result per
  step (recognize, re-read, availability with the status the system reported, engine, translate, crop,
  collect), each with outcome (succeeded / partial / failed / skipped / cancelled), end time and units
  done out of total. The overall outcome (succeeded / partial / noLearnableText / failed / cancelled /
  interrupted) is derived from the steps.
- The event includes collection: words collected and new.
- A capture is saved as in progress at start and after each step; one left in progress is marked
  `interrupted` on next launch and an event in progress is never sent. Closing the screen mid-capture is
  `cancelled`, not an error.
- Until automatic delivery is verified, a tool copies all telemetry off the phone over a wired connection
  without foregrounding the app and prints a summary, filterable by stage, outcome and time.
- Targets: every capture and handled error in a week appears with no gaps; a reported problem can be
  diagnosed from the log alone in under 5 minutes; no measurable latency is added to a capture.

**Open:** built and unit-tested on a dedicated capture type, not yet on the event library. The pull tool's
simulator checks, and the no-latency, week and 5-minute targets, are not written or measured.

### Story 2: Errors are never lost (P2) · Partly met

- An error event is recorded for every handled error or unexpected condition in the pipeline: the
  operation or stage and a short message. Failing to save words or translations is an error event.
- Events are durable: a crash right after one keeps it.
- Events hold only counts, timings, ids, choices and short error strings, never images or captured text.

**Open:** met by unit tests and a simulator scan on the capture types; the failing-to-save entry's
simulator check is not written.

### Story 3: Judge whether a slow step earns its time (P2) · Partly met

- Every step records its duration, and the capture event records when the recognized passages were
  first shown and when the first translation was, so a step off the critical path still shows its cost.
- For each passage the re-read considered, the event records, as numbers only: not attempted (with the
  reason), unchanged, changed or kept-first; the confidence before and after; and the character counts
  before and after.
- **Debug mode** (More → Debug mode, off by default, every build) gates the on-screen timing line and
  the translation benchmark in Setup; benchmark results are recorded as events.
- Targets: with 700 events stored, reading the 10 most recent takes at most 50 ms and never waits on
  pending writes on the UI thread.

**Open:** built and unit-tested; the simulator checks, including the debug-mode toggle and the 50 ms
read, are not written or measured.

### Story 4: Events arrive without pulling, in any backend (P1) · Partly met

The owner reads events from a computer with the phone untouched.

- Recorded events are sent to the server automatically when the phone is online, in batches, with no more
  than 1,000 per UTC day; the server enforces the same 1,000 per install and refuses the rest, which the
  phone holds for the next day.
- When offline, unsent events stay on the phone, survive relaunch and force-quit, and are retried when
  the connection returns and when the app opens; unsent events are never evicted.
- Sending is idempotent: every event has a stable id, and one sent twice arrives once.
- A build with no server set up sends nothing and keeps the usual cap on all stored events.
- The server accepts a request only with a valid install key; any other request is rejected and
  nothing is stored.
- Each install has a random id created on first launch and sent with every event; no account, name or
  device identifier is sent.
- The server hands each accepted event to one storage backend through one interface; replacing the
  backend changes no app code and no event declaration.
- The owner can list events, filtered by event name, field value, install and time, without touching the
  phone, and the server deletes events 90 days after receipt.
- Targets: online, an event is queryable within 1 minute of recording, over 20 trials; events recorded
  offline arrive within 1 minute of the connection returning with none lost in 20 trials that include a
  force-quit; no duplicates across 20 sends whose confirmation was dropped; 5 of 5 requests without a valid
  key are rejected and store nothing; the phone sends no more than 1,000 events in a UTC day.

**Open:** the phone side, the Worker and the first backend are built; their unit, Worker and simulator checks
pass. Not done: the live 1-minute and 20-trial targets, the 90-day retention checked live, a second
backend proving the interface, and removing the wired pull.

### Story 5: See what is sent (P2) · Partly met

- A screen reachable in one tap from More says in plain words what events send (their names, values,
  the install id and app version), that telemetry is always on, and that a report sends the capture
  showing when it is filed.
- The screen is built from the event declarations, so a new event or field appears on it with no other
  change.
- Targets: every declared event and field is named on the screen; the screen is readable at large
  Dynamic Type and every control has a VoiceOver label.

**Open:** the screen and its field check pass on the capture types; building it from declarations needs
the event library.

### Story 6: Record any event with named values (P1) · Not met

The developer defines what to measure in one place and records it where it happens.

- An event is declared once: a name and a list of named fields, each a number, a flag, a choice (one of a
  declared list) or an id (at most 64 characters, a language or entry id). There is no free-text type;
  an error's message, cut at 200 characters, is the one text value.
- Recording is one call that names the event and gives its values; the time, install id and app version
  are added automatically.
- An event with a field its declaration lacks, a value of the wrong type or a choice not in its list is
  dropped whole, and an error event names the declaration and field.
- Recording never blocks, delays or fails the caller; its own failures are swallowed.
- Targets: recording one event adds under 1 ms on the calling thread; an event with an undeclared field or
  an over-long id is dropped in 100% of 100 trials.

### Story 7: Know which features are used (P2) · Not met

The owner sees how often each action happens, per install and over time, with no content.

- Word sheet and speech: a word sheet opened, a word or passage spoken (word or passage), a passage
  merged, a passage split, a rejected passage accepted.
- To Learn list: a search run (with the result count), a filter applied (the familiarity), an entry
  opened, an entry deleted, a triage action taken (which one).
- Keyboard and settings: a keyboard session (suggestions shown and used), a language changed (the
  language ids), setup completed, debug mode toggled (on or off), a report filed (its kind).
- Each carries only counts, choices, flags and ids, never a word, a passage or typed text.
- Targets: each listed action, performed once in a simulator flow, produces exactly one event of that
  name (yes/no).

## Edge Cases

- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- No events yet → the tool says "no telemetry yet".
- A batch the server rejects as malformed → set aside on the phone, recorded as an error event, and
  never resent.
- The phone's clock is wrong → the server orders by its receipt time.
- The install key is replaced in a new build → older builds are rejected until updated.
- A backend is replaced → events already stored stay where they are; new ones go to the new backend.

## Key Entities

- **Event declaration**: a name and its typed fields; the single source for recording, delivery
  validation and the "what is sent" screen.
- **Event**: one recording of a declared event: its values, time, install id, app version and a stable id.
- **Install id**: a random id created on first launch; identifies an install, not a person.
- **Backend**: where the server stores accepted events and answers the owner's queries.

## Assumptions

- Every install sends telemetry, the owner's and everyone else's. There is no account and no consent
  step; Story 5 says what is sent.
- Until delivery is verified, the wired pull is the only route; the pull tools are removed once it is.
- The capture and error events of Stories 1 and 2 are declarations of the library once it exists; their
  stored form and delivery are the library's.

## Platform Notes (iOS)

- Pull tool: `tools/pull_telemetry.sh` over USB via `xcrun devicectl`.
- The server is a Cloudflare Worker with R2 storage; the first backend is Analytics Engine, whose 20 text and
  20 number columns are filled from declared fields in declaration order. ClickHouse (columns) and
  InfluxDB (choices and ids as tags, numbers and flags as fields) are the intended second backends. The
  install key is a build setting. Upload uses a background-capable session so events send when the app is
  not open.
