# Tasks

Filing, listing, telemetry and the wired pull are done.

- [ ] T001 ⚑ Time filing a report (R3, SC-001)
- [ ] T002 After the server spec: the sent state (FR-006), automatic delivery (FR-008–FR-012)
- [x] T003 Failing tests in `FeedbackStoreTests`: a report saves an original and a translated view
  and passages, both images are deleted with the report and when pulled, an old report without them
  still decodes (FR-005, FR-014).
- [x] T004 `CapturedPassage`/`CapturedWord` (Codable), `FeedbackReport.passages` and
  `hasTranslatedView`, `FeedbackStore.add(_:attachment:translatedView:)` and
  `translatedView(for:)`, until T003 passes.
- [x] T005 Failing tests in `CaptureSessionTests`: `reportContent()` lists every passage with
  translation, kept or rejection reason, words with readings and definitions for kept ones, and the
  original as PNG (FR-014); then implement it.
- [x] T006 `WordReporter.file` also saves passages and the translated view (FR-005): failing test in
  `WordReporterTests`, then implement.
- [x] T007 App: `ReportButton` takes the `CaptureSession`; no attach toggle; the form lists the three
  attachments; no capture → no images or text. `ReportsListView` shows both images. The word sheet
  files with the same content; `TranslatedScreenView` snapshots the translated view when a passage
  is tapped.
- [x] T008 `tools/backlog.py` mentions the translated image and never the passage text.
- [ ] T009 Device checks R5–R7 in quickstart.md; record each result there. Never mark one passed
  without running it.
