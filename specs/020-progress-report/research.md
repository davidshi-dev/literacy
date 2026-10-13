# Research 020: Progress Report

## R1 Keeping past weeks

- **Decision**: a `WeekSummary` row per language pair and week (Monday start, local time) holds the
  counts per familiarity level and the week's numbers. It is written when the app first runs after the
  week ends, from the answers and sightings with that week's dates and the familiarity counts at that
  moment.
- **Rationale**: later edits and deletions must not change past weeks; answers and sightings carry
  their dates, but familiarity history does not, so the level counts are taken when the week closes.

## R2 The weekly notification's numbers

- **Decision**: a local notification for the chosen day and time, rescheduled with fresh numbers each
  time the app comes to the foreground and by a background refresh task in the hours before it.
- **Cost**: if the app has not run since mid-week and the refresh does not run, the numbers can be a
  few days stale; the screen it opens is always current.
