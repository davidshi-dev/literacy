# Tasks

Filing, listing, telemetry and the wired pull are done.

- [ ] T001 ⚑ Time filing a report (R3, Story 1)
- [ ] T002 After the server spec: the sent state (Story 1), automatic delivery (Story 3)
- [x] T003 Failing tests in `FeedbackStoreTests`: a report saves an original and a translated view
  and passages, both images are deleted with the report and when pulled, an old report without them
  still decodes (Story 1).
- [x] T004 `CapturedPassage`/`CapturedWord` (Codable), `FeedbackReport.passages` and
  `hasTranslatedView`, `FeedbackStore.add(_:attachment:translatedView:)` and
  `translatedView(for:)`, until T003 passes.
- [x] T005 Failing tests in `CaptureSessionTests`: `reportContent()` lists every passage with
  translation, kept or rejection reason, words with readings and definitions for kept ones, and the
  original as PNG (Story 1); then implement it.
- [x] T006 `WordReporter.file` also saves passages and the translated view (Story 1): failing test in
  `WordReporterTests`, then implement.
- [x] T007 App: `ReportButton` takes the `CaptureSession`; no attach toggle; the form lists the three
  attachments; no capture → no images or text. `ReportsListView` shows both images. The word sheet
  files with the same content; `TranslatedScreenView` snapshots the translated view when a passage
  is tapped.
- [x] T008 `tools/backlog.py` mentions the translated image and never the passage text.
- [ ] T009 Sim checks R5–R7 in quickstart.md; record each result there. Never mark one passed
  without running it.

**Speed** (Story 4)

- [x] T010 Story 4: `ReportButton.snapshot()` and `Crop.png(image)` stop encoding PNGs on the main thread: keep the rendered image (or the `CGImage`) at the tap, open the form or word sheet, and encode in a detached task when saving; `TranslatedScreenView` does the same for the passage tap. Test the encode is not on the main actor and that the saved PNG still equals the view at the tap.
- [x] T011 Story 4: telemetry snapshot for a report is read through 007-telemetry-logging Story 3, off the UI thread.
- [x] T012 Removed with Story 3 (no backup exclusion or age cap; delivery replaces retention).
- [ ] T013 Sim check R8 in `quickstart.md`; record results.
