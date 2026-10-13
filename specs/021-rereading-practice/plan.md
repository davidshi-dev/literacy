# Plan 021: Re-reading Practice

## Approach

- `RereadSession` in LiteracyKit (`Practice/`): picks 5 passages (sightings at least a week old, not
  re-read in 30 days, at least three words, not all fully familiar) ordered by how many due words they
  hold, using one store-worker query that joins sightings to due entries; prepares the next passage
  while the current one is read.
- On "Done": each tapped word is a wrong answer, each untapped due word a right one, through word
  practice's `record(_:)` (kind `reread`); the sighting's `rereadAt` is set.
- App: `App/Practice/RereadView` shows plain text with tappable words (the language's segmenter splits
  it), a per-word reveal, "Done", then an optional translation and crop.

## Constitution Check

- I On-device: nothing new captured or sent. Pass.
- II Apple frameworks: SwiftUI. Pass.
- III Shared core: selection and grading in the kit. Pass.
- IV Test-first, no phone: `RereadSessionTests` (order, 30-day rule, one answer per due word, 10,000
  sightings off the main actor); a simulator flow on a seeded list. Pass.
- V YAGNI: fixed session of 5. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/RereadSession.swift`.
- `Vocabulary/VocabModels.swift`: `Occasion.rereadAt: Date?` (indexed) in the next schema version; `reread` added
  to the answer kinds.
- `App/Practice/RereadView.swift`.
