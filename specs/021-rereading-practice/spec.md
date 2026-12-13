# Spec 021: Re-reading Practice (Old Passages Without Help)

**Status**: Draft, clarified (owner 2026-12-13), not yet approved · Not met (0 of 2 stories met)
**Depends on**: screenshot capture (sightings), word practice (grading).

The user re-reads passages they captured earlier, with no reading aid and no translation, and taps
only the words they cannot read. Reading real text they met before is the closest practice to the
real goal: reading the language.

**Decisions** (owner):
- Re-reading is a mode in Practice, beside today's session.
- A tap means "I can't read this" and grades the word wrong; due words left untapped are graded right.
- 5 passages a session, each at least a week old, then rested for 30 days.

## User Stories

### Story 1: Re-read an old passage unaided (P1) · Not met

- Re-reading is chosen from Practice and shows one captured passage at a time as plain text, with no reading aid, translation,
  highlighting or crop.
- Passages at least a week old come in order of how many due words they hold, most first; a passage
  is not shown again for 30 days.
- Tapping a word reveals its reading and meaning for that word only.
- "Done" moves to the next passage; a session is 5 passages.
- Each tapped word counts as a wrong practice answer, each untapped due word as a right one; other
  words are not graded.
- Targets:
  - The next passage appears within 0.3 s of "Done" on a list with 10,000 sightings; choosing
    passages runs off the main actor.
  - Every due word in a shown passage gets exactly one answer (yes/no).

### Story 2: Check my understanding (P2) · Not met

- After "Done", the passage's translation and crop can be revealed to compare.

## Edge Cases

- A passage of one or two words, or with every word fully familiar → skipped.
- Typed sightings → used like captured passages, without a crop.

## Assumptions

- Nothing is sent and nothing new is captured.
