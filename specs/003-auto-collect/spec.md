# Feature Specification: Auto-collect Words, Sightings & Familiarity

**Feature Branch**: `003-auto-collect`

**Created**: 2026-09-28

**Status**: Draft

**Input**: User description: "For the screenshot translates, we should auto-add everything to the
to learn list. Don't give them the option to select what to learn and what not to learn. When
words are appearing multiple times, add it to each saved word's 'frequency' list, and for each
saved word add a scale of familiarity, so a simple phrase like 'yi ge (one)' is fully familiar
and very common, which means we shouldn't learn it as frequently. I am not designing the
learning part yet, just still accumulating the list of words to learn."

Decisions confirmed with the owner on 2026-09-28: every sighting keeps full context (passage
text and cropped image); familiarity is set by hand for now (automatic assessment comes with the
learning phase's tests); familiarity replaces the Now / Later / Rarely tiers from 001; the
keyboard becomes spec 004 and builds on this.

This spec amends 001 (screenshot translate) and requires amending constitution principle I,
which today persists only what the user explicitly saves.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Every word on a translated screen is collected automatically (Priority: P1)

The user presses the trigger on a Chinese screen. As the translated view appears, every Chinese
word on it is added to the To Learn list without any tap. New words become new entries; words
already in the list get one more sighting. The user just reads; the list grows by itself.

**Why this priority**: The owner's goal right now is accumulating the list. Removing selection
removes the only effort the screenshot channel still asked for.

**Independent Test**: With an empty list, translate a screen containing 一个 twice in different
passages plus 火车站 once; confirm both words are in the list without any tap, 一个 with 2
sightings and 火车站 with 1, each sighting showing its passage and crop.

**Acceptance Scenarios**:

1. **Given** a translated view opens, **When** its passages are recognized, **Then** every
   Chinese word with a dictionary entry in every passage is added to To Learn, with no action by
   the user.
2. **Given** a word not yet in To Learn, **When** it is collected, **Then** a new entry is created
   with its pinyin, definitions, familiarity "Unfamiliar", and one sighting.
3. **Given** a word already in To Learn, **When** it is collected again, **Then** a new sighting
   is added to its entry; its familiarity is unchanged.
4. **Given** a word appears twice in the same passage, **When** collected, **Then** it gets one
   sighting for that passage; in two passages, two sightings.
5. **Given** the translated view, **When** collection finishes, **Then** the view shows a short
   summary ("12 words · 3 new") without blocking reading.
6. **Given** the word sheet for a passage, **When** it opens, **Then** it shows the passage, its
   translation and its words with pinyin and definition, each marked new or "seen N times";
   there are no selection checkboxes, "Save", "Add all" or "Add all on screen" controls.

---

### User Story 2 - Correct a wrong word split (Priority: P2)

The segmenter split 一个 into 一 and 个. In the word sheet the user merges them; 一个 gains the
sighting for this passage, and 一 and 个 lose theirs. The reverse works for splitting.

**Why this priority**: With automatic collection, a wrong split adds wrong words with no chance
to deselect them; correction is now the only way to keep the list accurate.

**Independent Test**: Translate a passage where a word is split wrongly, merge it in the word
sheet, and confirm the list holds the merged word with this sighting and the parts no longer
count this passage.

**Acceptance Scenarios**:

1. **Given** the word sheet, **When** the user merges two adjacent words, **Then** the merged word
   gains a sighting for this passage and each part loses its sighting for this passage.
2. **Given** the word sheet, **When** the user splits a word into single characters, **Then**
   each character gains a sighting for this passage and the original loses its sighting.
3. **Given** a correction leaves an entry with no sightings, **When** the correction is applied,
   **Then** that entry is removed from To Learn.

---

### User Story 3 - Rate familiarity (Priority: P3)

In the To Learn list the user marks 一个 as "Fully familiar" and leaves 便宜 at "Unfamiliar".
The learning phase (a later spec) will use this to show familiar words rarely.

**Why this priority**: Separates words the user already knows from words to learn, now that the
list takes in everything. Useful once Story 1 is filling the list.

**Independent Test**: Set three words to different familiarity levels, filter the list by level,
relaunch, and confirm the levels persist.

**Acceptance Scenarios**:

1. **Given** an entry, **When** the user sets its familiarity (from the list row or the entry
   detail), **Then** it shows the new level, and the level persists.
2. **Given** the list, **When** the user filters by familiarity level, **Then** only entries at
   that level are shown.
3. **Given** a word marked "Fully familiar", **When** it is collected again, **Then** it gains a
   sighting and stays "Fully familiar".

---

### User Story 4 - See how often words turn up (Priority: P4)

The user opens the To Learn list and sorts by "Most seen". Words they meet all the time are at
the top, each showing a sighting count. Opening one lists every sighting, newest first, with its
passage, crop, origin and date.

**Why this priority**: Makes the collected frequency visible and useful before the learning phase
exists; the data is already recorded by Story 1.

**Independent Test**: With words seen 1, 3 and 7 times, sort by "Most seen" and confirm the order
7, 3, 1 and the counts; open the top one and see all 7 sightings.

**Acceptance Scenarios**:

1. **Given** the list, **When** the user chooses "Most seen", **Then** entries are ordered by
   sighting count, highest first; "Newest" (by first sighting) remains available and default.
2. **Given** any entry, **When** shown in the list, **Then** it shows its sighting count and
   familiarity.
3. **Given** an entry, **When** opened, **Then** all its sightings are listed newest first, each
   as an example: passage text, its pinyin, its English translation, cropped image, origin and
   date.
4. **Given** the translation language data is missing, or the view was closed before a passage
   was translated, **When** its sighting is shown, **Then** it has no English line; everything
   else is shown.

---

### Edge Cases

- **Same screen translated twice**: each translation is a separate occasion; sightings are added
  again. De-duplicating repeat screenshots is out of scope.
- **Words without a dictionary entry** (OCR errors, most names): not collected; still shown in
  the word sheet as "no definition".
- **Punctuation, numbers, Latin text**: never collected (as 001).
- **Translation data missing**: collection does not depend on translation; words are still
  collected.
- **Screen with no Chinese**: nothing collected; the view says so (as 001).
- **Translated view closed before collection finishes**: whatever was collected stays; nothing
  is half-written.
- **Screen containing private messages**: its passages and crops are stored as sightings; this is
  the owner's accepted trade-off (see Assumptions and the constitution amendment).
- **Removing an unwanted entry** (e.g., a word from a misread): the user can delete an entry and
  all its sightings from the entry detail, after confirming.

## Requirements *(mandatory)*

### Functional Requirements

**Automatic collection (amends 001 FR-010 – FR-013b)**

- **FR-001**: When a translated view's passages are recognized, the system MUST add every Chinese
  word that has a dictionary entry, in every passage, to To Learn without user action.
- **FR-002**: Collection MUST NOT wait for translation and MUST NOT delay showing the translated
  view.
- **FR-003**: A word not yet in To Learn MUST become a new entry with pinyin, definitions,
  familiarity "Unfamiliar", learning status "new", and one sighting.
- **FR-004**: A word already in To Learn MUST gain one sighting per passage it appears in; its
  familiarity MUST NOT change.
- **FR-005**: Each sighting MUST record the passage text, a cropped image of the passage area, the
  capture origin (screenshot), and the date. Every sighting is kept as an example; there is no
  limit per word.
- **FR-005a**: Each sighting MUST record the passage's pinyin (tone marks, one group per word, as
  segmented; non-Chinese text kept as is), updated when the user merges or splits words in it.
