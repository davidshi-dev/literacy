# Spec 024: Word Levels (Easiest Words First)

**Status**: Approved · Partly met (0 of 2 stories met)
**Depends on**: screenshot capture (the To Learn list), word practice (which new words enter practice).

Every collected word gets its level on the learning language's standard proficiency scale (HSK for
Chinese), and practice brings new words in from the easiest level up. The list fills with whatever
the user happens to read; levels turn it into a path from common words to rarer ones.

**Decisions** (owner):
- Levels come from a bundled standard word list; there is no level of the app's own making.
- Levels change which new words enter practice first; due words keep their order.
- For Chinese the scale is HSK 3.0: levels 1 to 6, and 7-9 as one band.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: See each word's level (P1) · Partly met

- Every To Learn word whose dictionary form is on the level list has that level; any other word has no
  level and is shown as beyond the list.
- The To Learn list shows each word's level on its row, and the word detail shows it beside the
  reading.
- Targets:
  - Levels add no work to the main actor while the list scrolls or a capture collects words (yes/no).
  - Every word of the bundled list gets its level when collected (yes/no).

**Open**: every listed word has its level in the dictionary; the row and detail display is not built.

### Story 2: Practise easier words first (P1) · Partly met

- New words enter practice lowest level first, in word practice's order within a level; words beyond
  the list come after the highest level.
- Due words, the daily new-word limit and routines that ask best-known words first are unchanged.
- Targets:
  - Choosing cards still shows the first card within word practice's 0.5 s on a 5,000-word list.
  - On a simulated list of mixed levels, no word enters practice while a new word of a lower level
    is waiting (yes/no).

**Open**: the first-card time is unmeasured on the phone.

## Edge Cases

- A word listed at two levels (in more than one reading) → the lower level.
- A learning language with no level list → no levels are shown and new words enter as word practice
  orders them without levels.
- Words already collected before levels existed get their levels without a new capture.

## Key Entities

- **Word level**: per dictionary word of the learning language: its level on the scale, or none.

## Assumptions

- v1 scope: Simplified Chinese learning, HSK levels; other languages' scales come with those languages.
- The level list is bundled with the app, licensed for commercial distribution, and sends nothing.
