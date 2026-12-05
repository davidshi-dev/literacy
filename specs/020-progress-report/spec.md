# Spec 020: Progress Report (Familiarity Growth)

**Status**: Approved (owner, 2026-11-21) · Met (1 of 1 stories met)
**Depends on**: word practice (answers and familiarity), screenshot capture (sightings).

Shows how the user's words are growing: how many words sit at each familiarity level over time, what
changed this week, and the app gate's numbers.

**Decisions** (owner, 2026-11-21):
- One overview block at the top of the Practice tab holds the one-line summary and today's counters (due now, new left today, practised today); a tap on it opens the progress screen (owner, 2026-12-05). There is no new tab.
- Past weeks are rebuilt from the dated answers and sightings, so the chart has history from the first day.
- No notification.
- The progress screen has two sections: the chart and this week's numbers. The list of words that moved a level and
  reading coverage are removed, and so is the gate block on the Practice tab: its numbers move to this week (owner,
  2026-12-05).

## User Stories

### Story 1: See my familiarity grow over time (P1) · Met

- The top of the Practice tab is one overview block: a one-line summary of this week (new words, words that
  moved up a level, percent right) above today's counters. Tapping the block opens the progress screen.
- The progress screen has a chart of words per familiarity level, one point per week (weeks start on Monday,
  local time).
- It shows this week's words met, new words, words practised, cards answered and percent right. When an app is gated it also shows the gates passed and cards answered on its blocking screen, today
  and this week (016).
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

## Edge Cases

- Less than a week of history → the chart shows what exists.
- No answers yet → the summary line reads "No practice this week" and still opens the screen.

## Assumptions

- History stays on-device, and nothing is sent.
- Streaks, goals and rewards come with the battle pass (`docs/vision.md`), not here.
