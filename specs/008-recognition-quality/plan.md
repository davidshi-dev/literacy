# Implementation Plan: Recognition Quality — Pictures Are Not Text

**Branch**: `008-recognition-quality` | **Date**: 2026-09-29 | **Spec**: [spec.md](spec.md)

## Summary

Filter after recognition, since Vision can't be trained (spec Assumptions). Vision's confidence is
only ever 0.3 / 0.5 / 1.0 (research R1), so a size-and-isolation rule does most of the work: a
≤ 2-character passage ≥ 2.5× the screen's median line height, with no similar-sized neighbour and
confidence below 1.0, is a picture (R2). Rejected passages travel with kept ones, are never
translated or collected, show as tappable outlines in the overlay, and are counted on the card.
Per-passage numbers go into telemetry so thresholds are tuned on device (FR-005).

## Technical Context

**Language/Version**: Swift 6, iOS 26 · **Dependencies**: Vision, SwiftUI (no new ones)
**Storage**: none new; telemetry JSON gains one optional field (no migration)
**Testing**: `swift test` (Swift Testing); synthetic screens rendered in tests; private reference
set for SC-001/SC-002 · **Project**: LiteracyKit + thin `App/`
**Performance**: filter is O(n²) over ≤ ~100 lines, well under SC-003's 50 ms
**Constraints**: no passage text in telemetry (007 FR-005); language rules behind `LearningLanguage`

## Constitution Check (3.0.0)

| Principle | Status |
|---|---|
| I On-device & private | ✅ All on-device. Telemetry records numbers only. No screenshot kept; reference screenshots are the owner's own, in the gitignored fixtures folder. |
| II Apple frameworks first | ✅ Vision only. Custom classifier rejected (R4). |
| III LiteracyKit | ✅ Filter, pipeline, session and telemetry changes in the kit; `App/` only draws outlines and forwards taps. |
| IV Test-first | ✅ `PictureFilter` and pipeline/session behaviour test-first; device checks in quickstart.md. |
| V Simplicity | ✅ One filter type, one new session method. The only new language member is the threshold FR-002 requires. |

Post-design re-check: unchanged, all ✅. No complexity to justify.

## Project Structure

```text
specs/008-recognition-quality/  plan.md research.md data-model.md quickstart.md contracts/
Packages/LiteracyKit/Sources/LiteracyKit/
  Recognition/Passage.swift             + confidence, relativeHeight, rejection
  Recognition/PictureFilter.swift       new, pure (FR-002, FR-003)
  Recognition/VisionTextRecognizer.swift  confidence + all line heights → PictureFilter
  Recognition/CapturePipeline.swift     translate kept only
  Languages/LearningLanguage.swift, SimplifiedChinese.swift   + minimumRecognitionConfidence
  Capture/CaptureSession.swift          collect kept only; accept(_:); hiddenCount
  Telemetry/CaptureTelemetry.swift, TelemetryEvent.swift   PassageRecord (FR-007)
Packages/LiteracyKit/Tests/LiteracyKitTests/
  PictureFilterTests.swift (new), VisionTextRecognizerTests, CapturePipelineTests,
  CaptureSessionTests, TelemetryStoreTests, ReferenceSetTests (+ `pictures`)
App/Overlay/TranslatedScreenView.swift  faint outline for rejected; tap → accept; debug label
App/Capture/TranslateScreenshotCardIntent.swift  kept rows only + "N hidden" line (FR-008)
```

## Order of work

1. `PictureFilter` + `Passage` fields, test-first on synthetic boxes.
2. Recognizer wiring + synthetic-logo recognizer test.
3. Pipeline and session: kept-only translate/collect, `accept`, `hiddenCount`.
4. Telemetry records.
5. Overlay and card.
6. Reference set (owner's screenshots) → SC-001/SC-002; device checklist; tune thresholds (FR-005).

## Open items

- The reference set doesn't exist yet (R3). SC-001 and SC-002 can't be measured until the owner adds
  screenshots.
- Starting thresholds come from one synthetic screen; FR-005 tuning on device is expected to
  change them.
