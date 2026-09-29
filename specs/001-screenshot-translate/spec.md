# Feature Specification: Screenshot Translate

**Feature Branch**: `001-screenshot-translate` · **Created**: 2026-09-28

**Status**: Implemented; device checklist open. Amended 2026-09-29 to be language-agnostic (owner
request; v1: English native, Simplified Chinese learning only). Amended by 005 (language pair; "learning language"
and "native language" below are the pair the user chose) and 009 (card mode: a second presentation
over the source app, with its own FR-006 discard bound).

**Input**: "Capture whatever is on screen with one press. The user takes a screenshot of an app or
screen in the language they are learning; the app shows it back with the text translated, in
place, into their native language, and lets them save individual words from it to a 'to learn'
list. Keep the source sentence and a cropped image of where the word came from; discard the
screenshot itself."

## User Scenarios & Testing

### US1 - Read any screen in your native language with one press (P1)

In any app showing the language the user is learning, the user presses the capture trigger;
literacy opens on that screen with each passage of that language overlaid by its translation into
the user's native language, in place. This is the core loop.

**Independent Test**: Press the trigger on a screen in the learning language; the translation
appears over each passage and the toggle works.

1. **Given** a screen in the learning language, **When** the trigger is pressed, **Then** literacy
   shows it with every recognized passage overlaid by its translation at the same position.
2. **Given** the translated view, **When** the user toggles (button or press-and-hold), **Then**
   the original is shown; toggling back restores the translation.
3. **Given** the translated view, **When** it is closed, **Then** the screenshot and its rendering
   are gone for good.
4. **Given** setup is complete and the phone is offline, **When** the trigger is pressed,
   **Then** everything still works.

### US2 - Word breakdown for a passage (P2)

Tapping a passage opens a sheet with the passage, its translation and its words, each with a
reading aid and a definition. The reading aid depends on the learning language: pinyin for
Chinese; for another language, whatever way of pronouncing, reading or typing its words suits it
(for example phonetics). Words are collected automatically.

**Independent Test**: Tap a passage; its words are listed with reading aids and definitions;
merging two refreshes the lookup.

1. **Given** the translated view, **When** a passage is tapped, **Then** the sheet lists one row
   per word (the word, its reading aid, its first definition); punctuation, numbers and text in
   other languages are not words.
4. **Given** a wrong split, **When** the user merges adjacent words or splits a word into its
   smallest units, **Then** the rows show lookups for the corrected words.
5. **Given** a word not in the dictionary, **Then** it shows "no definition".

### US3 - Browse and search the To Learn list (P3)

Opening literacy directly shows the To Learn list, newest first, searchable, with each entry's
sources.

**Independent Test**: Search a saved word by its reading aid, open it, see its sources; relaunch
and the list is intact.

1. **Given** saved words, **When** literacy opens without a screenshot, **Then** the list shows
   newest first with an entry count.
2. **Given** a search, **Then** entries matching the word, its reading aid (tone marks optional
   where the language has them) or its definition are shown.
3. **Given** an entry, **When** opened, **Then** each source shows passage, crop and date.

### US4 - First-run setup (P4)

Setup walks through the capture trigger and the translation-data download, showing which steps
are done; afterwards it stays reachable from settings.

**Independent Test**: On a fresh install, follow setup; the trigger then works from another app.

1. **Given** a fresh install, **Then** setup explains and links each step and shows completion.
2. **Given** translation data is missing, **Then** setup offers the system download.
3. **Given** setup is complete, **When** literacy opens, **Then** the To Learn list is shown.

### Edge Cases

- Version 1 supports English as the native language and Simplified Chinese as the learning
  language only (owner decision 2026-09-29); other languages are out of scope.
- The learning language is not found on screen → show a prompt saying the language was not
  detected, and offer to close.
- Translation data missing → original shown, passages still tappable, word sheet works, banner
  offers the download.
- Long translations → shrink, then truncate; full text in the word sheet.
- Passages mixing the learning language with other text → only words of the learning language are
  words.
- Script variants of the learning language that the app does not target (for example Traditional
  Chinese characters) → out of scope; whatever is recognized is handled the same way.

## Requirements

**Capture & display**

- **FR-001**: Accept a screenshot from the capture trigger and open straight to its translated view.
- **FR-002**: Recognize text in the learning language as passages with on-screen positions.
- **FR-003**: Translate each passage into the native language and draw the translation over its
  position.
- **FR-004**: Toggle between translated and original.
- **FR-005**: Recognition, translation, segmentation and lookup work offline after setup.
- **FR-005a**: When no text in the learning language is recognized, show a "language not detected"
  prompt instead of a translated view.

**Privacy**

- **FR-006**: Never persist the full screenshot or its rendering (nor save to the photo library);
  discard on close or replace.
- **FR-007**: Never send a captured screenshot off the device; recognized text and its translation
  may be sent, and bug reports and feature requests may include a screenshot the user attaches.

**Words**

- **FR-008**: Tapping a passage shows it, its translation, and its words with reading aids and
  definitions from a bundled dictionary.
- **FR-009**: Merge adjacent words / split a word into its smallest units, with lookups refreshed.
- **FR-011**: A saved word stores the word, its reading aid, definitions, and a source: passage
  text, passage crop, origin, date.
- **FR-012**: A word is stored at most once per list.

**To Learn list**

- **FR-014**: Opening without a screenshot shows the list, newest first.
- **FR-015**: Search by the word, its reading aid (tone marks optional where the language has
  them) and its definition.
- **FR-017**: The list is stored so other capture channels and the learning phase share it.

**Setup & attribution**

- **FR-019**: First-run setup covers the capture trigger and translation data, with completion
  state.
- **FR-020**: Show the dictionary's attribution as its licence requires.

### Key Entities

- **To Learn Entry**: one word; the word (unique per list), reading aid, definitions, first-seen
  date, sources.
- **Source**: passage text, passage crop, origin, date.
- **Passage** (transient): recognized text, position, translation; lives only while the view is
  open.

## Success Criteria

- **SC-001**: Translated view fully shown < 3 s for ≤ 20 passages. **Unmet (2026-09-28):** 12
  lines → first translation 1.1–1.5 s, all 4.4–4.7 s; on-device translation is ~290 ms/line,
  serial.
- **SC-002**: ≥ 90% of visible passages recognized across a 20-screenshot reference set.
- **SC-004**: ≥ 85% of reference-set words split correctly without correction.
- **SC-005**: App storage holds zero full screenshots after use.
- **SC-006**: Whole flow works in airplane mode after setup.
- **SC-007**: A week of real use collects ≥ 30 words with no blocking failure.

## Assumptions

- Single owner on their own phone; nothing here blocks a store release later.
- Definitions are dictionary definitions, not context meanings.
- Crops are one passage each; no storage cap or cleanup in v1. No sync beyond device backup.
- Setup may be instructions plus links.

## Platform Notes (iOS)

- iPhone, iOS 26+. Capture trigger: a "Translate Screen" Shortcut (screenshot → the app's App
  Intent) on the Action button (Back Tap dropped 2026-09-28). Translation data: the Translation
  framework's language-pack download.
