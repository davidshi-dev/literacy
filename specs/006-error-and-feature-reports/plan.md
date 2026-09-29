# Plan: Error and Feature Reports

**Spec**: [spec.md](spec.md)

## Approach

Built: `FeedbackStore` (LiteracyKit `Feedback/`, one JSON file per report plus images under
`Documents/Feedback/`), `ReportButton` / `ReportsListView` (App `Feedback/`), and
`tools/pull_feedback.sh` + `tools/backlog.py`. Filing copies `TelemetryStore.app.recent(10)` into
the report as a snapshot, so a report stays meaningful after the telemetry store evicts entries.
Not planned in detail until the owner approves the spec and the server spec exists: the second
image, the sent state and automatic delivery.

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ for now | Reports leave the phone only through the wired pull; delivery needs the server spec |
| II. Apple frameworks first | ✅ | Foundation only |
| III. Shared core | ✅ | `FeedbackStore` in LiteracyKit; screens are adapters |
| IV. Test-first core | ✅ `FeedbackStoreTests`; device checklist open | `quickstart.md` |
| V. One channel at a time | ✅ | No delivery code until specified |
