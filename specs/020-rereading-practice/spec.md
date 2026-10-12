# Spec 020: Re-reading Practice (Old Passages Without Help)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 001-screenshot-translate-and-capture (sightings), 010-word-practice (grading).

The user re-reads passages they captured earlier, with no reading aid and no translation, and
taps only the words they cannot read. Reading real text they met before is the closest practice
to the real goal, reading the language.

## User Stories

- **US1 (P1) Re-read an old passage unaided**: FR-001–FR-004.
- **US2 (P1) My re-reading counts as practice**: FR-005, FR-006.
- **US3 (P2) Check my understanding**: FR-007.

## Edge Cases

- A passage of one or two words → skipped; re-reading needs a sentence.
- Every word in a passage at familiarity 5 → skipped.
- Keyboard sightings → used like screen passages, without a crop.

## Requirements

- **FR-001**: Re-reading shows one captured passage at a time as plain text, with no reading aid,
  translation, highlighting or crop.
- **FR-002**: Passages come in order of how many due words they hold, most first, and at least a
  week old.
- **FR-003**: Tapping a word reveals its reading and meaning for that word only.
- **FR-004**: "Done" moves to the next passage; a session is 5 passages.
- **FR-005**: Each tapped word counts as a wrong answer; each untapped due word counts as a right
  answer; other words are not graded.
- **FR-006**: A passage is not shown again for 30 days.
- **FR-007**: After "Done", the user can reveal the passage's translation and the crop to compare.

## Success Criteria

- **SC-001**: A 5-passage session takes ≤ 5 minutes for a typical user.
- **SC-002**: Every due word in a shown passage gets exactly one answer (yes/no, by test).

## Assumptions

- Nothing is sent; no new data is captured.
