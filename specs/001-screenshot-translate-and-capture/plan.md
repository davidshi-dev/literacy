# Plan: Screenshot Translate & Capture

**Spec**: [spec.md](spec.md)

## Approach

A Shortcut (Take Screenshot → the app's *Translate Screenshot* App Intent) hands the screenshot to
the foreground app in memory (`CaptureRouter`). `CapturePipeline` recognizes passages (Vision),
then streams translations (Translation framework, on-device). `CaptureSession` drives it: on the
first recognition result it segments every passage, crops each passage once, and calls
`VocabularyStore.collect` off the critical path, so the view never waits for collection. SwiftUI
only renders session state. All domain logic is in `LiteracyKit`, tested with `swift test`.

- **Sightings**: a sighting is a link between a word entry and an `Occasion` (one passage: text,
  reading, translation, crop, origin, date) shared by all the passage's words, so a crop is stored
  once per passage (research R1).
- **Corrections**: `correct(occasion:removing:adding:)` moves this passage's sightings and removes
  entries left with none (R3).
- **Language**: learnability, search, reading aids and segmentation go through `LearningLanguage`
  (005-language-selection); the store makes no Chinese-specific decision. Each (learning, native) pair is its own list.

## Constitution Check (v4.0.0)

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Screenshot in memory only; only words, passage text and crops persist; entry deletion removes orphaned crops |
| II. iOS native, Apple first | ✅ | Vision, Translation, NaturalLanguage, SwiftData, SwiftUI, SQLite3; no third-party runtime code |
| III. Shared core | ✅ | Pipeline, dictionary, segmentation, store, crops in LiteracyKit |
| IV. Test-first core | ✅ 128 tests pass; device checklist open | `quickstart.md` |
| V. One channel at a time | ✅ | Later channels reuse `Occasion` and `collect` |
| Licensing | ✅ | CC-CEDICT (CC BY-SA 4.0), attribution in About, `docs/LICENSES.md` |

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/`: `Recognition/` (CapturePipeline, Vision recognizer,
  Geometry), `Translation/`, `Dictionary/` (CC-CEDICT via SQLite, Pinyin), `Segmentation/`,
  `Vocabulary/` (models, store, Collector), `Capture/` (CaptureSession), `Imaging/` (Crop),
  `Languages/`.
- `App/`: `Capture/` (intents, router), `Overlay/`, `WordSheet/`, `ToLearn/`, `Setup/`.
- `tools/build_dict.py` builds the committed `cedict.sqlite` (schema in `data-model.md`).

## App Intent

`TranslateScreenshotIntent`: parameter `screenshot: IntentFile` (image), `supportedModes =
.foreground`, no result. It decodes to an in-memory image (never written to disk) and calls
`CaptureRouter.present`, replacing any capture shown. Undecodable data opens an error state with a
Close button. Exposed through an `AppShortcutsProvider`.

## Risks

| Risk | Status |
|---|---|
| Translation latency (SC-001) | Engine-bound (research R4); mitigated by streaming, not solved |
| Line-level passages split paragraphs and hurt translation | Measure on the reference set (SC-002); paragraph grouping is the fallback |
| Bad segmentation fills the list with junk | Merge/split and delete; measure with SC-004 |
| Main-actor inserts stutter the view | Crops and segmentation run off-main; check in D5 |
| Storage growth | Shared crop per passage; check in D13 |
