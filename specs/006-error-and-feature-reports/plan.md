# Plan: Error and Feature Reports

**Spec**: [spec.md](spec.md)

## Approach

Built: `FeedbackStore` (LiteracyKit `Feedback/`, one JSON file per report plus images under
`Documents/Feedback/`), `ReportButton` / `ReportsListView` (App `Feedback/`), and
`tools/pull_feedback.sh` + `tools/backlog.py`. Filing copies `TelemetryStore.app.recent(10)` into
the report as a snapshot, so a report stays meaningful after the telemetry store evicts entries.

Capture content (FR-005, FR-014): a report filed while a capture is showing always carries three
things, and the form only lists them. `CaptureSession.reportContent()` builds the passages (text,
translation, kept or rejected, and each kept passage's words with readings and definitions from the
session's tokens) and the original screenshot as PNG. The screen's window snapshot is the translated
view. `FeedbackStore.add` saves the original as `<id>.png` (unchanged, so the backtest and the pull
tool still find it) and the translated view as `<id>-translated.png`; the passages are a new
optional field of the report JSON, so old reports still decode. `ReportButton` takes the
`CaptureSession` instead of a flag and loses the attach toggle; the word sheet files its report with
the same content, taking the translated snapshot when the passage is tapped, before the sheet covers it.

Not planned in detail until the server spec exists: the sent state and automatic delivery.

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private (4.2.0) | ✅ for now | Reports leave the phone only through the wired pull; delivery needs the server spec. A report sends exactly: description, telemetry, the translated view, the original screenshot, and the passages with translations and word breakdowns (FR-005, FR-014); all deleted from the phone once delivered. `backlog.py` never copies passage text into the committed backlog. |
| II. Apple frameworks first | ✅ | Foundation only |
| III. Shared core | ✅ | `FeedbackStore` in LiteracyKit; screens are adapters |
| IV. Test-first core | ✅ `FeedbackStoreTests`; device checklist open | `quickstart.md` |
| V. One channel at a time | ✅ | No delivery code until specified |