- **FR-005b**: Each sighting MUST record the passage's English translation once it is available
  (the same on-device translation shown on screen); a sighting without one is still valid.
- **FR-006**: The translated view MUST show, unobtrusively, how many words were collected and how
  many were new.
- **FR-007**: The word sheet MUST NOT offer word selection, Save, "Add all" or "Add all on
  screen"; each word row MUST show "new" or its sighting count.

**Correction**

- **FR-008**: Merging or splitting words in the word sheet MUST move this passage's sightings to
  the resulting words and remove them from the original words.
- **FR-009**: An entry left with no sightings MUST be removed.

**Familiarity (replaces 001 tiers, FR-016, FR-016a, FR-018)**

- **FR-010**: Each entry MUST have a familiarity level on a 5-point scale: 1 Unfamiliar,
  2 Recognize, 3 Know, 4 Confident, 5 Fully familiar. New entries start at 1.
- **FR-011**: Users MUST be able to set an entry's familiarity from the list row and from the
  entry detail.
- **FR-012**: Users MUST be able to filter the list by familiarity level.
- **FR-013**: The priority tier (Now / Later / Rarely) and its push-back / bring-forward controls
  MUST be removed.
- **FR-014**: Familiarity MUST only change when the user changes it in this feature.

**Frequency**

