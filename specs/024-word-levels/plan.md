# Plan 024: Word Levels

## Approach

Levels are a dictionary property (research R2): the build joins the HSK 3.0 list into `cedict.sqlite`, the
learning-language layer exposes it, and two places use it: practice's new-word order and the To Learn screens.

- `tools/build_dict.py`: downloads `hsk30-expanded.csv` into the gitignored cache like the jieba list
  (`download_levels`), joins it to `entries.hsk_level` (lowest level per word), records `meta.level_source`, and
  prints how many list words the dictionary lacks. The rebuilt `cedict.sqlite` is committed like today.
- `CEDICTDictionary.levels(for:)`: one query for a batch of words (chunked under the variable limit), off the main
  actor by its callers.
- `LearningLanguage.levels(of:)` and `levelLabel(_:)` (research R4); `SimplifiedChinese` implements both.
- Practice order (011 Story 1): `StoreWorker.newWords` sorts as in research R3; the session passes the language's
  `levels(of:)` in, so the store knows no scale.
- `EntryListItem` gains `level`, filled in the batch that builds the list items (one lookup per list load, not per
  row); the row and `EntryDetailView` show `levelLabel`.

## Constitution Check

- I On-device: the list is bundled, nothing is sent or downloaded at run time. Pass.
- II Apple frameworks: SQLite and SwiftUI as today; the build reads one CSV with the standard library. No new
  dependency. Pass.
- III Shared core: lookup, label and order are in LiteracyKit behind `LearningLanguage`; screens render
  `EntryListItem.level`. Pass.
- IV Test-first, no phone: kit tests for the join, the batch, the order and the label; one simulator flow for the
  row and the detail. No new stand-in: levels come from the bundled dictionary. Pass.
- V YAGNI: no stored field, no level filter, no level on the card. Pass.
- VI Fewest taps: levels are shown, never asked for; practice's tap counts do not change (1 tap to practise from
  the main screen's button, 2 to the first card, unchanged). Pass.
- Dataset licence: ivankra/hsk30 MIT; MoE origin carries no stated licence, residual risk accepted by the owner
  (research R1); recorded in `docs/LICENSES.md` in unit U1. Pass with that note.
- Performance: levels on rows come from the list-building batch (no main-actor query); the new-word order is one
  fetch and one batch off the main actor. Latency budgets are the stories' targets.

## Layout

- `tools/build_dict.py`, `tools/test_build_dict.py` (or the existing tools test file for the build).
- `Packages/LiteracyKit/Sources/LiteracyDictionary/Resources/cedict.sqlite` (rebuilt).
- `Kit/Dictionary/CEDICTDictionary.swift`; `Kit/Languages/LearningLanguage.swift`, `SimplifiedChinese.swift`.
- `Kit/Vocabulary/StoreWorker+Practice.swift`, `VocabularyStore+Practice.swift`, `EntryListItem.swift`,
  `VocabularyStore+List.swift`.
- `App/ToLearn/ToLearnListView.swift`, `App/ToLearn/EntryDetailView.swift`.
- Tests: `KitTests/CEDICTDictionaryTests.swift`, `KitTests/SimplifiedChineseTests.swift`,
  `KitTests/Practice/`, `UITests/` (the To Learn flows).
- `docs/LICENSES.md`.

## Units

Each unit is one worker run, in this order (details in `tasks.md`): U1 level in the build and the kit accessor;
U2 new-word order; U3 level on the row and detail. Practice's sentence work (011 Phase 13: U4a-U4d, U5a-U5b) is
independent of U2 and U3, but U1, U4a and U5a each rebuild the binary `cedict.sqlite` (U5a adds
`sentences.sqlite`), so they run one after another, each from a main that has the previous one merged, never in
parallel.

## Story 4: themes

The theme list is our own TSV in `tools/themes/` (no licence entry: it is ours), joined by `build_dict.py` into a
`themes` table of `cedict.sqlite` (the binary rebuild rule above applies: one unit at a time). `LearningLanguage`
exposes the theme names and `themes(of:)`; the store's new-word order (`StoreWorker.newWords`) takes the chosen
themes as a parameter, so it knows no language. No store schema change. Units U6 (data, build, accessor) and U7
(order, picker, flow), in that order.
