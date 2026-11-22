# Spec 020: Progress Report (Familiarity Growth)

**Status**: Approved (owner, 2026-11-21) · Not met (0 of 2 stories met)
**Depends on**: word practice (answers and familiarity), screenshot capture (sightings).

Shows how the user's words are growing: how many words sit at each familiarity level over time, what
changed this week, and how much of what they capture they can now read.

**Decisions** (owner, 2026-11-21):
- A one-line summary at the top of the Practice tab opens the progress screen. There is no new tab.
- Past weeks are rebuilt from the dated answers and sightings, so the chart has history from the first day.
- No notification.
- A word counts as readable at familiarity 3 ("know") or higher.

## User Stories

### Story 1: See my familiarity grow over time (P1) · Not met

- The top of the Practice tab shows a one-line summary of this week: new words, words that moved up a level,
  and percent right. Tapping it opens the progress screen.
- The progress screen has a chart of words per familiarity level, one point per week (weeks start on Monday,
  local time).
- It shows this week's words met, new words, words practised, cards answered and percent right.
- It lists the words that moved up or down a level this week.
- When the screen first opens, earlier weeks are rebuilt once from the dated answers and sightings. A level set
  by hand has no date, so it counts from the week it is first seen. A word's earlier levels are replayed from its
  dated answers, starting from the level it had before its first answer (the level recorded with each answer where
  there is one). This week's levels are the levels stored now. Cards answered counts every answer, repeats
  included.
- A week's counts are kept once the week ends, so later edits and deletions don't change past weeks.
- Targets:
  - The progress screen opens within 1 s with a year of history, and the weekly counts are computed off the
    main actor.
  - The summary line doesn't delay the Practice tab's first card.
  - Each week's counts match the answers and sightings recorded that week (yes/no).

### Story 2: See how much of my captures I can read (P2) · Not met

- The progress screen shows reading coverage: the share of words in this week's captured passages at
  familiarity 3 or higher, beside the same figure for earlier weeks.

## Edge Cases

- Less than a week of history → the chart shows what exists.
- No answers yet → the summary line reads "No practice this week" and still opens the screen.

## Assumptions

- History stays on-device, and nothing is sent.
- Streaks, goals and rewards come with the battle pass (`docs/vision.md`), not here.
