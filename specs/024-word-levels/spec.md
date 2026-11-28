# Spec 024: Word Levels (Easiest Words First)

**Status**: Implemented · Met (4 of 4 stories met)
**Depends on**: screenshot capture (the To Learn list), word practice (which new words enter practice).

Every collected word gets its level on the learning language's standard proficiency scale (HSK for
Chinese), and practice brings new words in from the easiest level up. The list fills with whatever
the user happens to read; levels turn it into a path from common words to rarer ones.

**Decisions** (owner):
- Levels come from a bundled standard word list; there is no level of the app's own making.
- Levels change which new words enter practice first; due words keep their order.
- For Chinese the scale is HSK 3.0: levels 1 to 6, and 7-9 as one band.
- Themes come from a bundled list of our own, kept in the repo and reviewed by the owner; a word may be in more
  than one theme (owner, 2026-11-23: no shippable word-to-theme list exists).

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

### Story 3: Choose the level to start from (P1) · Met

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

### Story 4: Choose themes (P2) · Met

- The app bundles a theme list for the learning language: each theme is a name and its words, drawn from the level
  list. The first themes: food and drink, travel, transport, work, school, home, shopping and money, health and
  body, weather and nature, sport and hobbies, family and people, time and dates.
- Beside the level picker at the top of To Learn, a theme picker lists the themes; the owner ticks none, one or
  more. The choice is kept on the phone (the app group's defaults, `practice.themes`; none kept is no theme).
- With themes chosen, new words entering practice (practice, the alarm and the app gate) take turns between the
  level order (Story 3) and each chosen theme, one word each in turn. Within a theme, words follow Story 3's order: from the chosen level up, and the 1-in-5 below-level
  rule counts every new word whatever its source (the source whose turn it is gives its lowest word below the level, else its next).
  A source with no word waiting passes its turn; a word is picked once whichever source reaches it.
- Themes are not shown on list rows or in word detail.
- Targets:
  - Choosing cards still shows the first card within word practice's 0.5 s on a 5,000-word list.
  - On a simulated list with a level and two themes chosen, every 3 new words in a row hold one from each source
    while each has words waiting (yes/no).

**Open**: the theme list is drafted, then reviewed by the owner before it ships.

## Edge Cases

- A word listed at two levels (in more than one reading) → the lower level.
- A learning language with no level list → no levels are shown, there is no level picker, and new words enter
  as word practice orders them without levels.
- A learning language with no theme list → no theme picker.
- No new word waits at or above the chosen level → new words come from below it, lowest first.
- Words already collected before levels existed get their levels without a new capture.

## Key Entities

- **Word level**: per dictionary word of the learning language: its level on the scale, or none.

## Assumptions

- v1 scope: Simplified Chinese learning, HSK levels; other languages' scales come with those languages.
- The level list is bundled with the app, licensed for commercial distribution, and sends nothing.
