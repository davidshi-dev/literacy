# Spec 021: Character Breakdown and Memory Hooks

**Status**: Draft idea, not clarified or approved.
**Depends on**: 001-screenshot-translate-and-capture (word detail), 010-word-practice (card
reveals), 012-conversation-practice (the on-device AI, for hooks).

Each character is split into the parts it is built from, with what each part means or how it
hints at the sound, plus a short memory hook tying them together. For Chinese: 氵 (three dots on
the left) means water, so 河 "river" is water + 可 (kě, hinting the sound hé). Knowing the parts
makes new characters guessable and old ones memorable.

## User Stories

- **US1 (P1) See what a character is made of**: FR-001–FR-004.
- **US2 (P1) Get a memory hook for it**: FR-005–FR-007.
- **US3 (P2) Learn the common parts themselves**: FR-008, FR-009.

## Edge Cases

- A character with no breakdown data → shows the character alone, says no breakdown is known.
- A part that is not a character of its own → shown with its name and meaning (氵 "water").
- A part that has drifted from its old meaning → labelled as shape only.

## Requirements

- **FR-001**: The word detail and every card reveal show each character of the word with its
  parts.
- **FR-002**: Each part shows its meaning, or that it hints at the sound with its reading, or that
  it is shape only.
- **FR-003**: Parts are shown in their position (left, right, top, bottom, enclosing).
- **FR-004**: Tapping a part lists other characters in the To Learn list that share it.
- **FR-005**: Each character has a one- or two-sentence memory hook in the native language that
  links its parts to its meaning and sound.
- **FR-006**: Hooks are written on-device on first view and kept; the user can edit or rewrite a
  hook.
- **FR-007**: A hook never contradicts the parts' listed meanings.
- **FR-008**: A parts list shows the most common parts (about 100), each with its meaning and
  example characters, marking those the user's words contain.
- **FR-009**: Parts appear as a card kind in 010-word-practice: part → choose its meaning.

## Success Criteria

- **SC-001**: ≥ 95% of characters in the user's list have a breakdown.
- **SC-002**: The owner rates ≥ 80% of 50 sampled hooks as helpful and correct.

## Assumptions

- v1 is Chinese only; breakdowns are behind the learning-language layer (another language could
  break words into roots and affixes).
- Breakdowns come from a bundled character-decomposition dataset, licensed in `docs/LICENSES.md`.
- Nothing is sent.
