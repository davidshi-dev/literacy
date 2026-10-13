# Spec 020: Progress Report (Familiarity Growth)

**Status**: Draft idea, not clarified · Not met (0 of 3 stories met)
**Depends on**: word practice (answers and familiarity).

Shows how the user's words are growing: how many sit at each familiarity level over time, what moved
this week, and how much of what they capture they can now read. A weekly notification sums it up, so
progress is visible without opening a dashboard.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: See my familiarity grow over time (P1) · Not met

- A progress screen shows a chart of words per familiarity level, one point per week.
- It shows this week's words met, new words, words practised, cards answered and percent right.
- It lists the words that moved up or down a level this week.
- Each week's counts are kept as they were, so later edits and deletions do not change past weeks.
- Targets:
  - The progress screen opens within 1 s with a year of history; weekly counts are computed off the
    main actor.
  - Weekly counts match the answers and sightings recorded that week (yes/no).

### Story 2: Get a weekly summary (P1) · Not met

- A weekly notification (Sunday 18:00 by default; can be moved or turned off) gives new words, words
  that moved up, and percent right.
- Tapping the notification opens the progress screen.

### Story 3: See how much of my captures I can read (P2) · Not met

- Reading coverage: the share of words in this week's captured passages at familiarity 3 or higher,
  beside the same figure for earlier weeks.

## Edge Cases

- Less than a week of history → the chart shows what exists; the first summary waits for a full week.

## Assumptions

- History stays on-device; the notification is local; nothing is sent.
- Streaks, goals and rewards come with the battle pass (`docs/vision.md`), not here.
