# Tasks

Filing, listing, telemetry and the wired pull are done.

- [ ] ⚑ Time filing a report (R3, Story 1)
- [ ] After the server spec: the sent state (Story 1), automatic delivery (Story 3)
- [x] Failing tests in `FeedbackStoreTests`: a report saves an original and a translated view
  and passages, both images are deleted with the report and when pulled, an old report without them
  still decodes (Story 1).
- [x] `CapturedPassage`/`CapturedWord` (Codable), `FeedbackReport.passages` and
  `hasTranslatedView`, `FeedbackStore.add(_:attachment:translatedView:)` and
  `translatedView(for:)`, until the tests below pass.
- [x] Failing tests in `CaptureSessionTests`: `reportContent()` lists every passage with
  translation, kept or rejection reason, words with readings and definitions for kept ones, and the
  original as PNG (Story 1); then implement it.
- [x] `WordReporter.file` also saves passages and the translated view (Story 1): failing test in
  `WordReporterTests`, then implement.
- [x] App: `ReportButton` takes the `CaptureSession`; no attach toggle; the form lists the three
  attachments; no capture → no images or text. `ReportsListView` shows both images. The word sheet
  files with the same content; `TranslatedScreenView` snapshots the translated view when a passage
  is tapped.
- [x] `tools/backlog.py` mentions the translated image and never the passage text.
- [ ] Sim checks R5–R7 (see "Checks still to automate" below). Never mark one passed
  without running it.

**Speed** (Story 4)

- [x] Story 4: `ReportButton.snapshot()` and `Crop.png(image)` stop encoding PNGs on the main thread: keep the rendered image (or the `CGImage`) at the tap, open the form or word sheet, and encode in a detached task when saving; `TranslatedScreenView` does the same for the passage tap. Test the encode is not on the main actor and that the saved PNG still equals the view at the tap.
- [x] Story 4: telemetry snapshot for a report is read through 007-telemetry-logging Story 3, off the UI thread.
- [x] Removed with Story 3 (no backup exclusion or age cap; delivery replaces retention).
- [ ] Sim check R8 (see "Checks still to automate" below); record results.

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Stories 1, 2] Simulator: File a bug right after a drawn capture, typing nothing technical; read the report from the container → The report's telemetry shows that capture's event. (done on the phone; simulator check not written yet)
- [ ] [Stories 1, 3] Simulator + Mac: File a bug (with expected result) and a feature, one with the screen attached and one without; run `pull_feedback.sh` against the simulator's container → Backlog rows added without duplicates; images deleted from the container; both marked pulled. (done on the phone; simulator check not written yet)
- [ ] [Story 1] Simulator: Time filing from tapping Report to saved, scripted → < 30 s (the form needs no technical input).
- [ ] [Story 1] Simulator + Mac: File a bug from a drawn capture; pull from the container → The form lists the translated view, the original and the passages, with no way to remove them; the pull holds `<id>.png`, `<id>-translated.png` and the passages in the JSON, each with translation and words.
- [ ] [Story 1] Simulator + Mac: File a word report from a capture's word sheet; pull → It carries the same three items.
- [ ] [Story 1] Simulator + Mac: File a bug from the To Learn list; pull → No images and no passages.
- [ ] [Story 1] Simulator: Open Reports; read, delete, edit an unpulled one → All work. (done on the phone; simulator check not written yet)
- [ ] [Story 4] Simulator: Seed a 70-passage capture and ~700 telemetry events (`-uitest-seed`), tap a passage, then Report → The word sheet and the form open ≤ 100 ms after the tap (timed in the flow, translator latency excluded); saved images show the view as it was at the tap.
