# Spec 001: Screenshot Translate & Capture

**Status**: Implemented; device checklist open. **Amended by**: 005 (language pair: "learning
language" and "native language" below are the pair the user chose), 009 (card mode, with its own
FR-006 discard bound). **Absorbs** the former spec 003 (auto-collect); its old IDs map in
`collection-id-map.md`.

Reading is the first capture channel. The user takes a screenshot of an app or screen in the
language they are learning. The app shows it back with the text translated, in place, into their
native language, and adds every word on it to a "To Learn" list, each with the sentence and a crop
of where it was met. The screenshot itself is discarded.

This spec also owns the rules every capture channel follows (FR-021–FR-040): 002 (Viewing), 003
(Listening), 004 (Writing) and 009 (the card) each say only what they capture and what their
sighting stores, then collect under these rules.

**Decisions** (owner): v1 supports English as the native language and Simplified Chinese as the
learning language only (2026-09-29); every word captured by every channel is collected
automatically, with no choosing (2026-09-28); every sighting keeps passage text and crop;
familiarity is set by hand until the learning phase; familiarity replaces the earlier priority
tiers (2026-09-28); Back Tap dropped as a trigger (2026-09-28).

## User Stories

### US1 - Read any screen in your native language with one press (P1)

1. **Given** a screen in the learning language, **When** the trigger is pressed, **Then** literacy
   shows it with every recognized passage overlaid by its translation at the same position.
2. **Given** the translated view, **When** the user toggles (button or press-and-hold), **Then**
   the original is shown; toggling back restores the translation.
3. **Given** the translated view, **When** it is closed, **Then** the screenshot and its rendering
   are gone for good.
4. **Given** setup is complete and the phone is offline, **When** the trigger is pressed,
   **Then** everything still works.

### US2 - Word breakdown for a passage (P2)

1. **Given** the translated view, **When** a passage is tapped, **Then** the sheet lists one row
   per word (the word, its reading aid, its first definition) and each shows "new" or "seen N
   times"; punctuation, numbers and text in other languages are not words.
2. **Given** a wrong split, **When** the user merges adjacent words or splits a word into its
   smallest units, **Then** the rows show lookups for the corrected words.
3. **Given** a word not in the dictionary, **Then** it shows "no definition".
4. **Then** the sheet has no selection or save controls.

The reading aid depends on the learning language: pinyin for Chinese; for another language,
whatever way of pronouncing, reading or typing its words suits it (for example phonetics).

### US3 - Browse and search the To Learn list (P3)

1. **Given** saved words, **When** literacy opens without a screenshot, **Then** the list shows
   newest first with an entry count.
2. **Given** a search, **Then** entries matching the word, its reading aid (tone marks optional
   where the language has them) or its definition are shown.
3. **Given** an entry, **When** opened, **Then** its sightings are listed newest first: passage, its
   reading, its translation (if any), crop (if any), origin, date.

### US4 - First-run setup (P4)

Setup walks through the capture trigger and the translation-data download, showing which steps
are done; afterwards it stays reachable from settings.

1. **Given** a fresh install, **Then** setup explains and links each step and shows completion.
2. **Given** translation data is missing, **Then** setup offers the system download.
3. **Given** setup is complete, **When** literacy opens, **Then** the To Learn list is shown.

### US5 - Every word from any capture is collected (P1)

1. **When** a capture channel yields text, **Then** every learnable word with a dictionary entry is
   added with no user action.
2. **Given** a new word, **Then** its entry has readings, definitions, familiarity 1, one sighting.
3. **Given** a known word, **Then** it gains a sighting; familiarity is unchanged.
4. **Given** a word twice in one passage, **Then** one sighting; in two passages, two.
5. **When** collection finishes, **Then** the view shows "12 words · 3 new" without blocking.

### US6 - Correct a wrong word split (P2)

Automatic collection makes the word sheet's merge/split the only way to fix the list.

1. **When** two words are merged, **Then** the result gains this passage's sighting and the parts
   lose theirs.
2. **When** a word is split into its smallest units, **Then** each unit gains it and the word loses
   it.
3. **Given** an entry left with no sightings, **Then** it is removed.

### US7 - Rate familiarity (P3)

1. **When** familiarity is set (list row or detail), **Then** it shows and persists.
2. **When** the list is filtered by level, **Then** only that level is shown.
3. **Given** a "Fully familiar" word collected again, **Then** it gains a sighting and keeps its
   level.

### US8 - See how often words turn up (P4)

1. **When** "Most seen" is chosen, **Then** entries sort by sighting count; "Newest" stays the
   default.
2. **Then** each row shows sighting count and familiarity.
3. **Given** a sighting whose translation never arrived, **Then** it has no translation line.

### Edge Cases

- Version 1 supports English as the native language and Simplified Chinese as the learning
  language only; other languages are out of scope.
