# Research 020: Progress Report

## R1 Rebuilding and keeping past weeks

- **Decision**: answers (`PracticeAnswer.answeredAt`) and sightings (`Occasion.capturedAt`) are dated; familiarity
  history is not. A week's level counts are rebuilt by replaying each word's answers up to the week's end through
  practice's run → level rule. A word whose level has no answer behind it (set by hand) counts at its current level
  from the week it was created. Each ended week is then written as a `WeekSummary` row and never recomputed.
- **Rationale**: the owner wants history from the first day (2026-11-21), and later edits and deletions must not
  change past weeks.
- **Cost**: weeks before this feature are an estimate where levels were set by hand.
