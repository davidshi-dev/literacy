# Feature Specification: On-Device Telemetry & Diagnostic Logging

**Feature Branch**: `007-telemetry-logging`

**Created**: 2026-09-28

**Status**: Draft

**Input**: User description: "On-device logging and telemetry so I can diagnose problems after
switching my iPhone to Chinese and using Screenshot Translate a lot more. I want bug reports/logs
and telemetry metrics (e.g. capture latency, recognition/translation timings and failures,
language used, crash-adjacent errors) captured on-device for now, since there is no server yet. I
want to be able to plug the iPhone in and pull these logs/metrics next time to diagnose issues.
This should be built to later point at a server that receives metrics and bug reports once I set
one up, but for now everything stays on-device (similar to how the existing in-app
feedback/backlog pull mechanism works via tools/pull_feedback.sh)."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Diagnose a bad capture after the fact (Priority: P1)

While using literacy day to day (now much more often, on a Chinese-language phone), every capture
silently records what happened: how long each stage took, which language pair was used, whether
recognition or translation failed, and any handled error. The owner doesn't have to do anything in
the moment. Later, they plug the iPhone into their Mac and pull a structured log covering recent
activity, so they can see patterns (e.g. "translation times out on the Contacts app", "recognition
returns zero passages when the phone is in Chinese") without having to reproduce the problem live
or read timings off the screen.

**Why this priority**: This is the whole point of the feature — without it, "plug in and diagnose"
isn't possible. It delivers value the moment a single event is recorded and pullable.

**Independent Test**: Use the app to trigger a capture, connect the iPhone, run the pull tool, and
confirm an event for that capture appears with its timings, language pair, and outcome.

**Acceptance Scenarios**:

1. **Given** the owner triggers a screenshot capture, **When** the capture pipeline runs (recognize
   → translate → display), **Then** a telemetry event is recorded on-device with per-stage timings,
   the learning/native language pair, the number of passages, and success/failure per stage.
2. **Given** a capture fails partway (e.g. translation throws, recognition returns nothing),
   **When** the failure happens, **Then** a telemetry event records the failure, which stage it
   happened in, and enough detail to identify the cause, without crashing or blocking the UI.
3. **Given** the owner has used the app for a while, **When** they connect the iPhone and run the
   pull tool, **Then** they receive the accumulated telemetry events and diagnostic log entries in
   a form they can read and search on their Mac.

---

### User Story 2 - Capture a bug report with technical context attached (Priority: P2)

The existing in-app feedback form (spec 002) lets the owner file a bug with a description. Today it
captures the current screen, app version, and a one-line timing string typed from whatever's
visible. With telemetry running continuously, filing a bug instead attaches the recent telemetry
history (the last N events, or the last few minutes) automatically, so the owner doesn't have to
remember or transcribe timings — the report already has the technical trail leading up to the
problem.

**Why this priority**: This connects the new always-on telemetry to the existing report workflow,
turning "I don't know why this failed" into "here's what happened right before I tapped Report".
It's high value but depends on User Story 1 existing first.

**Independent Test**: Trigger a few captures (including one that fails), then file a bug report;
confirm the saved report includes the recent telemetry events, and that they are visible in the
pulled backlog alongside the report.

**Acceptance Scenarios**:

1. **Given** telemetry has recorded recent events, **When** the owner files a bug or feature report,
   **Then** the report is saved with the recent telemetry events attached (replacing the old
   free-text timings line).
2. **Given** a filed report with attached telemetry, **When** the owner pulls feedback with the
   existing tool, **Then** the telemetry events for that report are readable in the pulled output.

---

### User Story 3 - Crash-adjacent errors are never silently lost (Priority: P2)

Unhandled or unusual conditions (a caught top-level error, an assertion-like state, a stage that
never completes) are recorded as their own telemetry entries with enough context to know what the
app was doing, even if the owner never notices anything wrong in the moment. These survive app
relaunch (they aren't just in-memory) so a hard crash right after doesn't lose the lead-up.

**Why this priority**: Crash-adjacent issues are the hardest to reproduce and the most valuable to
have a trail for, but they're rarer than routine captures, so this rides on top of Users Story 1's
plumbing.

**Independent Test**: Force a known error condition (e.g. simulate a translation failure or an
unexpected pipeline state), relaunch the app, pull the log, and confirm the error entry is present
with a timestamp, the stage/operation involved, and diagnostic details.

**Acceptance Scenarios**:

1. **Given** an unexpected/handled error occurs anywhere in the capture pipeline, **When** it is
   caught, **Then** a telemetry error entry is written to disk before the app continues, and it
   is not lost if the app is subsequently force-quit.
2. **Given** logged error entries exist, **When** the owner pulls the log, **Then** each entry
   shows what operation was in progress and identifying details (without including the screenshot
   image or any full-sentence Chinese text captured on-screen, to keep the log small and private).

---

### Edge Cases

- What happens when the on-device log grows very large between pulls (weeks of heavy use)? The
  system MUST cap total on-device storage and drop the oldest events first, rather than growing
  unbounded or failing to write new events.
- What happens if the pull tool runs while the app is actively writing (mid-capture)? The pull
  MUST return a consistent snapshot; it must not corrupt or block the on-device log.
- What happens when telemetry itself fails to write (e.g. disk full, permissions)? The app MUST
  continue working normally; a telemetry failure must never block or crash the core translate
  flow.
- What happens the first time this ships, before any events exist? The pull tool MUST report
  "no telemetry yet" rather than erroring.
- What happens when a future server becomes available? Pulling and applying stays possible exactly
  as today; sending to a server is an additive path, not a replacement, and nothing about the
  on-device format should need to change to support it later.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST record a telemetry event for every screenshot capture attempt,
  covering: timestamp, the learning/native language pair in use, passage count, and a result per
  step — recognize, availability (with the status the system reported), translate, crop and
  collect — each with its outcome (succeeded / partial / failed / skipped / cancelled), when it
  ended, and how many units it handled out of how many (passages translated, crops made, words
  collected). An overall outcome (succeeded / partial / noLearnableText / failed / cancelled /
  interrupted) is derived from the steps. *(Revised 2026-09-29: one overall result was not enough.)*
- **FR-002**: The system MUST record a telemetry error entry whenever a handled error or unexpected
  condition occurs in the capture pipeline, including the operation/stage and a short diagnostic
  message, without needing the owner to be looking at the screen when it happens.
- **FR-003**: Telemetry MUST be written to durable on-device storage (not memory-only) so that a
  crash or force-quit immediately after an event does not lose it.
- **FR-004**: Telemetry writes MUST NOT block, delay, or fail the user-facing capture/translate flow;
  a failure to write telemetry MUST be swallowed rather than surfaced as an app error.
- **FR-005**: The system MUST NOT include full captured screenshots, cropped word images, or
  full-sentence recognized/translated Chinese or English text in telemetry events — only counts,
  timings, language identifiers, and short technical error strings. (Distinct from spec 002's
  feedback reports, which may still attach a screen image when the owner explicitly opts in.)
- **FR-006**: The system MUST provide a way to pull all on-device telemetry and diagnostic log
  entries off the iPhone over a wired connection, without the app needing to be foregrounded during
  the pull, following the same USB/`devicectl` pull pattern already used for feedback and debug
  diagnostics.
- **FR-007**: The system MUST bound on-device telemetry storage (by count, per kind) and evict the
  oldest entries first. Eviction MUST run while the app is open and not capturing — on opening,
  periodically, and after a capture closes — never as part of recording a capture, so cleanup
  never lags a capture. *(Revised 2026-09-29.)*
- **FR-008**: Filing an in-app bug/feature report (spec 002) MUST attach the recent telemetry
  history at the time of filing, replacing today's manually-typed timings string.
- **FR-009**: The pulled telemetry output MUST be in a structured, greppable/parseable form (not a
  single unstructured free-text blob), so the owner can filter by stage, outcome, or time range
  when diagnosing.
- **FR-010**: The telemetry write path MUST be structured so that, when a remote collection server
  exists in the future, events already on disk can be forwarded to it without changing how or what
  is recorded on-device; this feature MUST NOT implement any network transmission itself.
- **FR-011**: The system MUST continue recording telemetry when the learning or native language is
  changed, tagging events with the active language pair, so cross-language comparisons (e.g. before
  vs. after switching the phone to Chinese) are possible from the pulled data alone.

- **FR-012**: Auto-collect (spec 003) MUST be part of the capture event: the crop and collect
  steps' results, and how many words were collected and how many were new. A failure to save
  collected words or their translations MUST be recorded as an error entry.
- **FR-013**: A capture MUST be saved as in progress when it starts and after each step, so the
  app being killed mid-capture leaves a trail; on the next launch such a capture is marked
  `interrupted`. Closing the screen mid-capture is recorded as `cancelled`, not as an error.
- **FR-014**: A **Debug mode** setting (More → Debug mode, off by default, in every build) MUST
  control the timing line on the translated screen and the translation benchmark in Setup; neither
  shows unless it is on. Benchmark results MUST be saved to telemetry so the pull tool returns them.

### Key Entities

- **Telemetry Event**: One capture attempt's record — timestamp, language pair, per-stage timings,
  passage count, per-stage outcome. Written once per capture.
- **Telemetry Error Entry**: One handled error or unexpected condition — timestamp, operation/stage,
  short diagnostic message. Written whenever caught.
- **Telemetry snapshot (attached to a Feedback Report)**: The recent events/errors bundled into a
  bug/feature report at the moment it's filed, replacing the free-text timings field from spec 002.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After a week of normal use, connecting the iPhone and pulling telemetry surfaces
  every capture and every handled error that occurred that week, with no gaps.
- **SC-002**: Diagnosing a specific reported problem (e.g. "translation is slow on Chinese-language
  phone") from the pulled telemetry alone takes the owner under 5 minutes, without needing to
  reproduce the issue live.
- **SC-003**: Telemetry recording adds no perceptible latency to the capture-to-translated-view
  flow (no measurable regression against spec 001's SC-001 timings).
- **SC-004**: On-device telemetry storage never exceeds its defined cap regardless of how long the
  owner goes between pulls.
- **SC-005**: Zero telemetry events or error entries contain screenshot images, cropped word images,
  or full recognized/translated sentence text.
- **SC-006**: A bug report filed after a failing capture includes that capture's telemetry without
  the owner typing anything technical.

## Assumptions

- The owner is the sole user and developer; "pull telemetry" means a wired connection to their own
  Mac, mirroring the existing `tools/pull_feedback.sh` / `tools/pull_diagnostics.sh` pattern — no
  remote/cloud transport is in scope for this feature.
- No privacy/consent UI is required (single-owner device), but the content restriction in FR-005
  still applies so the log stays small and doesn't duplicate sensitive on-screen text.
- The existing DEBUG-only `Diagnostics.swift` timing log is superseded/absorbed by this feature's
  structured telemetry; it does not need to keep existing as a separate mechanism, but this feature
  must at least match what it already records (capture timings, translation benchmark) plus the new
  language, outcome, and error data.
- A future remote server for metrics/bug reports is out of scope to build here; this feature only
  needs to avoid choices that would make adding that later harder (FR-010).
- "Telemetry" here covers usage/performance/error metrics; it is a superset in spirit of spec 002's
  feedback reports but a separate on-disk store, since it is written automatically rather than by
  owner action.
