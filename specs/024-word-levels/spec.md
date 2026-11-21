# Spec 024: Word Levels (Easiest Words First)

**Status**: Approved · Partly met (2 of 3 stories met)
**Depends on**: screenshot capture (the To Learn list), word practice (which new words enter practice).

Every collected word gets its level on the learning language's standard proficiency scale (HSK for
Chinese), and practice brings new words in from the easiest level up. The list fills with whatever
the user happens to read; levels turn it into a path from common words to rarer ones.

**Decisions** (owner):
- Levels come from a bundled standard word list; there is no level of the app's own making.
- Levels change which new words enter practice first; due words keep their order.
- For Chinese the scale is HSK 3.0: levels 1 to 6, and 7-9 as one band.

## User Stories

### Story 1: See each word's level (P1) · Met

- Every To Learn word whose dictionary form is on the level list has that level; any other word has no
  level and is shown as beyond the list.
- The To Learn list shows each word's level on its row, and the word detail shows it once, with the
  readings.
- The About screen shows the level list's MIT notice (`docs/LICENSES.md`), with the dictionary's and the others' credits.
- Targets:
  - Levels add no work to the main actor while the list scrolls or a capture collects words (yes/no).
  - Every word of the bundled list gets its level when collected (yes/no).

**Open**: none.

### Story 2: Practise easier words first (P1) · Met

- New words enter practice lowest level first (from the chosen start level, Story 3), in word practice's order within a level; words beyond
  the list come after the highest level.
- Due words, the daily new-word limit and routines that ask best-known words first are unchanged.
- Targets:
  - Choosing cards still shows the first card within word practice's 0.5 s on a 5,000-word list.
  - On a simulated list of mixed levels, no word enters practice while a new word of a lower level
    is waiting (yes/no).

**Open**: the first-card time is unmeasured on the phone.

### Story 3: Choose the level to start from (P1)

The owner found HSK 1 too easy (owner, 2026-11-20).

- The top of the To Learn list has a level picker: HSK 1 to 6 and 7-9, default HSK 1. The choice is kept on
  the phone (the app group's defaults, `practice.startLevel`; none kept is HSK 1).
- New words enter practice from the chosen level up, as Story 2 orders them; one in every 5 new words entering practice (practice, the alarm and the
  gate together) comes from below the chosen level, lowest first, while any is waiting. Words beyond the list come after the highest level and before
  the lower-level words still waiting.
- The same order picks new words for every card that brings in new words: practice, the alarm and the app gate.
- Lower-level words stay in To Learn with their level; words already in practice keep their schedule.
- Targets:
  - Changing the level takes 1 tap after the picker opens, and the next card chosen follows it (yes/no).
  - Choosing cards still shows the first card within word practice's 0.5 s on a 5,000-word list.

**Open**: none.

## Edge Cases

- A word listed at two levels (in more than one reading) → the lower level.
- A learning language with no level list → no levels are shown, there is no level picker, and new words enter
  as word practice orders them without levels.
- No new word waits at or above the chosen level → new words come from below it, lowest first.
- Words already collected before levels existed get their levels without a new capture.

## Key Entities

- **Word level**: per dictionary word of the learning language: its level on the scale, or none.

## Assumptions

- v1 scope: Simplified Chinese learning, HSK levels; other languages' scales come with those languages.
- The level list is bundled with the app, licensed for commercial distribution, and sends nothing.
