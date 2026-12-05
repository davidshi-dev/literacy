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

## Remove a sighting (Story 12, #78)

**Kit.** `VocabularyStore.removeSighting(_ id: UUID) async throws` (new, `Vocabulary/VocabularyStore.swift` beside
`removeOccasionInBackground`), run through `offMain` on `StoreWorker`. It reuses the unlink/delete core of
`ModelContext.removeOccasion` (`ModelContext+Edits.swift`) with one difference as a parameter, not a second copy:
`removeOccasion` (word reports) deletes words left with no sightings; `removeSighting` keeps them. Each word's
`sightingCount` drops with the unlink (the "Seen N times" and Most seen source), the crop goes with the `Occasion`, and
the remembered re-read corrections leading to the text are forgotten as today (`forgetCorrections`). It also removes every other sighting with the same passage text that any of the removed sighting's words has (one fetch by text, indexed), so the counts drop by that many; the word is the one the delete was made from, or each word the passage gave on the capture screen. An unknown id is a
no-op. A capture screen's passage may hold several sentence sightings (`CaptureSession.sentences`), so
`CaptureSession.removePassage(_:)` removes every one of them, drops the passage from `state`, `passageModels` and
`tokens`, and leaves the other passages as they are; its box leaves the picture because the overlay draws `passageModels`.
Both paths update the screen first and write second; the write is safe after the screen closes (Story 6): it holds the
store, not the view, as `replaceTextInBackground` does.

**Practice (011).** The card and the hint only hold sentence text today (`PracticePassage`, `hintSentences`). Each chosen
sentence also carries the id of the sighting it was cut from when it comes from the owner's captures (`ChosenSentence` gains
`sightingID`; `wholeSighting` stays, since the crop and translation belong to a sentence only when it is the whole sighting)
and nil for a bundled library sentence. `PracticePassage` gains `sightingID: UUID?`; `hintSentences` returns sentences with that id.
Deleting a card's sentence removes the whole sighting, even when the card showed one sentence of it, and the word's other sightings with the same passage text (Story 12). `PracticeSession.deleteSighting(of:)` removes it through the store, drops the sentence from the cached hint pool and
the card, and asks the store for the word's next good sentence (the same rotation, else the library fallback). The card's
grading, run and repeat list are untouched. A delete in the card's own sentence and in a hint share one call.

**Screens (thin).** `EntryDetailView` (a "Delete sentence" swipe action and "…" menu item per sighting, confirmation dialog, calls the store),
`PracticeSessionView` (a delete control beside the sentence and the hint sentence, shown only when `sightingID != nil`,
confirmation dialog), `TranslatedScreenView`/`WordSheetView` (a delete control for a passage, confirmation dialog, calls
`CaptureSession.removePassage`). The confirmation text says the sentence, reading, translation and picture go and the word stays.

**Schema.** None. `Occasion` and `WordEntry` are unchanged; no migration. Rule change in data: a word may now have no
sightings, so `data-model.md`'s "an entry with no occasions does not exist (Story 3)" is amended to "...unless its last
sighting was deleted (Story 12)". Code that assumes an entry has a sighting is checked in the kit task: the detail's
"Seen 0×" section, `deriveMissingReadings`, `passage(for:)` (already falls back to the bundled corpus), search and the
list's counts.

**Constitution Check lines.** I (on-device, private): deleting also deletes the crop; no new data leaves the phone.
III (shared core): one delete in LiteracyKit, three screens call it. IV (test-first): kit tests precede each screen.
V (YAGNI): no soft delete, no undo store (confirmation is the safeguard, per the UX rule that a destructive action is
confirmed). Performance: store write off the main actor (`offMain`, tested that no job ran on main); no fetch loop on it.

**Latency budget.** The sighting leaves the screen in the same frame as the confirmation (no wait for the write); the write
is one fetch and one save, no more than the existing `removeOccasionInBackground`.

**Simulator flows.** `CaptureBehaviourFlowsUITests` (detail delete and capture delete) and `PracticeFlowsUITests`
(card and hint delete), each with its own `executionTimeAllowance`, using the seeded stores and drawn screens already
there; no new stand-in is expected; if the UI-test profile has no bundled sentence for the seeded word, the worker adds one to the existing profile and lists it in `docs/testing.md`. Quickstart gets no phone-only step.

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
