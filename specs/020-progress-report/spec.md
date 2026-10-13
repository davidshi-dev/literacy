# Spec 020: Progress Report (Familiarity Growth)

**Status**: Draft idea, not clarified or approved. **Depends on**: word practice (answers and
familiarity).

Shows how the user's words are growing: how many sit at each familiarity level over time, what
moved this week, and how much of what they capture they can now read. A weekly notification sums it
up, so progress is visible without opening a dashboard.

## User Stories

- **US1 (P1) See my familiarity grow over time**: FR-001–FR-003, FR-006.
- **US2 (P1) Get a weekly summary**: FR-004, FR-005.
- **US3 (P2) See how much of my captures I can read**: FR-007.

## Edge Cases

- Less than a week of history → the chart shows what exists; the first summary waits for a full
  week.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | A progress screen shows a chart of words per familiarity level, one point per week. |
| FR-002 | It shows this week's words met, new words, words practised, cards answered and percent right. |
| FR-003 | It lists the words that moved up or down a level this week. |
| FR-004 | A weekly notification (Sunday 18:00 by default; can be moved or turned off) gives new words, words that moved up, and percent right. |
| FR-005 | Tapping the notification opens the progress screen. |
| FR-006 | Each week's counts are kept as they were, so later edits and deletions do not change past weeks. |
| FR-007 | Reading coverage: the share of words in this week's captured passages at familiarity 3 or higher, beside the same figure for earlier weeks. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The progress screen opens within 1 s with a year of history; weekly counts are computed off the main actor. |
| SC-002 | Weekly counts match the answers and sightings recorded that week (yes/no). |

## Assumptions

- History stays on-device; the notification is local; nothing is sent.
- Streaks, goals and rewards come with the battle pass (`docs/vision.md`), not here.
