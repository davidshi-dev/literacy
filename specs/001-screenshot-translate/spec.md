# Feature Specification: Screenshot Translate

**Feature Branch**: `001-screenshot-translate` · **Created**: 2026-09-28

**Status**: Implemented; device checklist open. Amended by 003 (automatic collection,
familiarity), 005 (language pair; "Chinese"/"English" below mean learning/native language) and 009
(card mode: a second presentation over the source app, with its own FR-006 discard bound).

**Input**: "On iOS, capture whatever is on screen with one press (Action button or Back Tap), show
that screenshot back with its Simplified Chinese text translated to English in place, and let me
save individual words from it to my 'to learn' dictionary. Keep the source sentence and a cropped
image of where the word came from; discard the screenshot itself."

## User Scenarios & Testing

### US1 - Read any screen in English with one press (P1)

In any app showing Chinese, the user presses the capture trigger; literacy opens on that screen
with each Chinese passage overlaid by its English translation in place. This is the core loop.

**Independent Test**: Press the trigger on a Chinese screen; English appears over each passage and
the toggle works.

1. **Given** a Chinese screen, **When** the trigger is pressed, **Then** literacy shows it with
   every recognized passage overlaid by its translation at the same position.
2. **Given** the translated view, **When** the user toggles (button or press-and-hold), **Then**
   the original is shown; toggling back restores the translation.
3. **Given** the translated view, **When** it is closed, **Then** the screenshot and its rendering
   are gone for good.
4. **Given** setup is complete and the device is offline, **When** the trigger is pressed,
   **Then** everything still works.

### US2 - Word breakdown for a passage (P2)

Tapping a passage opens a sheet with the passage, its translation and its words, each with pinyin
and a definition. (Collection is automatic, see 003.)

**Independent Test**: Tap a passage; its words are listed with pinyin and definitions; merging two
refreshes the lookup.

1. **Given** the translated view, **When** a passage is tapped, **Then** the sheet lists one row
   per word (characters, pinyin, first definition); punctuation, numbers and Latin text are not
   words.
4. **Given** a wrong split, **When** the user merges adjacent words or splits a word into
   characters, **Then** the rows show lookups for the corrected words.
5. **Given** a word not in the dictionary, **Then** it shows "no definition".

*(Scenarios 2, 3, 6, 7 superseded by 003.)*

### US3 - Browse and search the To Learn list (P3)

Opening literacy directly shows the To Learn list, newest first, searchable, with each entry's
sources. (Familiarity and deletion: 003.)

**Independent Test**: Search a saved word by pinyin, open it, see its sources; relaunch and the
list is intact.

1. **Given** saved words, **When** literacy opens without a screenshot, **Then** the list shows
   newest first with an entry count.
2. **Given** a search, **Then** entries matching characters, pinyin (tone marks optional) or
   English are shown.
3. **Given** an entry, **When** opened, **Then** each source shows passage, crop and date.

*(Scenarios 4–7 superseded by 003.)*

### US4 - First-run setup (P4)

Setup walks through the capture trigger and the translation-data download, showing which steps
are done; afterwards it stays reachable from settings.

**Independent Test**: On a fresh install, follow setup; the trigger then works from another app.

1. **Given** a fresh install, **Then** setup explains and links each step and shows completion.
2. **Given** translation data is missing, **Then** setup offers the system download.
3. **Given** setup is complete, **When** literacy opens, **Then** the To Learn list is shown.

### Edge Cases

- No Chinese on screen → "No Chinese text found", offer to close.
- Translation data missing → original shown, passages still tappable, word sheet works, banner
  offers the download.
- Long translations → shrink, then truncate; full text in the word sheet.
- Mixed Chinese/English passages → only Chinese words are words.
- Traditional characters → out of scope; whatever is recognized is handled the same way.
- Trigger pressed while a translated view is open → the new screenshot replaces it.

## Requirements

**Capture & display**

- **FR-001**: Accept a screenshot from the capture trigger and open straight to its translated view.
- **FR-002**: Recognize Chinese text as passages with on-screen positions.
- **FR-003**: Translate each passage and draw the translation over its position.
- **FR-004**: Toggle between translated and original.
- **FR-005**: Recognition, translation, segmentation and lookup work offline after setup.

**Privacy**

- **FR-006**: Never persist the full screenshot or its rendering (nor save to the photo library);
  discard on close or replace.
- **FR-007**: Never send captured content off the device.

**Words**

- **FR-008**: Tapping a passage shows it, its translation, and its words with pinyin and
  definitions from a bundled dictionary.
- **FR-009**: Merge adjacent words / split a word into characters, with lookups refreshed.
- **FR-010**: *Superseded by 003 FR-001, FR-007.*
- **FR-011**: A saved word stores characters, pinyin, definitions, and a source: passage text,
  passage crop, origin, date.
- **FR-012**: A word is stored at most once per list (repeat sightings: 003 FR-004).
- **FR-013**, **FR-013a**, **FR-013b**: *Superseded by 003 FR-006, FR-007.*

**To Learn list**

- **FR-014**: Opening without a screenshot shows the list, newest first.
- **FR-015**: Search by characters, pinyin (tone marks optional) and English.
- **FR-016**, **FR-016a**, **FR-018**: *Superseded by 003 FR-010–FR-014, FR-018.* Viewing an
  entry's sources remains required.
- **FR-017**: The list is stored so other capture channels and the learning phase share it.

**Setup & attribution**

- **FR-019**: First-run setup covers the capture trigger and translation data, with completion
  state.
- **FR-020**: Show the dictionary's attribution as its licence requires.

### Key Entities

- **To Learn Entry**: one word; characters (unique per list), pinyin, definitions, first-seen
  date, sources. (003 adds familiarity.)
- **Source** (003: Sighting): passage text, passage crop, origin, date.
- **Passage** (transient): recognized text, position, translation; lives only while the view is
  open.

## Success Criteria

- **SC-001**: Translated view fully shown < 3 s for ≤ 20 passages. **Unmet (2026-09-28):** 12
  lines → first English 1.1–1.5 s, all 4.4–4.7 s; on-device translation is ~290 ms/line, serial.
- **SC-002**: ≥ 90% of visible passages recognized across a 20-screenshot reference set.
- **SC-003**: *Superseded by 003 SC-001.*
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
