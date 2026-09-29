# Research: On-Device Telemetry & Diagnostic Logging

## R1 — Store shape: one JSON file per entry vs. an append-only log

**Decision**: reuse the `FeedbackStore` shape exactly — one small JSON file per event/error under
`Documents/Telemetry/`, named `<uuid>.json`, no attachments. `TelemetryStore.all()` lists and
decodes them; `TelemetryStore.recent(_:)` returns the newest N for attaching to a Feedback report.

**Rationale**: `FeedbackStore` already solves "durable, crash-safe, pullable via `devicectl`,
readable off-device" (US4). A per-file write is a single atomic `Data.write(options:.atomic)`
— no partial-write risk from a shared log file being appended to mid-capture, which matters because
FR-003 requires surviving a crash right after the event and the edge case requires the pull tool to
see a consistent snapshot even mid-write. `Diagnostics.append`'s single growing `diagnostics.log`
file does not give atomicity per entry and has no cap (edge case: unbounded growth).

**Alternatives**: a single append-only `.log` file (rejected: no atomic per-entry write, harder to
cap by evicting the oldest *entries* rather than truncating bytes); SQLite/SwiftData (rejected:
constitution III keeps LiteracyKit's storage simple/file-based where SwiftData isn't already
justified — the reports' precedent (US4) is files, and telemetry has no need for queries beyond "recent N"
and "all").

## R2 — Bounding storage (FR-007)

**Decision**: cap by count, not age — `TelemetryStore` keeps at most 500 events and 200 errors
(separate counters; errors are rarer and worth keeping longer between pulls). On `add`, if the
folder holds more than the cap for that kind, delete the oldest (by `createdAt`, read from the
already-decoded list) until back at the cap. This bounds worst-case disk to a small, fixed number
of tiny JSON files regardless of how long the owner goes between pulls (edge case in spec).

**Rationale**: count is simpler to reason about and test than a time window, and directly bounds
storage (SC-004) without a background sweep — eviction happens inline on write, same as
`FeedbackStore.applyPulledManifest` does its cleanup inline. 500 events covers roughly a week of
heavy real-device use (the owner's stated new pattern) at well under 1 MB total (each event is a
few hundred bytes of JSON).

**Alternatives**: age-based (e.g. "keep 30 days") — rejected because a burst of heavy use (exactly
the scenario motivating this feature) could still grow unbounded within the window; a fixed byte
budget — rejected as harder to keep predictable across JSON's variable-length fields (error
messages).

## R3 — Where the event is written (pipeline vs. view model)

**Decision**: `CapturePipeline` stays focused on stage timings via its existing `report` callback
and gains a second callback, `onError: @Sendable (Stage, Error) -> Void`, fired from its single
`catch` right before re-throwing. `CaptureViewModel.load()` — which already assembles the full
picture (stage laps, passage count, language pair is known to `AppServices`) — is what actually
constructs and writes the `TelemetryEvent`/`TelemetryErrorEntry`, replacing its `Diagnostics.append`
call in the existing `defer` block.

**Rationale**: `CapturePipeline` is a LiteracyKit type that doesn't know the active language pair's
display identity or hold a `TelemetryStore` reference (constitution III: UI-adjacent wiring stays
in the app target; the pipeline stays a pure recognize→translate stream). `CaptureViewModel`
already has a `defer` block computing exactly this data (`App/Overlay/CaptureViewModel.swift:40-51`)
— extending it is the smallest change, and per-stage failure detail (FR-002) comes from the new
`onError` hook rather than parsing `error.localizedDescription` after the fact.

**Alternatives**: writing inside `CapturePipeline` itself — rejected, would require injecting a
store/language-pair into a package that currently has neither, widening its surface for one
call site.

## R4 — Content restriction enforcement (FR-005)

