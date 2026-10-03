# Plan 004: Keyboard Translate & Capture

## Approach

Logic goes in LiteracyKit; the keyboard extension is a thin adapter, as `CaptureSession` is for
screenshots.

- **`KeyboardSession`** (kit, `Keyboard/`) holds the composition, the suggestions and what to insert.
  The extension forwards key taps, renders `suggestions`, and writes the returned text to the host
  field. It collects through the same `VocabularyStore.collect` the screenshot path uses, with
  `origin: .keyboard`; the typed text goes in the occasion's existing `translation` field, so
  the store schema does not change.
- **Suggestions**: after a 0.4 s typing pause, Apple's translation leads and up to five dictionary words
  follow (`LearningLanguage.words(meaning:limit:)`, an FTS5 search of the bundled dictionary with jieba
  frequencies, MIT). Any typed word, phrase or sentence is translated with `AppleTranslator` with the pair reversed
  (source = native, target = learning), behind a new `TextTranslating` protocol so tests use a fake.
  It runs once typing has paused for 0.4 s, to save compute; a spinner shows meanwhile. The
  a text of more than four words is only translated.
- **Splitting an insertion into words** is the existing `language.segmenter` and `isLearnable`
  (`Collector` gains a keyboard entry point, `Collector.occasion(inserting:typed:...)`).
- **Shared storage (FR-020)**: turn the App Group on (done in `project.yml`), open the store and the
  language settings from the group, and run `StoreMigration` once at launch to move the old
  container's store into the group (SC-008). The local-store fallback in `AppServices` and
  `VocabularyStore.local` are deleted once the migration has its own way of reading the old file.
- **Extension target** `LiteracyKeyboard` in `project.yml` (`RequestsOpenAccess: true`, same App
  Group). UI is SwiftUI in a `UIInputViewController`. A `NoNetworkTests` scan also covers
  `Keyboard/` (FR-023).
- **Setup (FR-026)**: a keyboard section in `SetupView` that reads whether the keyboard is enabled
  from the active input modes.

## Constitution Check

- I On-device: nothing leaves the phone. Persisted: the inserted text, its reading and the typed
  text (the "text typed to produce the word", allowed); nothing else. Sends nothing. Pass.
- II Apple frameworks: Translation, SQLite FTS5, NaturalLanguage, UIKit/SwiftUI. New data: jieba
  word frequencies (MIT), entered in `docs/LICENSES.md`. No code dependency. Pass.
- III Shared core: session, suggestions, collection and migration are in LiteracyKit; the store is
  in the App Group. Pass.
- IV Test-first: kit code written after failing tests. Keyboard behaviour is a device checklist
  (`quickstart.md`). Pass.
- V YAGNI: no prediction, no autocorrect, no second keyboard layout. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Keyboard/`: `KeyboardSession`, `KeyboardLayout`, `Suggestion`.
- `Dictionary/`: `CEDICTDictionary.words(meaning:limit:)`; `DictionaryFile` finds the one bundled copy; the dictionary lives in the `LiteracyDictionary`
  target, linked by the keyboard only, and the app opens it from the extension's bundle.
- `Translation/`: `TextTranslating`; `AppleTranslator` conforms.
- `Vocabulary/`: `StoreMigration`, `NewOccasion.translation`, keyboard sightings never skipped as
  duplicates, `familiarities(for:)`.
- `Languages/`: `LanguageSettingsStore` reads the group's defaults (copied once from the old ones).
- `tools/build_dict.py`: sense search table and frequency; jieba's `dict.txt` is fetched by the script.
- `Keyboard/` (repo root, next to `App/`): `KeyboardViewController`, key grid, suggestion bar.
- `App/Setup/SetupView.swift`: keyboard section. `App/AppServices.swift`: group store, migration.

## Risks

- Translation inside a keyboard extension is unproven (research R2). D1 is run first; if it fails
  the keyboard falls back to word suggestions and the owner decides about sentences.
- Without sharing permission the group container may be unreachable, so the keyboard could not read
  the language pair (research R4). D6 decides.
