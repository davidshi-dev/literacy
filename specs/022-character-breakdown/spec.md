# Spec 022: Character Breakdown and Memory Hooks

**Status**: Draft idea, not clarified · Not met (0 of 3 stories met)
**Depends on**: screenshot capture (word detail), word practice (card reveals), conversation practice
(the on-device AI, for hooks).

Each character is split into the parts it is built from, with what each part means or how it hints
at the sound, plus a short memory hook tying them together. For Chinese: 氵 (three dots on the left)
means water, so 河 "river" is water + 可 (kě, hinting at the sound hé). Knowing the parts makes new
characters guessable and old ones memorable.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: See what a character is made of (P1) · Not met

- A word's detail and every card reveal show each of its characters with its parts, in their
  position: left, right, top, bottom or enclosing.
- Each part shows its meaning, or that it hints at the sound (with its reading), or that it is shape
  only.
- Tapping a part lists other To Learn words containing it.
- Targets:
  - ≥ 95% of characters in a test list have a breakdown.
  - A breakdown shows within 0.2 s.

### Story 2: Get a memory hook for it (P1) · Not met

- Each character has a one- or two-sentence memory hook in the native language linking its parts to
  its meaning and sound.
- Hooks are written on-device on first view and kept; the user can edit or rewrite one.
- A hook never contradicts the parts' listed meanings.
- Targets:
  - A new hook appears within 3 s, written off the main actor.
  - No hook in a 50-character test set names a part meaning that differs from the listed one
    (yes/no).

### Story 3: Learn the common parts themselves (P2) · Not met

- A parts list shows the most common parts (about 100) with meanings and example characters, marking
  those the user's words contain.
- Parts are a practice card kind: a part, choose its meaning.

## Edge Cases

- No breakdown data for a character → the character is shown alone, with a note that no breakdown is
  known.
- A part that has drifted from its old meaning → labelled as shape only.

## Assumptions

- v1 is Chinese only; breakdowns sit behind the learning-language layer (another language could split
  words into roots and affixes).
- Breakdowns come from a bundled character-decomposition dataset, licensed in `docs/LICENSES.md`.
- Nothing is sent.
