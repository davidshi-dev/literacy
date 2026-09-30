# Plan 008: Recognition Quality

## Approach

**Picture filter.** Filter after recognition, since Vision can't be trained. Vision's confidence is
only ever 0.3 / 0.5 / 1.0 (research R1), so a size-and-isolation rule does most of the work: a
≤ 2-character passage ≥ 2.5× the screen's median line height, with no similar-sized neighbour and
confidence below 1.0, is a picture (R2). Rejected passages travel with kept ones, are never
translated or collected, show as tappable outlines in the overlay and are counted on the card.
Per-passage numbers go into telemetry so thresholds are tuned on device.

**Word reports and backtest.** A word report (a new report kind, JSON, no migration) is filed from
the word sheet or a To Learn sighting. One kit type applies the To Learn fix (remove the sighting,
replace the passage text, or reuse merge/split) and saves the report with the capture's original
screen or the sighting's crop (R6, R9). On the Mac, a backtest in the test target replays every
pulled word report per its kind (R7) and compares with the last run's results to flag regressions
(R8).

**Re-read.** The pipeline yields the recognized passages first and starts translation. Beside it,
the recognizer reads each kept, not fully confident passage with learning-language text again from a 12 px-padded crop of its box, in a task group of at most 4, and
a pure rule accepts or keeps the first text (R10). An accepted change reaches the session as a later
update: the passage's translation is cleared and redone, and once collection has finished the
session calls `VocabularyStore.replaceText` (as a word report does) unless the owner has touched
the passage. The pipeline records the re-read as its own telemetry step. The backtest calls the same
methods, so a replay matches a capture.

## Kit responsibilities

- `PictureFilter` (pure): sets each passage's relative height and rejection from the passage and
  every line box on the screen; tested without Vision.
- `Passage` gains confidence, relative height and an optional rejection; `LearningLanguage` gains
  its minimum recognition confidence.
- `VisionTextRecognizer` returns kept and rejected passages in screen order, and re-reads.
- `CapturePipeline` translates kept passages only, runs the re-read step, and reports "no learnable
  text" only when there are no passages at all.
- `CaptureSession` collects kept passages only, accepts a tapped rejected passage (translate,
  collect, mark accepted) and exposes how many are hidden for the card.
- `PassageReread` (pure): the FR-025 rule and the concurrent apply.
- `PassageRecord` in the telemetry event holds the FR-007 numbers, never text.
- `WordReport`, the report kind "word" and `WordReporter` (applies the fix, then saves the report);
  `VocabularyStore` gains remove-sighting and replace-text.
- Backtest (test target, Mac only): reads pulled reports, replays each, writes a results file.

## Constitution Check

| Principle | Status |
|---|---|
| I On-device & private | ✅ Capture processing on-device (re-read crops live only in memory); telemetry is numbers only. Sent, via report delivery only (spec FR-012, FR-018): word, passage text and split, correction, note, filter numbers, language pair, and the capture's screen or the sighting's crop. Pulled reports stay in gitignored `backlog/inbox/`; `backlog.py` keeps word reports out of the committed backlog (R8). |
| II Apple frameworks first | ✅ Vision only. Custom classifier rejected (R4). |
| III LiteracyKit | ✅ Filter, pipeline, session, telemetry, reporter and store changes in the kit; `App/` only draws outlines and forms and forwards taps. |
| IV Test-first | ✅ Filter, pipeline, session, reporter and re-read rule test-first; device checks in `quickstart.md`. |
| V Simplicity | ✅ One filter type, one session method, one reporter; the backtest lives in the test target. |

## Layout

```text
Packages/LiteracyKit/Sources/LiteracyKit/
  Recognition/   Passage, PictureFilter (new), PassageReread (new), VisionTextRecognizer, CapturePipeline
  Languages/     LearningLanguage, SimplifiedChinese
  Capture/       CaptureSession
  Telemetry/     TelemetryEvent (PassageRecord, reread step), CaptureTelemetry
  Feedback/      FeedbackStore (kind word), WordReport (new), WordReporter (new)
  Vocabulary/    VocabularyStore
  Imaging/       Crop (shared padded region)
Packages/LiteracyKit/Tests/LiteracyKitTests/
  PictureFilterTests, PassageRereadTests, WordReporterTests, BacktestTests (new); Support/Backtest.swift
  ReferenceSetTests (+ `pictures`), and the recognizer, pipeline, session, telemetry, store tests
App/
  Overlay/TranslatedScreenView         outlines, tap to accept, debug label
  Capture/TranslateScreenshotCardIntent  kept rows and "N hidden" line
  WordSheet/WordReportView (new), WordSheetView; ToLearn/EntryDetailView   Report word entry points
  Feedback/ReportButton, ReportsListView
tools/backlog.py                       skips kind "word"
```

## Open items

- SC-001 and SC-002 can't be measured until the owner adds reference screenshots (R3).
- SC-012 needs misread cases that have a full screen; only word reports filed from a capture
  qualify, so the backtest may show 0 gained until more arrive.
- Starting thresholds come from one synthetic screen; tuning on device is expected to change them.
