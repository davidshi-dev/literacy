# Research: Error and Feature Reports

## R1 — Telemetry attachment (FR-004, US2)

**Decision**: `FeedbackReport.timings: String?` becomes `FeedbackReport.telemetry:
[TelemetrySnapshotEntry]?`, a small Codable projection of `TelemetryEvent`/`TelemetryErrorEntry`
(enough fields to be useful, not the full types, so the report stays self-contained if the
telemetry store's schema changes later). `ReportButton` fills it from
`TelemetryStore.app.recent(10)` (events + errors interleaved, newest first) at the moment "Report"
is tapped, same moment `screen`/`appVersion` are captured today.

**Rationale**: The spec says "replace the manually-typed timings string"; a snapshot copy (not a
live reference into the telemetry store) keeps a filed report immutable and independent of the
telemetry store's own cap/eviction — a report pulled weeks later still shows what was recent *at
filing time*, not whatever the cap has since evicted.

**Alternatives**: store only a reference (report ID list into telemetry) — rejected, breaks once
the telemetry store evicts those entries before the report is pulled.

