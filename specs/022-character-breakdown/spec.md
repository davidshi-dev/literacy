# Spec 022: Character Breakdown and Memory Hooks

**Status**: Draft idea, not clarified or approved. **Depends on**: screenshot capture (word detail),
word practice (card reveals), conversation practice (the on-device AI, for hooks).

Each character is split into the parts it is built from, with what each part means or how it hints
at the sound, plus a short memory hook tying them together. For Chinese: 氵 (three dots on the
left) means water, so 河 "river" is water + 可 (kě, hinting at the sound hé). Knowing the parts makes
new characters guessable and old ones memorable.

## User Stories

- **US1 (P1) See what a character is made of**: FR-001–FR-004.
- **US2 (P1) Get a memory hook for it**: FR-005–FR-007.
- **US3 (P2) Learn the common parts themselves**: FR-008, FR-009.

## Edge Cases

- No breakdown data for a character → the character is shown alone, with a note that no breakdown
  is known.
- A part that has drifted from its old meaning → labelled as shape only.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | A word's detail and every card reveal show each of its characters with its parts. |
| FR-002 | Each part shows its meaning, or that it hints at the sound (with its reading), or that it is shape only. |
| FR-003 | Parts are shown in their position: left, right, top, bottom or enclosing. |
| FR-004 | Tapping a part lists other To Learn words containing it. |
| FR-005 | Each character has a one- or two-sentence memory hook in the native language linking its parts to its meaning and sound. |
| FR-006 | Hooks are written on-device on first view and kept; the user can edit or rewrite one. |
| FR-007 | A hook never contradicts the parts' listed meanings. |
| FR-008 | A parts list shows the most common parts (about 100) with meanings and example characters, marking those the user's words contain. |
| FR-009 | Parts are a practice card kind: a part, choose its meaning. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | ≥ 95% of characters in a test list have a breakdown. |
| SC-002 | A breakdown shows within 0.2 s; a new hook within 3 s, written off the main actor. |
| SC-003 | No hook in a 50-character test set names a part meaning that differs from the listed one (yes/no). |

## Assumptions

- v1 is Chinese only; breakdowns sit behind the learning-language layer (another language could
  split words into roots and affixes).
- Breakdowns come from a bundled character-decomposition dataset, licensed in `docs/LICENSES.md`.
- Nothing is sent.
