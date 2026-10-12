# Tasks

The earlier implementation is done and tested. What remains is verification, one gap and the translation-speed work.

- [ ] T001 Automate the open Sim and Unit rows of D1–D13 in `quickstart.md` (D1b, D2b, D5, D5b, D13); record results there and in the spec's Status column
- [ ] T002 ⚑ Collect 20 reference screenshots with the owner and run `ReferenceSetTests` (SC-002, SC-004); tune paragraph grouping if under target
- [ ] T003 SC-001, SC-014: translation speed. Built by T005–T012; tick it only after T013 passes.

**Translation speed** (plan.md "Translation speed"). Tests first, in `Packages/LiteracyKit/Tests/LiteracyKitTests`, with the fakes there.

- [x] T005 [P] Test `LocalTranslations` (FR-041, FR-042, FR-044): a stored translation and a single-word gloss are yielded before the engine is called; the engine gets only the rest, in recognition order; passages with none of these behave as today. New `TranslationSpeedTests.swift`.
- [x] T006 [P] Test `VocabularyStore.translations(forPassages:)` (FR-041): one call returns the stored translation by passage text for this list only, none for another language pair's list or for an occasion without a translation.
- [x] T007 [P] Test `LearningLanguage.gloss(for:)` in `SimplifiedChineseTests.swift` (FR-042): the first definition for exactly one dictionary word, nil for two words, mixed text or an unknown word, and nil when the native language is not the definition language.
- [x] T008 Add `VocabularyStore.translations(forPassages:)` in `Vocabulary/VocabularyStore.swift` (one batch query by passage text).
- [x] T009 Add `gloss(for:native:)` to `LearningLanguage` and `SimplifiedChinese` in `Languages/`.
- [x] T010 Add `LocalTranslations`, a `PassageTranslating` wrapper in `Translation/`, taking the store lookup and `gloss`; use it in `CapturePipeline` for `updates` and `retranslate`, and pass the store when `AppServices` builds the pipeline.
- [x] T011 FR-043: `CapturePipeline.updates` starts `translator.warmUp()` beside the availability check, and `AppleTranslator` becomes a class with one shared session (plan.md), and `AppServices` keeps one `CapturePipeline`, rebuilt on a language change. Add an `engine` telemetry step (ready time) in `Telemetry/TelemetryEvent.swift`; `AppServices.pipeline` must not build a new translator per read.
- [x] T012 Delete what this leaves unused (a warm-up nobody reaches, a duplicate session) and run `swift test`.
- [ ] T013 Sim check D5b (`quickstart.md`): the repeat, single-word and cold timings against the stand-in translator's fixed latency; record the numbers in `research.md` R4b. If SC-001 or SC-014 fails, report the numbers and decide with the owner.

**Speed, scale and upkeep** (FR-045–FR-067, SC-015–SC-021; measure with debug mode's timings and a 10,000-word test list). Tests first in `Packages/LiteracyKit/Tests/LiteracyKitTests` where the kit holds the logic.

- [x] T014 FR-045: `CapturePipeline.updates` yields the recognized, filtered passages before the re-read, availability check and stored-translation lookup; add a first-shown time to telemetry per 007-telemetry-logging FR-024. Test with fakes that block each later step.
- [x] T015 FR-046, FR-049: `VocabularyStore.translations(forPassages:)` fetches only text and translation, off the main actor; `collect` prefetches existing words and stored passage texts in one query per capture and `link()` adds a sighting without loading `entry.occasions`; run the store work on a background `ModelActor`. Tests: query count per capture, one capture of 70 passages.
- [x] T016 FR-050, SC-016: index `Occasion.text` (new schema version, lightweight migration); test that a store written by the current schema opens and keeps every entry and sighting, and that `storedText` on 10,000 sightings takes ≤ 50 ms.
- [x] T017 FR-047, SC-018: `AppleTranslator` warms once per pair per session; `CapturePipeline.updates` skips `warmUp` when warm and skips the availability check when the last result was installed; the `engine` step then records ≤ 100 ms.
- [x] T018 FR-048, FR-067: `CaptureSession` publishes per-passage changes, not the whole array; `TranslatedScreenView` computes each box's geometry once per capture, coalesces redraws to 100 ms as `CaptureCard` does, and applies a changed passage in place.
- [x] T019 FR-051: `CaptureSession` crops with a task group capped at 4. Test the cap. (FR-052, crop retention, is deferred: no pruning pass.)
- [x] T020 FR-053, FR-054: `CaptureSession.run` keeps `.ready` on a mid-stream error and exposes an error banner state; the view shows "N of M translated" and a failed accept, each with a retry. Tests in `CaptureSessionTests`.
- [x] T021 FR-055: merge/split actions stay visible and disabled with the reason until collection finishes (`WordSheetView`).
- [x] T022 FR-056: `AppServices.init` no longer calls `fatalError` when the store fails to open; it exposes a failed state and `LiteracyApp` shows a recovery screen with Retry and Report (error text, no data). Never delete or recreate the store file. (A missing bundled dictionary stays fatal: a broken build.)
- [x] T023 FR-057, FR-058: overlay text starts at the system text size with a minimum of 11 pt (no 0.4 scale factor), marks truncation, and each passage is one accessibility element in reading order; check with Accessibility Inspector.
- [x] T024 FR-059, FR-060, FR-063, FR-064, SC-019: swipe actions Know and Delete (with FR-039's confirmation); the capture summary opens the list filtered to that capture's new words with "Mark all Know" and Undo; the title shows the total, and "N of M" when filtering; a row leaving the active filter stays until the filter or sort changes.
- [x] T025 FR-061, SC-020: debounce search (about 200 ms) and move the filter into the fetch predicate; rows do not decode readings in `body`.
- [x] T026 FR-062: store a sighting's reading when collected or first derived; remove `EntryDetailView.derivedReading`'s per-redraw segmentation.
- [x] T027 FR-065, SC-021: replace the 400 ms sleeps in `EntryDetailView` (delete and word-report paths) by snapshotting the values the screen needs and acting after the screen has left; test with 50 rapid deletes.
- [x] T028 FR-066: `CEDICTDictionary` keeps prepared statements; `Segmenter.resplit` memoizes lookups per capture; test lookup counts on a 70-passage fixture.
- [ ] T029 SC-017: measure UI-thread stalls on the simulator (hang detection, XCTHitchMetric) with a 70-passage capture and a 10,000-word seeded list, record in `research.md`; fix what exceeds 100 ms.
- [ ] T030 Write and run the Sim and Unit checks D14–D23 in `quickstart.md`; record results. Never mark one passed without running it.
