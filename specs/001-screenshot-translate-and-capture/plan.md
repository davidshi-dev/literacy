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

## Translation speed (Story 1)

`CapturePipeline` gets a `LocalTranslations` layer in front of the engine: for each kept passage it
looks for a translation without the engine and yields those at once, then sends only the rest to
`AppleTranslator`, in recognition order (top to bottom, Story 1).

- **Stored (Story 1)**: one batch lookup of the passages' texts against the current list's
  sightings (`VocabularyStore`, passed in at init). No new table and no new stored data.
- **Single word (Story 1)**: `LearningLanguage` gains `gloss(for:)`, the first definition when the
  passage is exactly one dictionary word, else nil. The store sees the gloss as a translation
  (Story 2).
- **Early start (Story 1)**: `updates` starts `translator.warmUp()` next to the availability check.
  The engine session used by `translations` is the one warmed (one session per translator, and
  `AppServices` keeps one pipeline); before this, `AppServices.pipeline` built a fresh translator on
  every read, so the launch warm-up did not reach the capture's. Telemetry records an `engine` step (ready time) to show it.
- **Session and pipeline lifetime**: `AppleTranslator` becomes a class that holds one lazily made
  `TranslationSession` used by `warmUp`, `translations` and `checkPack`. `AppServices` keeps one
  `CapturePipeline`, rebuilt when the language pair changes (`LanguageSettings`), and warms it.
- **Gloss language**: `gloss(for:)` returns a definition only when `definitionLanguage` is the
  native language; otherwise nil and the engine translates.
- **"First translation"** (Story 1) counts any translation shown, local or engine.
- Retranslate and keep-a-picture (`retranslate`) go through the same layer.

## Constitution Check (v4.0.0)

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Screenshot in memory only; only words, passage text and crops persist; entry deletion removes orphaned crops |
| II. iOS native, Apple first | ✅ | Vision, Translation, NaturalLanguage, SwiftData, SwiftUI, SQLite3; no third-party runtime code |
| III. Shared core | ✅ | Pipeline, dictionary, segmentation, store, crops in LiteracyKit |
| IV. Test-first core | ✅ unit tests pass; Sim checks open (`quickstart.md`) | `quickstart.md` |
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
| Translation latency (Story 1) | Engine-bound (research R4): a screen of new multi-word passages cannot reach 3 s, so the mostly-known-screen target covers those screens and the first/all-translated target bounds the rest; the speed work only removes work that isn't needed |
| Line-level passages split paragraphs and hurt translation | Measure on the reference set (Story 1); paragraph grouping is the fallback |
| Bad segmentation fills the list with junk | Merge/split and delete; measure with Story 3 |
| Main-actor inserts stutter the view | Crops and segmentation run off-main; checked in the scale flow |
| Storage growth | Shared crop per passage; checked by the 100-capture unit test |
