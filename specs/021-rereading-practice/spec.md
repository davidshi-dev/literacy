# Spec 021: Re-reading Practice (Old Passages Without Help)

**Status**: Draft idea, not clarified or approved. **Depends on**: screenshot capture (sightings),
word practice (grading).

The user re-reads passages they captured earlier, with no reading aid and no translation, and taps
only the words they cannot read. Reading real text they met before is the closest practice to the
real goal: reading the language.

## User Stories

- **US1 (P1) Re-read an old passage unaided**: FR-001–FR-004.
- **US2 (P1) My re-reading counts as practice**: FR-005, FR-006.
- **US3 (P2) Check my understanding**: FR-007.

## Edge Cases

- A passage of one or two words, or with every word fully familiar → skipped.
- Typed sightings → used like captured passages, without a crop.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | Re-reading shows one captured passage at a time as plain text, with no reading aid, translation, highlighting or crop. |
| FR-002 | Passages at least a week old come in order of how many due words they hold, most first. |
| FR-003 | Tapping a word reveals its reading and meaning for that word only. |
| FR-004 | "Done" moves to the next passage; a session is 5 passages. |
| FR-005 | Each tapped word counts as a wrong practice answer, each untapped due word as a right one; other words are not graded. |
| FR-006 | A passage is not shown again for 30 days. |
| FR-007 | After "Done", the passage's translation and crop can be revealed to compare. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The next passage appears within 0.3 s of "Done" on a list with 10,000 sightings; choosing passages runs off the main actor. |
| SC-002 | Every due word in a shown passage gets exactly one answer (yes/no). |

## Assumptions

- Nothing is sent and nothing new is captured.