- **FR-015**: Each entry MUST show its sighting count in the list.
- **FR-016**: Users MUST be able to sort the list by "Newest" (first sighting, default) or "Most
  seen" (sighting count).
- **FR-017**: Entry detail MUST list all sightings newest first with passage text, pinyin, English
  translation (when recorded), crop, origin and date. Sightings imported from 001 have no stored
  pinyin; it is derived from the passage text when shown.

**Removal**

- **FR-018**: Users MUST be able to delete an entry and all its sightings from the entry detail,
  after a confirmation. (Amends 001 FR-016, which offered no deletion.)

**Existing data**

- **FR-019**: Existing entries MUST be kept. Each existing source becomes a sighting. Existing
  tiers map to familiarity: Now → 1 Unfamiliar, Later → 3 Know, Rarely → 5 Fully familiar.

**Privacy (unchanged from 001)**

- **FR-020**: The full screenshot and its translated rendering MUST still never be persisted, and
  nothing collected may leave the device.

### Key Entities

- **To Learn Entry**: one word. Characters (unique), pinyin, definitions, familiarity (1–5),
  learning status (reserved for the learning phase), date first seen, and one or more
  Sightings. Replaces the tier with familiarity.
- **Sighting** (was Source in 001): one occasion the word was met, kept as an example. Passage
  text, its pinyin, its English translation (optional), cropped image of the passage area,
  capture origin (screenshot; keyboard in 004), date. Shared by every word in the passage.
- **Passage** (transient): unchanged from 001.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After a screen is translated, 100% of its dictionary words are in the To Learn list
  with zero taps.
- **SC-002**: Showing the translated view is no slower than before this feature (within 0.1 s of
  the 001 measurement on the same screen).
- **SC-003**: Collection for a typical screen (≤ 20 passages) completes within 2 seconds of the
  translated view appearing.
- **SC-004**: For a word seen N times across screens, its entry shows exactly N sightings.
- **SC-005**: Setting a word's familiarity takes at most 2 taps from the list.
- **SC-006**: After one week of normal use, storage for collected sightings stays under 200 MB.
- **SC-007**: After migration, every pre-existing word and source is present, with familiarity
  mapped as FR-019.

## Assumptions

- Same user, device and language pair as 001.
- The owner accepts that the text and cropped images of every translated screen are stored on
  the device, including private messages. Constitution principle I is amended to allow this
  before planning; the full screenshot is still never kept and nothing leaves the device.
- Storage grows with use; crops are small (one passage area) and words in the same passage can
  share one crop. No cleanup policy in this feature beyond manual entry deletion.
- Familiarity is manual until the learning phase introduces tests that assess it. Word
  commonness (corpus frequency) is not used in this feature.
- The learning phase (how familiarity and sighting counts drive practice) is a later spec.
- The keyboard (spec 004) collects into the same list using sightings and familiarity.
