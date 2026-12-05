# Tasks 020: Progress Report

## Unit A: kit (Story 1 and Story 2 numbers)

- [x] T001 `WeekSummary` in `SchemaV6` with a lightweight migration; test: a V5 store file opens and keeps every row.
- [x] T002 `ProgressReport.thisWeek`: words met, new words, words practised, cards answered, percent right, moved
  words, from seeded answers and sightings; one fetch per model.
- [x] T003 Rebuilt weeks: level counts per past week by replaying answers through `Scheduler`'s rule; hand-set levels
  count from the word's creation week; test against a seeded history.
- [x] T004 Closing: ended weeks written once; a deleted word or a changed level leaves closed weeks unchanged.
- [x] T005 (dropped 2026-12-05) Reading coverage per week (familiarity 3 or higher over the week's passages' words).
- [x] T006 Budget: a year of seeded history computes off the main actor (test that no job ran on main) within the
  spec's 1 s.
- [x] T007 `ProgressSummary` text, including "No practice this week".

## Unit B: screens (after Unit A)

- [x] T008 Summary line at the top of Practice, loaded after the first card; tap opens the progress screen.
- [x] T009 `ProgressView`: chart of words per level per week, this week's numbers, moved words, coverage beside earlier
  weeks; VoiceOver labels; large Dynamic Type.
- [x] T010 Seed with a year of dated answers and sightings; `ProgressFlowsUITests`: the summary line, opening the
  screen, the numbers matching the seed, the accessibility audit.
