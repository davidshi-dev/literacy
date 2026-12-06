# Spec 007: Telemetry

**Status**: Approved · Partly met (6 of 7 stories met).

Telemetry is a small library. Code declares an event once, as a name and a few named values, and records it
at the place it happens. Recorded events are kept on the phone until the server confirms them, then stored
on the server where the owner queries them. The same mechanism records what a capture did, what
failed, how long each step took and which features are used, so a new thing to measure is one declaration.

**Decisions** (owner): a network connection is the normal case when sending, and being offline is a
temporary gap to ride out, not a mode to design for. The owner's server receives events; the phone
identifies itself with a per-install key, not an account. Every install sends telemetry, always on, with
no consent step and no off switch; the app states what is sent. The backend sits behind the server, never
in the app, and is replaceable without an app release. Events are declared with typed fields, not
free-form dictionaries.

## User Stories

### Story 1: Diagnose a bad capture after the fact (P1) · Met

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
- The owner reads the telemetry from the server (`tools/telemetry.py`), filterable by stage, outcome, install
  and time, with the phone untouched.
- Targets: every capture and handled error in a week appears in the server query with no gaps; a reported
  problem can be diagnosed from that query alone in under 5 minutes; no measurable latency is added to a capture.

**Open:** the no-latency, week and 5-minute targets are unmeasured.

### Story 2: Errors are never lost (P2) · Met

- An error event is recorded for every handled error or unexpected condition in a capture, a practice session or
  an alarm challenge: the operation or stage and the error's kind and code, never its description. A refused delivery's entry also names the route refused (telemetry or report) and the server's reason, which never echoes what was sent. Failing to save words or translations is an error event.
- Events are durable: a crash right after one keeps it.
- Events hold only counts, timings, ids, choices and the error's kind and code (a refused delivery adds its route and the server's reason), never images or captured text.

### Story 3: Judge whether a slow step earns its time (P2) · Met

- Every step records its duration, and the capture event records when the recognized passages were
  first shown and when the first translation was, so a step off the critical path still shows its cost.
- For each passage the re-read considered, the event records, as numbers only: not attempted (with the
  reason), unchanged, changed or kept-first; the confidence before and after; and the character counts
  before and after.
- There is no debug mode and no on-screen timing line: timings on the phone come from telemetry only (the
  capture event's times, the alarm's first-card time and the practice times as usage events).
- Targets: with 700 events stored, reading the 10 most recent takes at most 50 ms and never waits on
  pending writes on the UI thread.

**Open:** the 50 ms read is unmeasured.

### Story 4: Events arrive without pulling (P1) · Partly met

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
- Where the server stores accepted events can change with no app release and no change to an event declaration.
- The owner can list events, filtered by event name, field value, install and time, without touching the
  phone, and the server deletes events 90 days after receipt.
- Targets: online, an event is queryable within 1 minute of recording, over 20 trials; events recorded
  offline arrive within 1 minute of the connection returning with none lost in 20 trials that include a
  force-quit; no duplicates across 20 sends whose confirmation was dropped; 5 of 5 requests without a valid
  key are rejected and store nothing; the phone sends no more than 1,000 events in a UTC day.

Checked live 2026-11-20: a test batch sent with an install key was queryable by install, outcome and time
within 45 seconds, a resend stored 0 new, and `literacy-r2` has the rule `telemetry/` expire after 90 days.

**Open:** unmeasured live: the 1-minute target over 20 trials, the offline and force-quit trials, duplicates
when the confirmation is dropped, and 5 of 5 rejected keys. Also unexplained: two `DeliveryRejected 400`
errors from the owner's phone (2026-11-17 20:00 and 20:01 UTC). The error entry did not name the route or reason; it now does
(`DeliveryRejected 400 telemetry: <server reason>`), so the next refusal explains itself.

### Story 5: See what is sent (P2) · Met

- A screen reachable from About (More, then About, then What is sent) says in plain words what events send (their names, values,
  the install id and app version), that telemetry is always on, and that a report sends the capture
  showing when it is filed.
- The screen is built from the event declarations, so a new event or field appears on it with no other
  change.
- Targets: every declared event and field is named on the screen; the screen is readable at large
  Dynamic Type and every control has a VoiceOver label.

- Capture and error events keep their own types, because they carry lists and short text that
  declarations have no type for; the screen lists their fields from those types, and a test fails when the list and
  the types differ.

### Story 6: Record any event with named values (P1) · Met

The developer defines what to measure in one place and records it where it happens.

- An event is declared once: a name and a list of named fields, each a number, a flag, a choice (one of a
  declared list) or an id (at most 64 characters, a language or entry id). There is no free-text type;
  an error's message, the error's kind and code (for a refused delivery also its route and the server's reason), is the one text value.
- Recording is one call that names the event and gives its values; the time, install id and app version
  are added automatically.
- An event with a field its declaration lacks, a value of the wrong type or a choice not in its list is
  dropped whole, and an error event names the declaration and field.
- Recording never blocks, delays or fails the caller; its own failures are swallowed.
- Targets: recording one event adds under 1 ms on the calling thread; an event with an undeclared field or
  an over-long id is dropped in 100% of 100 trials.

### Story 7: Know which features are used (P2) · Met

The owner sees how often each action happens, per install and over time, with no content.

- Word sheet and speech: a word sheet opened, a word or passage spoken (word or passage), a passage
  merged, a passage split, a rejected passage accepted.
- To Learn list: a search run (with the result count), a filter applied (the familiarity), an entry
  opened, an entry deleted, a triage action taken (which one).
- Keyboard and settings: a keyboard session (suggestions shown and used), a language changed (the
  language ids), setup completed, the alarm's first card ready (milliseconds), practice timings (the first card ready; one summary per session of the cards moved on to and the slowest next card; one per submitted sentence with the comment's time, or "none" when the phone has no model), a report filed (its kind).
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

## Key Entities

- **Event declaration**: a usage event's name and typed fields; the single source for its recording, delivery
  validation and its lines on the "what is sent" screen.
- **Event**: one recording of a declared event: its values, time, install id, app version and a stable id.
- **Install id**: a random id created on first launch; identifies an install, not a person.

## Assumptions

- Every install sends telemetry, the owner's and everyone else's. There is no account and no consent
  step; Story 5 says what is sent.

## Platform Notes (iOS)

- The server is a Cloudflare Worker with R2 storage; the first backend is Analytics Engine, whose 20 text and
  20 number columns are filled from declared fields in declaration order. The
  install key is a build setting. Upload uses a background-capable session so events send when the app is
  not open.
