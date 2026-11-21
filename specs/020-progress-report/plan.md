# Plan 020: Progress Report

## Approach

- `ProgressReport` in LiteracyKit (`Practice/`), run on the store worker (`VocabularyStore.offMain`):
  - this week's numbers (words met, new words, words practised, cards answered, percent right), the words that
    moved a level, and reading coverage, with one fetch per model per call, never one per word;
  - a week's familiarity counts, rebuilt by replaying each word's dated answers through the same run → level rule
    practice uses (`Scheduler`). A level with no answer behind it (set by hand) counts from the week the word was
    created (research R1);
  - closing: each finished week is written once as a `WeekSummary` row and never recomputed, so later edits and
    deletions leave it unchanged. The first open closes every past week in one pass.
- `ProgressSummary`: the one-line text for the top of Practice (this week: new words, moved up, percent right; "No
  practice this week" when there are no answers).
- App: `App/Progress/ProgressView.swift` (Swift Charts: words per level per week; this week's numbers; moved words;
  coverage beside earlier weeks). `PracticeView` shows the summary line above its content and loads it after the first
  card, so the card is never delayed.

## Constitution Check

- I On-device: summaries are stored with the list, and nothing is sent. Pass.
- II Apple frameworks: SwiftData, Swift Charts. Pass.
- III Shared core: every number comes from the kit; the screen only draws. Pass.
- IV Test-first, no phone: `ProgressReportTests` (counts match seeded answers and sightings; past weeks unchanged by
  deletes; replayed levels match `Scheduler`; a year of history computed off the main actor within the budget);
  migration test opening a V5 store; a simulator flow on a seeded list (summary line → screen). Pass.
- V YAGNI: no notification, streaks or goals. Pass.
- VI Fewest taps: one tap from Practice. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/ProgressReport.swift`, `ProgressSummary.swift`.
- `Vocabulary/VocabModels.swift`: `WeekSummary` in `SchemaV6`, a lightweight stage in `VocabularyMigration`.
- `App/Progress/ProgressView.swift`; `App/Practice/PracticeView.swift` (summary line).
- `UITests/ProgressFlowsUITests.swift`; a seed in `App/Testing/` with a year of dated answers and sightings.
