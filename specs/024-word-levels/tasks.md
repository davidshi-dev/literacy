# Tasks 024: Word Levels

**Input**: `spec.md`, `plan.md`, `research.md` (R1-R4), `data-model.md`.
**Order**: test first for every LiteracyKit task. Work in `.worktrees/024-word-levels` (branch `024-word-levels`);
paths are from the repo root; `Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` =
`Packages/LiteracyKit/Tests/LiteracyKitTests`. Units are one worker run each (about 30 minutes) and go in order.
U4 and U5 of the same plan are 011's Phase 13 (`specs/011-word-practice/tasks.md`); they do not depend on U2 or U3.

## Unit U1: levels in the dictionary build and the kit accessor (Stories 1, 2)

Expected files: `tools/build_dict.py`, its tools test, `cedict.sqlite`, `Kit/Dictionary/CEDICTDictionary.swift`,
`Kit/Languages/LearningLanguage.swift`, `SimplifiedChinese.swift`, `KitTests/CEDICTDictionaryTests.swift`,
`KitTests/SimplifiedChineseTests.swift`, `docs/LICENSES.md`.

- [x] [Story 1] Tools test first (a stubbed CSV, no network): the build joins `hsk_level`, a word at two levels
  gets the lower on every row, a list word the dictionary lacks is counted in the build's output, `meta.level_source`
  is set; then `download_levels` and the join in `tools/build_dict.py`
- [x] [Story 1] Rebuild `cedict.sqlite` with the real list; the build's output shows the unmatched count (about 0.2%)
- [x] [Story 1] `KitTests/CEDICTDictionaryTests.swift` first: `levels(for:)` over a batch larger than the variable
  chunk returns every listed word's level and none for a word beyond the list, in one pass per chunk; then
  `CEDICTDictionary.levels(for:)`
- [x] [Story 1] `LearningLanguage.levels(of:)` and `levelLabel(_:)` (defaults: none, nil); `SimplifiedChinese`
  implements them (research R4); `KitTests/SimplifiedChineseTests.swift` covers label text for 1-6, 7 and none, and
  that a language without a list shows no label
- [x] [Story 1] Unit: every word of the list that the dictionary has gets its level when looked up (the target)
- [x] [Story 1] `docs/LICENSES.md`: the hsk30 MIT notice, the Ministry of Education origin note and the
  accepted-risk line (research R1)

## Unit U2: new words enter by level (Story 2)

Expected files: `Kit/Vocabulary/StoreWorker+Practice.swift`, `VocabularyStore+Practice.swift`,
`Kit/Practice/PracticeSession.swift` (where it asks for new words), `KitTests/Practice/` (a new test file).

- [x] [Story 2] Tests first, through the session: a simulated list of mixed levels never lets a word enter
  practice while a lower-level new word waits; ties go to most seen, then oldest; beyond-the-list words come last;
  due words, the daily limit and best-known-first routines are unchanged; a language with no list orders as
  before (the edge cases)
- [x] [Story 2] Test: on a 5,000-word list the first card is chosen within 0.5 s and no job ran on the main thread
  (`VocabularyStore.offMain`)
- [x] [Story 2] `StoreWorker.newWords` takes the language's level lookup and sorts as in research R3; the
  session passes `language.levels(of:)`; delete the SwiftData sort it replaces (`sightingCount` order lives in the
  in-memory sort)

## Unit U3: the level on the row and the detail (Story 1)

Expected files: `Kit/Vocabulary/EntryListItem.swift`, `VocabularyStore+List.swift`, `App/ToLearn/ToLearnListView.swift`,
`App/ToLearn/EntryDetailView.swift`, `UITests/` (To Learn flows), `docs/testing.md` if a class's coverage changes.

- [x] [Story 1] Kit test first: building the list items looks levels up once per list load in one batch, off the
  main thread, and `EntryListItem.level` is nil for a word beyond the list; words collected before this feature
  have levels without a new capture (an existing seeded entry)
- [x] [Story 1] `EntryListItem.level` and its fill in `VocabularyStore+List.swift`
- [x] [Story 1] App: the row shows `levelLabel(level)` (nothing when the language has no scale; "Beyond HSK" for none)
  and the detail shows it once, with the readings; the VoiceOver label includes it; readable at the largest text size
- [x] [Story 1] Simulator (`tools/test.sh sim "<Class>/<test>"`): a seeded word's row and detail show its level and a
  seeded word beyond the list shows "Beyond HSK"; the accessibility audit passes; own `executionTimeAllowance`

## Closing (after U1-U3 and 011's U4-U5)

- [x] Run the affected unit and simulator checks through `tools/test.sh`; update the story statuses and Status line
  in `spec.md`; `tools/spec_coverage.py 024` passes
