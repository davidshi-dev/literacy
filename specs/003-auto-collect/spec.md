# Feature Specification: Auto-collect Words, Sightings & Familiarity

**Feature Branch**: `003-auto-collect` · **Created**: 2026-09-28

**Status**: Implemented; device checklist open. Amends 001; lists are per language pair (005).

**Input**: "For the screenshot translates, we should auto-add everything to the to learn list.
Don't give them the option to select what to learn and what not to learn. When words are appearing
multiple times, add it to each saved word's 'frequency' list, and for each saved word add a scale
of familiarity, so a simple phrase like 'yi ge (one)' is fully familiar and very common, which
means we shouldn't learn it as frequently. I am not designing the learning part yet, just still
accumulating the list of words to learn."

Owner decisions (2026-09-28): every sighting keeps passage text and crop; familiarity is manual
until the learning phase; familiarity replaces 001's tiers; the keyboard (004) builds on this.

## User Scenarios & Testing

### US1 - Every word on a translated screen is collected (P1)

As the translated view appears, every dictionary word on it is added to To Learn with no tap: new
words become entries, known words gain a sighting.

**Independent Test**: From an empty list, translate a screen with 一个 in two passages and 火车站
once; 一个 has 2 sightings, 火车站 1, each with passage and crop.

1. **When** passages are recognized, **Then** every learnable word with a dictionary entry is
   added, with no user action.
2. **Given** a new word, **Then** its entry has readings, definitions, familiarity 1, one sighting.
3. **Given** a known word, **Then** it gains a sighting; familiarity is unchanged.
4. **Given** a word twice in one passage, **Then** one sighting; in two passages, two.
5. **When** collection finishes, **Then** the view shows "12 words · 3 new" without blocking.
6. **Given** the word sheet, **Then** each word shows "new" or "seen N times"; no selection or save
   controls.

### US2 - Correct a wrong word split (P2)

Merging 一 + 个 into 一个 in the word sheet moves this passage's sighting to 一个; splitting does the
reverse. With automatic collection, correction is the only way to keep the list accurate.

**Independent Test**: Merge a wrong split; the merged word has this sighting, the parts don't.

1. **When** two words are merged, **Then** the result gains this passage's sighting and the parts
   lose theirs.
2. **When** a word is split into characters, **Then** each character gains it and the word loses
   it.
3. **Given** an entry left with no sightings, **Then** it is removed.

### US3 - Rate familiarity (P3)

The user marks 一个 "Fully familiar"; the learning phase will show familiar words rarely.

**Independent Test**: Set three levels, filter by level, relaunch; levels persist.

1. **When** familiarity is set (list row or detail), **Then** it shows and persists.
2. **When** the list is filtered by level, **Then** only that level is shown.
3. **Given** a "Fully familiar" word collected again, **Then** it gains a sighting and keeps its
   level.

### US4 - See how often words turn up (P4)

Sorting by "Most seen" puts frequent words first; an entry lists every sighting as an example.

**Independent Test**: Words seen 1, 3, 7 times sort 7, 3, 1; the top one lists 7 sightings.

1. **When** "Most seen" is chosen, **Then** entries sort by sighting count; "Newest" stays default.
2. **Then** each row shows sighting count and familiarity.
3. **When** an entry is opened, **Then** sightings are listed newest first: passage, its pinyin,
   its translation, crop, origin, date.
4. **Given** a sighting whose translation never arrived, **Then** it has no translation line.

### Edge Cases

- Same screen translated twice → sightings added again (no de-duplication).
- Words without a dictionary entry → not collected; shown as "no definition".
- Punctuation, numbers, Latin text → never collected.
- Translation data missing → collection still happens.
- View closed mid-collection → what was collected stays; nothing half-written.
- Private messages on screen → their passages and crops are stored (owner's accepted trade-off,
  constitution I).
- Unwanted entry → delete it with its sightings from the detail, after confirming.

## Requirements

**Collection** (amends 001 FR-010–FR-013b)

- **FR-001**: When passages are recognized, add every learnable dictionary word in every passage
  without user action.
- **FR-002**: Collection neither waits for translation nor delays the view.
- **FR-003**: A new word becomes an entry: readings, definitions, familiarity 1, learning status
  "new", one sighting.
- **FR-004**: A known word gains one sighting per passage; familiarity unchanged.
- **FR-005**: A sighting records passage text, passage crop, origin, date. No per-word limit.
- **FR-005a**: A sighting records the passage's reading (one group per word as segmented; other
  text as is), updated on merge/split.
- **FR-005b**: A sighting records the passage's translation once available; it is optional.
- **FR-006**: The view shows, unobtrusively, words collected and how many are new.
- **FR-007**: The word sheet has no selection, Save or Add-all controls; rows show "new" or a
  count.

**Correction**

- **FR-008**: Merge/split moves this passage's sightings to the resulting words.
- **FR-009**: An entry with no sightings is removed.

**Familiarity** (replaces 001 FR-016, FR-016a, FR-018)

- **FR-010**: Each entry has familiarity 1 Unfamiliar · 2 Recognize · 3 Know · 4 Confident ·
  5 Fully familiar; new entries start at 1.
- **FR-011**: Set it from the list row and from the detail.
- **FR-012**: Filter the list by familiarity.
- **FR-013**: 001's tiers and their controls are removed.
- **FR-014**: Familiarity changes only when the user changes it.

**Frequency**

- **FR-015**: Rows show sighting count.
- **FR-016**: Sort by "Newest" (first sighting, default) or "Most seen".
- **FR-017**: Detail lists sightings newest first with passage, reading, translation (if any),
  crop, origin, date. Sightings imported from 001 derive their reading when shown.

**Removal & existing data**

- **FR-018**: Delete an entry and its sightings from the detail, after confirmation.
- **FR-019**: Keep existing entries; each 001 source becomes a sighting; tiers map Now → 1,
  Later → 3, Rarely → 5.

**Privacy**

- **FR-020**: Full screenshots are still never persisted; nothing leaves the device.

### Key Entities

- **To Learn Entry**: one word in one pair's list: characters, readings, definitions, familiarity,
  learning status (reserved), first-seen date, sightings.
- **Sighting**: one occasion the word was met, kept as an example: passage text, reading,
  translation?, crop?, origin, date. Shared by every word in the passage.

## Success Criteria

- **SC-001**: 100% of a screen's dictionary words are collected with zero taps.
- **SC-002**: The view appears within 0.1 s of 001's time on the same screen.
- **SC-003**: Collection for ≤ 20 passages finishes within 2 s of the view appearing.
- **SC-004**: A word seen N times shows exactly N sightings.
- **SC-005**: Setting familiarity takes ≤ 2 taps from the list.
- **SC-006**: A week of normal use stores < 200 MB of sightings.
- **SC-007**: After migration, every earlier word and source is present, mapped per FR-019.

## Assumptions

- Storage grows with use; words in one passage share one crop; no cleanup beyond deletion.
- Word commonness (corpus frequency) is not used here.
- How familiarity and counts drive practice is the learning phase's spec.