**Decision**: `TelemetryEvent`/`TelemetryErrorEntry` are structs whose only string-typed fields are
a `stage` enum raw value, a `languagePairID` (e.g. `"zh-Hans>en"`, an id not display text), and — for
errors only — `message: String` capped at 200 characters and built from `String(describing: error)`
/ a fixed short literal, never from passage or recognized text. There is no field on either type
that *could* hold a passage's `.text`, a crop, or a screenshot — the types are constructed without
ever being passed a `Passage` or `CGImage`, so the restriction is structural, not a filtering step
that could be forgotten.

**Rationale**: FR-005 and SC-005 ask for a guarantee, not a best effort. Making it a type-level
impossibility (the constructor never accepts passage/image data) is stronger than "remember not to
log the text" and matches how `FeedbackStore`'s image attachment is opt-in and separate rather than
mixed into the same struct.

**Alternatives**: a general-purpose `[String: String]` metadata bag (rejected: nothing stops a
future call site from putting passage text in it — fails the "structural" bar).

## R5 — Relationship to `Diagnostics.swift` and the translation benchmark

**Decision**: `TelemetryEvent` fully supersedes `Diagnostics.append("capture " + timings)`
(`App/Overlay/CaptureViewModel.swift:49`) and `App/Diagnostics.swift` is deleted. The two benchmark
call sites (`App/LiteracyApp.swift:31`, `App/Setup/SetupView.swift:46`,
`Diagnostics.append("benchmark\n" + ...)`) are left as `os.Logger` output only (they already log
there too) — the one-time startup/setup translation benchmark is a developer-facing warm-up
measurement, not a per-capture event or error, and doesn't fit `TelemetryEvent`'s shape. It's out of
this feature's scope per the constitution's "one channel at a time" (V); if the owner wants it
pullable later, that's a one-line addition once `TelemetryStore` exists, not a blocker now.

**Rationale**: keeps one store instead of two competing pullable logs (Assumptions: "existing
DEBUG-only Diagnostics.swift ... is superseded"). Avoids scope creep into a new "benchmark event"
type the spec never asked for.

**Alternatives**: keep `Diagnostics.swift` running in parallel — rejected, directly contradicts the
Assumptions section and would leave two pull tools reporting overlapping capture timings.

## R6 — Feedback report attachment (FR-008, User Story 2)

**Decision**: `FeedbackReport.timings: String?` becomes `FeedbackReport.telemetry:
[TelemetrySnapshotEntry]?`, a small Codable projection of `TelemetryEvent`/`TelemetryErrorEntry`
(enough fields to be useful, not the full types, so the report stays self-contained if the
telemetry store's schema changes later). `ReportButton` fills it from
`TelemetryStore.app.recent(10)` (events + errors interleaved, newest first) at the moment "Report"
is tapped, same moment `screen`/`appVersion` are captured today.

**Rationale**: FR-008 says "replace the manually-typed timings string"; a snapshot copy (not a
live reference into the telemetry store) keeps a filed report immutable and independent of the
telemetry store's own cap/eviction — a report pulled weeks later still shows what was recent *at
filing time*, not whatever the cap has since evicted.

**Alternatives**: store only a reference (report ID list into telemetry) — rejected, breaks once
the telemetry store evicts those entries before the report is pulled.

## R7 — Pull mechanism (FR-006)

**Decision**: `tools/pull_telemetry.sh`, a near-copy of `tools/pull_diagnostics.sh`'s `devicectl
device copy from` invocation, pointed at `Documents/Telemetry` (a directory, not a single file) and
copying the whole folder to a local temp dir before printing/summarizing it. `tools/pull_feedback.sh`
needs no change — attached telemetry now travels inside each report's own JSON automatically (R6).

**Rationale**: matches the existing owner workflow exactly (spec Assumptions) and constitution's
"iOS native... system frameworks" doesn't apply to the Mac-side tool, so mirroring the two existing
scripts is the established pattern rather than a new one.

**Alternatives**: extend `pull_diagnostics.sh` to also grab `Documents/Telemetry` — rejected, mixes
two different owners' folders (Diagnostics.swift is being removed per R5) into one script's
purpose; a dedicated script is clearer once Diagnostics.swift is gone.
