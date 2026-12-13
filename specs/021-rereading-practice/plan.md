# Plan 021: Re-reading Practice

## Approach

- `RereadSession` in LiteracyKit (`Practice/`): picks 5 passages (sightings at least a week old, not
  re-read in 30 days, at least three words, not all fully familiar, not deleted) ordered by how many due words they
  hold, using one store-worker query that joins sightings to due entries, called through `VocabularyStore.offMain`;
  prepares the next passage while the current one is read.
- On "Done": each tapped word is a wrong answer, each untapped due word a right one, through
  `VocabularyStore.record(_:)` with a `PracticeAnswerInput` of kind `reread`; the sighting's `rereadAt` is set.
- `reread` is an answer kind only, never a card kind in a session: practice preferences, their settings rows and
  `Card.swift`'s session kinds leave it out (today they all iterate `CardKind.allCases`).
- App: a "Re-read" entry in `PracticeView` beside today's session opens `App/Practice/RereadView`: plain text with
  tappable words (the learning language's segmenter splits it), a per-word reveal, "Done", then (story 2) the
  sighting's `translation` and `cropJPEG`.

## Constitution Check

- I On-device: nothing new captured or sent. Pass.
- II Apple frameworks: SwiftUI, SwiftData. Pass.
- III Shared core: selection, word split and grading in the kit; the view renders `RereadSession`'s state. Pass.
- IV Test-first, no phone: `RereadSessionTests` (order, week-old and 30-day rules, skips, one answer per due word,
  10,000 sightings off the main actor), a SchemaV11 migration test, a simulator flow on a seeded list. Pass.
- V YAGNI: fixed session of 5; no settings. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/RereadSession.swift`.
- `Vocabulary/VocabModels.swift`: `SchemaV11` (lightweight from V10) adds `Occasion.rereadAt: Date?` (indexed);
  `CardKind.reread`; `StoreWorker+Practice.swift` for the passage query.
- `App/Practice/RereadView.swift`, an entry in `App/Practice/PracticeView.swift`, a seed in `App/Testing/UITestProfile.swift`,
  `UITests/RereadFlowsUITests.swift` (and a row in `docs/testing.md`).
