# Plan 020: Progress Report

## Approach

- `ProgressReport` in LiteracyKit (`Practice/`): this week's numbers (words met, new words, practised,
  answers, percent right), words that moved a level, reading coverage, all from one query each on the
  store worker; closes finished weeks into `WeekSummary` rows (research R1).
- `WeeklyDigest`: the notification's text from the report; `DigestScheduling` protocol with a
  UserNotifications adapter and a fake (R2).
- App: `App/Progress/ProgressView` (chart with Swift Charts, this week, moved words), reached from
  practice; the notification opens it.

## Constitution Check

- I On-device: summaries stored with the list; the notification is local. Pass.
- II Apple frameworks: Swift Charts, UserNotifications, BackgroundTasks. Pass.
- III Shared core: every number in the kit; the screen draws. Pass.
- IV Test-first, no phone: `ProgressReportTests` (counts match seeded answers and sightings, past weeks
  unchanged by deletes, a year of history off the main actor), `WeeklyDigestTests`; a simulator flow on
  a seeded list. Pass.
- V YAGNI: no streaks or goals. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/ProgressReport.swift`, `WeeklyDigest.swift`.
- `Vocabulary/VocabModels.swift`: `WeekSummary` in the next schema version.
- `App/Progress/ProgressView.swift`, `App/Progress/DigestScheduler.swift`.
