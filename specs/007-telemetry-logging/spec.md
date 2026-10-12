# Spec 007: Telemetry

**Status**: On-device telemetry (FR-001–FR-014) implemented; Sim checklist partly automated (`quickstart.md`). FR-023–FR-025
and SC-012 are planned (owner-approved, not built). Delivery to the server (FR-020–FR-022,
FR-026–FR-030, SC-008, SC-009, SC-011, SC-013) is approved, not built.

The app records what it did on every capture (timings, outcomes, stats, errors and their details)
so problems can be diagnosed after the fact. Telemetry is sent on its own to the owner's server,
where the owner queries it, and is held on the phone only until the server confirms receipt. A
wired pull tool is the interim route.

**Decisions** (owner): a network connection is the normal case when sending, and being offline is
a temporary gap to ride out, not a mode to design for. The owner's server receives telemetry and
reports (006-error-and-feature-reports); the phone identifies itself with a per-install key, not
an account.

## User Stories

- **US1 (P1) Diagnose a bad capture after the fact**: FR-001, FR-004, FR-006, FR-009–FR-013. Every
  capture silently records stage timings, language pair and failures, so the owner spots patterns
  from the log without reproducing them.
- **US3 (P2) Crash-adjacent errors are never lost**: FR-002, FR-003, FR-005. Caught errors,
  impossible states and stages that never finish are written durably with what the app was doing.
- **US4 (P2) Judge whether a slow step earns its time**: FR-024, FR-025. Each step's cost and what
  it changed are in the log, so the owner keeps, tightens or drops it from data.
- **US5 (P1) Telemetry arrives without pulling**: FR-020–FR-022, FR-026–FR-030. The owner reads
  captures and errors from a computer, with the phone untouched.

## Edge Cases

- Log grows between pulls or sends → capped, oldest sent entries dropped first (FR-007, FR-030).
- Pull during a write → consistent snapshot; never corrupts or blocks the log.
- Telemetry write fails → the app carries on normally.
- No events yet → the tool says "no telemetry yet".
- Server unreachable for a long time → all unsent telemetry stays on the phone until sent (FR-030).
- The phone's clock is wrong → the server orders by its receipt time.
- The install key is replaced in a new build → older builds are rejected until updated.

## Requirements

| ID | Requirement | Status |
|---|---|---|
| FR-001 | Record an event for every capture: timestamp, language pair, passage count, and a result per step (recognize, availability with the status the system reported, translate, crop, collect), each with outcome (succeeded / partial / failed / skipped / cancelled), end time and units done out of total. The overall outcome (succeeded / partial / noLearnableText / failed / cancelled / interrupted) is derived from the steps. | Met |
| FR-002 | Record an error entry for every handled error or unexpected condition in the pipeline: operation/stage and a short message. | Met |
| FR-003 | Telemetry is durable; a crash right after an event keeps it. | Met |
| FR-004 | Recording and delivery never block, delay or fail a capture; their own failures are swallowed. | Met; latency open (D5) |
| FR-005 | Telemetry holds only counts, timings, language ids and short error strings, with no images and no full sentences of captured text. | Met (types cannot hold text) |
| FR-006 | Until automatic delivery exists, a tool copies all telemetry off the phone over a wired connection without foregrounding the app and prints a summary. | Built (D1) |
| FR-007 | Storage is capped by count per kind, oldest evicted first, while the app is open and idle, never while recording. | Met |
| FR-009 | Pulled output is structured: filterable by stage, outcome and time. | Built (D1) |
| FR-010 | The event includes collection: crop and collect results, words collected and new. | Met |
| FR-011 | Every event carries the active language pair. | Met |
| FR-012 | Failing to save words or translations is an error entry. | Built (D3) |
| FR-013 | A capture is saved as in progress at start and after each step; one left in progress is marked `interrupted` on next launch. Closing the screen mid-capture is `cancelled`, not an error. | Met; Built (D7, D8) |
| FR-014 | **Debug mode** (More → Debug mode, off by default, every build) gates the on-screen timing line and the translation benchmark in Setup; benchmark results go to telemetry. | Built (D9) |
| FR-020 | Recorded telemetry is sent to the owner's server automatically when the phone is online, in batches. | Approved, not built |
| FR-021 | When offline, unsent telemetry and reports stay on the phone, survive relaunch and force-quit, and are retried when the connection returns and when the app opens. | Approved, not built |
| FR-022 | Sending is idempotent: every telemetry entry and report has a stable id, and one sent twice arrives once. | Approved, not built |
| FR-023 | Reading the most recent events for a report reads only the newest files by file date, off the UI thread, and never waits on pending writes on it. | Planned (D12) |
| FR-024 | Every step records its duration (not only its end time), and the event records when the recognized passages were first shown, so a step that runs off the critical path still shows what it cost. | Planned (D13) |
| FR-025 | For each passage the re-read considered, the event records, as numbers only: not attempted (with the reason), unchanged, changed or kept-first because a guard refused it; the confidence before and after; and the character counts before and after. | Planned (D13) |
| FR-026 | The server accepts a request only if it carries a valid install key; any other request is rejected and nothing is stored. | Approved, not built |
| FR-027 | Each install has a random id created on first launch and sent with everything; no account, name or device identifier is sent. | Approved, not built |
| FR-028 | The owner can list telemetry events and errors from a computer, filtered by time, install, stage and outcome, without touching the phone. | Approved, not built |
| FR-029 | The server deletes telemetry 90 days after receipt. | Approved, not built |
| FR-030 | Unsent telemetry is never evicted; the FR-007 cap counts and evicts only entries the server has confirmed. | Approved, not built |

### Key Entities

- **Telemetry Event**: one capture: timestamp, pair, per-step results, passage count, outcome.
- **Telemetry Error Entry**: timestamp, operation/stage, short message.
- **Telemetry snapshot**: the most recent events and errors as one-line summaries, for anything
  that wants to attach them.

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | A week's pull contains every capture and handled error, with no gaps. | Open |
| SC-002 | A reported problem can be diagnosed from the pull alone in < 5 minutes. | Open |
| SC-003 | No measurable latency added to a capture. | Open (D5) |
| SC-004 | Storage never exceeds its cap. | Met |
| SC-005 | No event or entry contains an image or full sentence of captured text. | Met (D6) |
| SC-008 | Online, telemetry is queryable on the server within 1 minute of recording, over 20 trials. | Approved, not built |
| SC-009 | Telemetry recorded offline arrives within 1 minute of the connection returning, with 0 lost in 20 trials that include a force-quit. | Approved, not built |
| SC-011 | 0 duplicate entries on the server across 20 sends whose confirmation was dropped. | Approved, not built |
| SC-012 | With 700 events stored, reading the 10 most recent takes ≤ 50 ms and decodes at most 10 files (yes/no). | Planned (D12), unmeasured |
| SC-013 | 5 of 5 requests without a valid install key are rejected and store nothing. | Approved, not built |

## Assumptions

- Sole owner/developer; no consent UI.
- Until FR-020 is built, the wired pull is the only route; the pull tools are removed once it is.
- Telemetry is a separate store from bug reports because it is written automatically.

## Platform Notes (iOS)

- Pull tool: `tools/pull_telemetry.sh` over USB via `xcrun devicectl`.
- "Availability" is the Translation framework's language-pack status.
- The server is a Cloudflare Worker with R2 storage. The install key is a build setting; the
  install id is created on first launch. Upload uses a background-capable session so items send
  when the app is not open.