- The learning language is not found on screen → show a prompt saying the language was not
  detected, and offer to close; nothing is collected.
- Translation data missing → original shown, passages still tappable, word sheet works, banner
  offers the download; collection still happens.
- Long translations → shrink, then truncate; full text in the word sheet.
- Passages mixing the learning language with other text → only words of the learning language are
  words.
- Script variants of the learning language that the app does not target (for example Traditional
  Chinese characters) → out of scope; whatever is recognized is handled the same way.
- Same screen translated twice → sightings added again (no de-duplication).
- Word without a dictionary entry → not collected; shown as "no definition".
- View closed mid-collection → what was collected stays; nothing half-written.
- Private content on screen → its passages and crops are stored (accepted trade-off, constitution I).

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
- **FR-011**: A saved word stores the word, its reading aid, definitions, and its sightings; a
  sighting stores the passage text, passage crop (if any), origin, date. No per-word limit.
- **FR-012**: A word is stored at most once per list.

**To Learn list**

- **FR-014**: Opening without a screenshot shows the list, newest first.
- **FR-015**: Search by the word, its reading aid (tone marks optional where the language has
  them) and its definition.
- **FR-017**: The list is stored so every capture channel and the learning phase share it.

**Setup & attribution**

- **FR-019**: First-run setup covers the capture trigger and translation data, with completion
  state.
- **FR-020**: Show the dictionary's attribution as its licence requires.

**Collection (every capture channel)**

- **FR-021**: When a capture yields passages, add every learnable dictionary word in every passage
  without user action.
- **FR-022**: Collection neither waits for translation nor delays the view.
- **FR-023**: A new word becomes an entry: readings, definitions, familiarity 1, learning status
  "new", one sighting.
- **FR-024**: A known word gains one sighting per passage; familiarity unchanged.
- **FR-025**: A sighting records the passage's reading (one group per word as segmented; other
  text as is), updated on merge/split; none for a language without a reading aid.
- **FR-026**: A sighting records the passage's translation once available; it is optional.
- **FR-027**: The view shows, unobtrusively, words collected and how many are new.
- **FR-028**: The word sheet has no selection, Save or Add-all controls; rows show "new" or a
  count.
- **FR-029**: Merge/split moves this passage's sightings to the resulting words.
- **FR-030**: An entry with no sightings is removed.

**Familiarity**

- **FR-031**: Each entry has familiarity 1 Unfamiliar · 2 Recognize · 3 Know · 4 Confident ·
  5 Fully familiar; new entries start at 1.
- **FR-032**: Set it from the list row and from the detail.
- **FR-033**: Filter the list by familiarity.
- **FR-034**: There are no priority tiers; familiarity is the only rating.
- **FR-035**: Familiarity changes only when the user changes it.

**Frequency & removal**

- **FR-036**: Rows show sighting count.
- **FR-037**: Sort by "Newest" (first sighting, default) or "Most seen".
- **FR-038**: Detail lists sightings newest first with passage, reading, translation (if any),
  crop (if any), origin, date.
- **FR-039**: Delete an entry and its sightings from the detail, after confirmation.
- **FR-040**: Data saved before automatic collection is kept: each earlier source becomes a
  sighting; the old tiers map Now → 1, Later → 3, Rarely → 5.

### Key Entities

- **To Learn Entry**: one word in one language pair's list (005): the word (unique per list),
  readings, definitions, familiarity, learning status (reserved), first-seen date, sightings.
- **Sighting**: one occasion the word was met, shared by every word in that passage: passage text,
  reading, translation?, crop?, origin (reading, writing, viewing, listening), date.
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
- **SC-008**: 100% of a screen's dictionary words are collected with zero taps.
- **SC-009**: The view appears within 0.1 s of its time before collection existed, on the same
  screen.
- **SC-010**: Collection for ≤ 20 passages finishes within 2 s of the view appearing.
- **SC-011**: A word seen N times shows exactly N sightings.
- **SC-012**: Setting familiarity takes ≤ 2 taps from the list.
- **SC-013**: A week of normal use stores < 200 MB of sightings.
- **SC-014**: After migration, every earlier word and source is present, mapped per FR-040.

## Assumptions

- Single owner on their own phone; nothing here blocks a store release later.
- Definitions are dictionary definitions, not context meanings.
- Crops are one passage each and shared by the words in it; no storage cap or cleanup beyond
  deletion in v1. No sync beyond device backup.
- Corpus frequency is not used. How familiarity and counts drive practice is the learning phase's
  spec.
- Setup may be instructions plus links.

## Platform Notes (iOS)

- iPhone, iOS 26+. Capture trigger: a "Translate Screen" Shortcut (screenshot → the app's App
  Intent) on the Action button. Translation data: the Translation framework's language-pack
  download.
