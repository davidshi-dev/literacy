# Implementation Plan: Recognition Quality — Picture Filter, Word Reports, Backtest & Re-read

**Branch**: `008-recognition-quality` | **Date**: 2026-09-29 | **Spec**: [spec.md](spec.md)

## Summary

Filter after recognition, since Vision can't be trained (spec Assumptions). Vision's confidence is
only ever 0.3 / 0.5 / 1.0 (research R1), so a size-and-isolation rule does most of the work: a
≤ 2-character passage ≥ 2.5× the screen's median line height, with no similar-sized neighbour and
confidence below 1.0, is a picture (R2). Rejected passages travel with kept ones, are never
translated or collected, show as tappable outlines in the overlay, and are counted on the card.
Per-passage numbers go into telemetry so thresholds are tuned on device (FR-005).

US3–US4: a word report (a new report kind, JSON, no migration) is filed from the word sheet or a
To Learn sighting. One kit type, `WordReporter`, applies the To Learn fix (remove the sighting,
replace the passage text, or reuse merge/split) and saves the report with the capture's original
screen or the sighting's crop (R6, R9). On the Mac, a backtest in the test target replays every
pulled word report per its kind (R7) and compares with the last run's results to flag regressions
(R8).

US5: after the first read and the filter, `VisionTextRecognizer` reads each kept, not fully
confident passage again from a padded crop of its box and keeps the new text only if the pure rule
in `PassageReread` accepts it (learnable text, confidence not lower, no more characters) (FR-023–FR-026; R10). Reads run in a task group. The pipeline runs the
re-read as its own telemetry step, so its time and hit count show in the capture event (FR-027).
The backtest calls the same two methods, so a replay matches a capture (FR-020).

## Technical Context

**Language/Version**: Swift 6, iOS 26 · **Dependencies**: Vision, SwiftUI (no new ones)
**Storage**: no schema change; telemetry and report JSON each gain one optional field, and
telemetry a `reread` step name; To Learn
changes only existing fields (occasion text, links)
**Testing**: `swift test` (Swift Testing); synthetic screens rendered in tests; private reference
set for SC-001/SC-002 · **Project**: LiteracyKit + thin `App/`
**Performance**: filter is O(n²) over ≤ ~100 lines, well under SC-003's 50 ms; the re-read must
add ≤ 300 ms (SC-013), measured from its telemetry step
**Constraints**: no passage text in telemetry (007 FR-005); language rules behind `LearningLanguage`

## Constitution Check (4.2.0)

| Principle | Status |
|---|---|
| I On-device & private | ✅ Capture processing on-device (the re-read crops live only in memory); telemetry is numbers only. Sent, via report delivery only (spec FR-012, FR-018): word, passage text and split, correction, note, filter numbers, language pair, and the capture's screen (always attached — 4.2.0) or the sighting's crop. Pulled reports stay in gitignored `backlog/inbox/`; `backlog.py` keeps word reports out of the committed backlog (R8). |
| II Apple frameworks first | ✅ Vision only. Custom classifier rejected (R4). |
| III LiteracyKit | ✅ Filter, pipeline, session, telemetry, `WordReporter` and store changes in the kit; `App/` only draws outlines, forms and forwards taps. |
| IV Test-first | ✅ `PictureFilter` and pipeline/session behaviour test-first; device checks in quickstart.md. |
| V Simplicity | ✅ One filter type, one new session method, one reporter; the backtest lives in the test target, not the app. |

Post-design re-check: unchanged, all ✅. No complexity to justify.

## Project Structure

```text
specs/008-recognition-quality/  plan.md research.md data-model.md quickstart.md contracts/
Packages/LiteracyKit/Sources/LiteracyKit/
  Recognition/Passage.swift             + confidence, relativeHeight, rejection
  Recognition/PictureFilter.swift       new, pure (FR-002, FR-003)
  Recognition/VisionTextRecognizer.swift  confidence + all line boxes → PictureFilter
  Recognition/CapturePipeline.swift     translate kept only
  Languages/LearningLanguage.swift, SimplifiedChinese.swift   + minimumRecognitionConfidence
  Capture/CaptureSession.swift          collect kept only; accept(_:); hiddenCount
  Telemetry/CaptureTelemetry.swift, TelemetryEvent.swift   PassageRecord (FR-007)
# US5
  Recognition/PassageReread.swift       new, pure rule + concurrent apply (FR-023–FR-025)
  Recognition/Passage.swift             TextRecognizing.reread(_:in:) with a no-op default
  Recognition/VisionTextRecognizer.swift  reread: crop, read, hand to PassageReread
  Recognition/CapturePipeline.swift     reread step after recognize (FR-026, FR-027)
  Imaging/Crop.swift                    share the padded-region maths with the re-read
  Telemetry/TelemetryEvent.swift        TelemetryStep.Name.reread
  Tests: PassageRereadTests (new), VisionTextRecognizerTests, CapturePipelineTests,
  Support/Backtest.swift (calls reread after passages)
Packages/LiteracyKit/Tests/LiteracyKitTests/
  PictureFilterTests.swift (new), VisionTextRecognizerTests, CapturePipelineTests,
  CaptureSessionTests, TelemetryStoreTests, ReferenceSetTests (+ `pictures`)
App/Overlay/TranslatedScreenView.swift  faint outline for rejected; tap → accept; debug label
App/Capture/TranslateScreenshotCardIntent.swift  kept rows only + "N hidden" line (FR-008)
# US3–US4
Packages/LiteracyKit/Sources/LiteracyKit/
  Feedback/FeedbackStore.swift          Kind .word, `word: WordReport?`
  Feedback/WordReport.swift, WordReporter.swift   new
  Vocabulary/VocabularyStore.swift      removeOccasion, replaceText
Packages/LiteracyKit/Tests/LiteracyKitTests/
  FeedbackStoreTests, VocabularyStoreTests, WordReporterTests (new),
  Support/Backtest.swift + BacktestTests.swift (new; reads backlog/inbox/)
App/WordSheet/WordReportView.swift      new form, used by the word sheet and To Learn
App/WordSheet/WordSheetView.swift, App/ToLearn/EntryDetailView.swift   Report word entry points
App/Feedback/ReportButton.swift         lists the attached capture content (006-error-and-feature-reports FR-005)
tools/backlog.py                        skip kind "word"
```

## Order of work

1. `PictureFilter` + `Passage` fields, test-first on synthetic boxes.
2. Recognizer wiring + synthetic-logo recognizer test.
3. Pipeline and session: kept-only translate/collect, `accept`, `hiddenCount`.
4. Telemetry records.
5. Overlay and card.
6. Reference set (owner's screenshots) → SC-001/SC-002; device checklist; tune thresholds (FR-005).
7. Word reports: report type, store changes, `WordReporter` (test-first), then the form and entry
   points, `backlog.py`, the attach default.
8. Backtest: case replay and regression tracking, test-first on synthetic cases; then the run over
   pulled reports.

9. Re-read: `PassageReread` rule and apply, test-first on synthetic readings; `VisionTextRecognizer`
   crops and reads; pipeline step and telemetry; backtest uses it.
10. Run the backtest with and without the re-read (SC-011, SC-012); device checks; tune the margin
    and record it in the spec (SC-013).

## Open items

- The reference set doesn't exist yet (R3). SC-001 and SC-002 can't be measured until the owner adds
  screenshots.
- SC-012 needs misread cases that have a full screen; today the only ones are word reports filed
  from a capture. The backtest may show 0 gained until more arrive.
- Starting thresholds come from one synthetic screen; FR-005 tuning on device is expected to
  change them.
