# Spec 003: Auto-collect Words, Sightings & Familiarity

**Status**: Implemented; device checklist open. **Depends on**: 001 (capture and translated view),
005 (each language pair has its own list).

Every word on a translated screen is added to the To Learn list automatically. Each time a word is
met it is recorded as a sighting (the passage, its crop, when), and the user rates how familiar
each word is. The learning phase, which will use these ratings and counts, is a later spec.

**Decisions** (owner, 2026-09-28): every sighting keeps passage text and crop; familiarity is set
by hand until the learning phase; familiarity replaces the earlier priority tiers.

## User Stories

### US1 - Every word on a translated screen is collected (P1)

1. **When** passages are recognized, **Then** every learnable word with a dictionary entry is added
   with no user action.
2. **Given** a new word, **Then** its entry has readings, definitions, familiarity 1, one sighting.
3. **Given** a known word, **Then** it gains a sighting; familiarity is unchanged.
4. **Given** a word twice in one passage, **Then** one sighting; in two passages, two.
5. **When** collection finishes, **Then** the view shows "12 words · 3 new" without blocking.
6. **Given** the word sheet, **Then** each word shows "new" or "seen N times"; there are no
   selection or save controls.

### US2 - Correct a wrong word split (P2)

Automatic collection makes the word sheet's merge/split the only way to fix the list.

1. **When** two words are merged, **Then** the result gains this passage's sighting and the parts
   lose theirs.
2. **When** a word is split into its smallest units, **Then** each unit gains it and the word loses
   it.
3. **Given** an entry left with no sightings, **Then** it is removed.

### US3 - Rate familiarity (P3)

1. **When** familiarity is set (list row or detail), **Then** it shows and persists.
2. **When** the list is filtered by level, **Then** only that level is shown.
3. **Given** a "Fully familiar" word collected again, **Then** it gains a sighting and keeps its
   level.

### US4 - See how often words turn up (P4)

1. **When** "Most seen" is chosen, **Then** entries sort by sighting count; "Newest" stays the
   default.
2. **Then** each row shows sighting count and familiarity.
3. **When** an entry is opened, **Then** sightings are listed newest first: passage, its reading,
   its translation, crop, origin, date.
4. **Given** a sighting whose translation never arrived, **Then** it has no translation line.

### Edge Cases

- Same screen translated twice → sightings added again (no de-duplication).
- Word without a dictionary entry → not collected; shown as "no definition".
- Punctuation, numbers and text in other languages → never collected.
- Translation data missing → collection still happens.
- View closed mid-collection → what was collected stays; nothing half-written.
- Private content on screen → its passages and crops are stored (accepted trade-off, constitution I).

## Requirements

**Collection**

- **FR-001**: When passages are recognized, add every learnable dictionary word in every passage
  without user action.
- **FR-002**: Collection neither waits for translation nor delays the view.
- **FR-003**: A new word becomes an entry: readings, definitions, familiarity 1, learning status
  "new", one sighting.
- **FR-004**: A known word gains one sighting per passage; familiarity unchanged.
- **FR-005**: A sighting records passage text, passage crop, origin, date. No per-word limit.
- **FR-005a**: A sighting records the passage's reading (one group per word as segmented; other
  text as is), updated on merge/split; none for a language without a reading aid.
- **FR-005b**: A sighting records the passage's translation once available; it is optional.
- **FR-006**: The view shows, unobtrusively, words collected and how many are new.
- **FR-007**: The word sheet has no selection, Save or Add-all controls; rows show "new" or a
  count.

**Correction**

- **FR-008**: Merge/split moves this passage's sightings to the resulting words.
- **FR-009**: An entry with no sightings is removed.

**Familiarity**

- **FR-010**: Each entry has familiarity 1 Unfamiliar · 2 Recognize · 3 Know · 4 Confident ·
  5 Fully familiar; new entries start at 1.
- **FR-011**: Set it from the list row and from the detail.
- **FR-012**: Filter the list by familiarity.
- **FR-013**: There are no priority tiers; familiarity is the only rating.
- **FR-014**: Familiarity changes only when the user changes it.

**Frequency**

- **FR-015**: Rows show sighting count.
- **FR-016**: Sort by "Newest" (first sighting, default) or "Most seen".
- **FR-017**: Detail lists sightings newest first with passage, reading, translation (if any),
  crop, origin, date.

**Removal & existing data**

- **FR-018**: Delete an entry and its sightings from the detail, after confirmation.
- **FR-019**: Data saved before this spec is kept: each earlier source becomes a sighting; the old
  tiers map Now → 1, Later → 3, Rarely → 5.

**Privacy**

- **FR-020**: Full screenshots are never persisted (001 FR-006, FR-007).

### Key Entities

- **To Learn Entry**: one word in one pair's list: the word, readings, definitions, familiarity,
  learning status (reserved), first-seen date, sightings.
- **Sighting**: one occasion the word was met: passage text, reading, translation?, crop?, origin,
  date. Shared by every word in the passage.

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
- Corpus frequency is not used. How familiarity and counts drive practice is the learning phase's
  spec.
