# Tasks 011: Word Practice

**Input**: `spec.md`, `plan.md`, `research.md` (R1–R7), `data-model.md`.
**Order**: test first for every LiteracyKit task (a failing test, then the code). Work in the
`011-word-practice` worktree. Paths are from the repo root; `Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`
and `KitTests` = `Packages/LiteracyKit/Tests/LiteracyKitTests`. Tick a task off as it lands.

## Phase 1: Setup

- [x] Create the worktree `.worktrees/011-word-practice` on branch `011-word-practice`, link the gitignored
  files the build needs, and build and run `swift test` there before changing anything
- [x] [P] Add a `Clock` protocol (`now`, `calendar`) with a system implementation in
  `Kit/Support/Clock.swift` and a fake in `KitTests/Support/`; nothing in the kit has one yet, and
  sessions, the day boundary (R6) and the scheduler take it through their initializers

## Phase 2: Foundational (blocks every story)

- [x] `KitTests/StoreMigrationTests.swift`: a V3 store opens as V4 with every entry, sighting and
  familiarity intact, `run` 0, and every new field nil; a migrated word at familiarity 4 answered right
  once stays at familiarity 4 (its run is seeded from familiarity on the first answer, data-model.md)
- [x] `SchemaV4` in `Kit/Vocabulary/VocabModels.swift` (V3 copied unchanged to its own file like
  `SchemaV2.swift`): `WordEntry` gains `stability: Double?`, `difficulty: Double?` ("FSRS difficulty,
  1–10"), `run: Int` ("Consecutive right answers, default 0"), `dueAt: Date?` (indexed; "nil = new or
  fully familiar"), `lastAnsweredAt: Date?`, `introducedAt: Date?`, `answers: [PracticeAnswer]`
  (cascade delete); `LearningStatus` gains `.learning`; lightweight V3 → V4 stage in the migration plan;
  retarget `VocabEntry`, `Occasion` and `VocabularyStore.schema`
- [x] `PracticeAnswer` in the V4 schema: `id` (unique), `entry`, `answeredAt`, `kindRaw`
  (`read`, `writeReading`, `chooseMeaning`), `correct`; a test that deleting an entry deletes its
  answers
- [x] [P] `KitTests/Practice/SchedulerTests.swift`, then `Kit/Practice/Scheduler.swift`: FSRS-6 with the
  published default parameters and 0.9 retention, two grades (R1); first answer, right and wrong
  intervals, a right answer pushes the due time later, a wrong one shortens the interval; the run
  bands (0–1 → 1, 2 → 2, 3–4 → 3, ≥ 5 → 4), a wrong answer resets the run to 0, and a hand-set level
  sets run 0/2/3/5 with stability 0.5/4/14/30 days and its due time (R2)
- [x] [P] `KitTests/Practice/ReadingCheckTests.swift`, then `LearningLanguage.checkReading(_:readings:)`
  in `Kit/Languages/LearningLanguage.swift` (default nil) and `Kit/Languages/SimplifiedChinese.swift`
  (R3): tone marks and digits are accepted and ignored, `v` and `u:` are `ü`, case and spaces
  dropped, any one of several readings accepted, wrong syllables listed
- [x] [P] `KitTests/SimplifiedChineseTests.swift`, then `LearningLanguage.commonWords(limit:excluding:)`
  in `Kit/Languages/` from the dictionary frequency column (R5)
- [x] `KitTests/Practice/PracticeStoreTests.swift`, then `Kit/Vocabulary/VocabularyStore+Practice.swift`
  and `StoreWorker.swift`: `dueEntries(limit:)` (most overdue first), `newEntries(limit:)` (most seen
  first, then oldest first sighting, never fully familiar), `practiceCounts` (due now, new left today,
  practised today, next due time; "today" from the `Clock`, R6), `record(_ answer:)`, and
  `setFamiliarity` also resetting run, stability and due time (5 clears `dueAt`); every query bounded
  and off the main actor, one query per call
- [x] `KitTests/Practice/PracticePreferencesTests.swift`, then `Kit/Practice/PracticePreferences.swift`
  (shared defaults like `KeyboardSettingsStore`): kinds default all three, at least one stays on,
  cards per session 10/20/30 default 20, new per day 5/10/20 default 10
- [x] Add `Card` (kind, entry, passage, choices) and `SessionConfiguration` (length, kinds, number of
  meanings 2 or 4, order most due or best known first, fill from common words, extra new words) to
  `Kit/Practice/Card.swift` and `Kit/Practice/SessionConfiguration.swift`

## Phase 3: Story 1, practise my due words in a short session (P1) — MVP

**Done when**: from the seeded list a session asks due words most overdue first, then new words,
rotates kinds, repeats a wrong word once, never asks fully familiar words, and ends with nothing lost.

- [x] [Story 1] `KitTests/Practice/PracticeSessionTests.swift`: order (due, then new), the daily new-word limit
  with the day rolling over at local midnight (fake clock), fully familiar never asked, a wrong word asked once more as the same kind, the repeat saved but leaving
  run and due time as the first answer set them (R2), every answer saved before the next card, leaving
  mid-session loses nothing, a word deleted or set by hand mid-session is skipped, no due and no new
  words ends with "nothing to practise"
- [x] [Story 1] `Kit/Practice/PracticeSession.swift` (`@MainActor @Observable`, built with a configuration, store,
  language and `Clock`): queue, current card, `answers`, `answer(_:)` (applies `Scheduler` to
  the word's memory state and records the answer through the store; the repeat of a wrong word is
  recorded only), `leave()`; the next card is
  fetched while the current one is answered and card choosing runs off the main actor
- [x] [Story 1] `Kit/Practice/CardBuilder.swift` with a test: the read card's passage is the newest sighting with
  a translation, else the newest, with its crop if it has one; typed-only sightings use the inserted
  text; no passage left means the word alone
- [x] [Story 1] "Learn more new words": `SessionConfiguration` extra-new-words limit equals the session length
  (R6) and a `PracticeSessionTests` case: nothing due and the daily limit used up still yields new
  words, each gets `introducedAt` today and "new left today" stays 0
- [x] [Story 1] `App/Practice/PracticeView.swift`: due now, new left today, practised today; start; "Nothing due"
  with the next due time and "Learn more new words" when nothing is due and the limit is used; the empty
  and all-familiar states say how words are collected; a bottom-bar button in `App/BottomBar/BottomBar.swift`
  (first card ≤ 2 taps from the main screen)
- [x] [Story 1] `App/Practice/PracticeCardView.swift` shell: card progress, leave without confirmation, VoiceOver
  labels on every control, readable at the largest Dynamic Type
- [x] [Story 1] Unit test for the latency shape: the first card within 0.5 s and the next within 0.3 s on a seeded
  5,000-word list, queries off the main actor, and a debug timings line for the phone

## Phase 4: Story 2, read the word and recall its meaning (P1)

- [x] [Story 2] Read card in `Kit/Practice/Card.swift` / `PracticeSession`: reveal state, grade "Forgot" or
  "Knew" only after reveal; tests for reveal then grade and for the sighting choice
- [x] [Story 2] `App/Practice/ReadCardView.swift`: passage with the word highlighted and no reading aid or
  translation; reveal shows reading, definitions, the passage translation and a `SpeakButton`
  (`App/Speech/SpeakButton.swift`); tapping the revealed word opens its `App/ToLearn/EntryDetailView.swift`;
  answering takes 2 taps

## Phase 5: Story 3, write the word's reading (P1)

- [x] [Story 3] Write-the-reading card in `PracticeSession`: right when `checkReading` matches, "Don't know"
  counts as a wrong answer and shows the reading and definitions; the kind is skipped for a language
  whose `checkReading` is nil (test with a stand-in language)
- [x] [Story 3] `App/Practice/WriteReadingCardView.swift`: text field using the system keyboard, "Don't know"
  control, after answering the right reading with the wrong syllables marked and the definitions

## Phase 6: Story 4, choose the word's meaning (P1)

- [x] [Story 4] `CardBuilder` choose-meaning: wrong meanings from other list words' first definitions, else
  `commonWords`, never identical to the right one; 2 or 4 choices per configuration; test with fewer
  than four list words
- [x] [Story 4] Test in `PracticeSessionTests`: with all three kinds enabled, cards rotate through them
  and a wrong word's repeat keeps its kind
- [x] [Story 4] `App/Practice/ChooseMeaningCardView.swift`: one tap answers, shows at once whether it was right
  and the right one

## Phase 7: Story 5, the app remembers how well I know each word (P1)

- [x] [Story 5] `PracticeSessionTests`: a right answer sets the next due time later and raises the run, a wrong
  one resets the run and shortens the interval, familiarity follows the run bands, each answer is
  recorded with time, kind and result
- [x] [Story 5] "I know this" on every card (`App/Practice/PracticeCardView.swift`): `PracticeSession.knowThis()`
  keeps a snapshot (stability, difficulty, run, due time, familiarity, learning status) then sets
  familiarity 5 without grading; `undoKnown()` restores it and requeues the card; undo is offered right
  after, until the session ends, with no confirmation (R7); tests for both
- [x] [Story 5] Hand-set familiarity in `App/ToLearn/EntryDetailView.swift` resets run and schedule through
  `setFamiliarity` (unit-tested in `PracticeStoreTests`)
- [x] [Story 5] Simulated month test in `KitTests/Practice/SchedulerSimulationTests.swift`: answers right 80% of
  the time keep due words per day under 3× the new-word limit

## Phase 8: Story 6, choose how I practise (P2)

- [x] [Story 6] `App/Practice/PracticePreferencesView.swift` bound to `PracticePreferences`: kinds on/off with
  the last one disabled and saying why, cards per session, new words per day; a changed preference
  applies from the next session (a `PracticeSessionTests` case: a preference changed mid-session
  leaves that session's configuration alone)
- [x] [Story 6] A practice step in `App/Setup/SetupView.swift` and the same view reachable from settings

## Phase 9: Story 7, other routines reuse practice (P2)

- [x] [Story 7] `PracticeSessionTests`: a session with its own length, kinds, 2 or 4 meanings and order (most due,
  or best known first) ignores the practice preferences; checked kinds report right or wrong to the
  caller as answers arrive
- [x] [Story 7] Fill from `commonWords` when the list is short; those answers are not recorded; unit-tested

## Phase 10: Story 8, see how practice is going (P3)

- [x] [Story 8] `Kit/Practice/PracticeSummary.swift` with a test: cards answered, how many right, words whose
  familiarity changed; `App/Practice/PracticeSummaryView.swift` shown after a session
- [x] [Story 8] `App/ToLearn/EntryDetailView.swift`: next due time and the last five answers (query bounded to 5)

## Phase 11: Polish

- [x] Stand-ins: confirm practice needs none beyond `-uitest-seed` and a fake clock launch argument for
  the day boundary; add the argument to `App/Testing/UITestProfile.swift` and `docs/testing.md` if a flow
  needs it
- [x] `UITests/PracticeFlowsUITests.swift`: a practice flow on the seeded list covering the checks below,
  with the accessibility audit at the largest text size and each test under the 5-minute cap
- [x] Add FSRS's published default parameters and formulas (MIT-licensed open-spaced-repetition
  project) to `docs/LICENSES.md`
- [x] Delete what this feature orphans (grep for unused `LearningStatus` handling, old familiarity
  setter paths, unused fixtures) (no dependency is added: FSRS is written in the kit)
- [ ] Run `tools/test.sh`; update `spec.md` story statuses and the Status line from the result

## Checks still to automate

Each is a unit test or simulator flow; never mark one done without running it.

- [x] [Story 1] Simulator: from the main screen, tap practice, then start → first card in ≤ 2 taps
- [x] [Story 1] Unit: first card ≤ 0.5 s, next ≤ 0.3 s on 5,000 words, off the main actor
- [x] [Story 1] Unit: close the app mid-session → every answer given is saved
- [x] [Story 2] Simulator: reveal, then "Knew" → 2 taps; the detail opens from the revealed word
- [x] [Story 3] Unit: every tone (any or none), case, spacing and `v`/`ü` variant of a dictionary reading is accepted
- [x] [Story 3] Simulator: "Don't know" → the right reading and definitions show and the answer is wrong
- [x] [Story 4] Simulator: tap a meaning → right or wrong shows at once, 1 tap
- [x] [Story 5] Simulator: tap "I know this", then undo → undo takes 1 tap and the word is back in practice at its old level
- [x] [Story 2] Unit: a word with several readings → the reveal shows every reading
- [x] [Story 1] Unit: words overdue by weeks → most overdue first, nothing reset
- [x] [Story 5] Unit: the simulated month stays under 3× the new-word limit
- [x] [Story 6] Simulator: turn off all but one kind → the last control is disabled and says why
- [x] [Story 7] Unit: a routine session ignores the preferences and the dictionary fill records nothing
- [x] [Story 8] Simulator: finish a session → the summary counts match the answers given
## Phase 12: Story 4, the reading after the tap (owner 2026-10-31)

- [x] [Story 4] Choose-meaning card: no reading before the tap; after it, the word's reading shows with the right meaning (checked and alarm sessions alike)
- [x] [Story 4] Simulator: tap a meaning → the reading appears; before the tap it is absent

- [ ] Open (phone, advisory): a week of daily sessions feels right; typing pinyin with the system
  keyboard is comfortable; the migration keeps the owner's real list (see `quickstart.md`)

## Phase 13: Stories 1 and 2, new words by level and good read-card sentences (owner 2026-10-31)

Story 1's order is units U1 and U2 of `specs/024-word-levels/tasks.md` (they come first; U3 there is independent).
Story 2 is units U4a-U4d and U5a-U5b below, in order. U4a and U5a rebuild `cedict.sqlite` like 024's U1, so the three run one after another, never in parallel. Each unit is one worker run (about 30 minutes). Paths:
`Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` = `Packages/LiteracyKit/Tests/LiteracyKitTests`.

### Unit U4a: the sentence score and the pass line from the corpus (Story 2)

Expected files: `Kit/Languages/LearningLanguage.swift`, `SimplifiedChinese.swift`, `Kit/Dictionary/CEDICTDictionary.swift`,
`Packages/LiteracyKit/Package.swift`, `Packages/LiteracyKit/Sources/SentenceLine/main.swift`, `tools/rime_corpus.py`,
`tools/build_dict.py`, the tools test, `cedict.sqlite`, `KitTests/SentenceScoreTests.swift`.

- [x] [Story 2] `KitTests/SentenceScoreTests.swift` first: a sentence's score is the mean of log(frequency + 1) of its
  words and its word count; each word count has its own line (5th percentile of its corpus bucket of at least 100,
  the last line for longer ones, no crash on an empty corpus); at least half of research R8's technical sample (labels, ingredient lists, contract text) fails the line; the line read from the dictionary's
  `meta.sentence_lines` makes `isGood` true at or above it; a dictionary with no line makes nothing good and says
  so (no hidden default)
- [x] [Story 2] `LearningLanguage.sentenceScore(_:)` and `goodSentenceLines` (defaults: none), Chinese from the
  dictionary's frequency column and meta; a batch frequency lookup in `CEDICTDictionary`
- [x] [Story 2] `Sources/SentenceLine` executable (kit scorer, kit segmenter): prints the corpus's 5th-percentile
  score per word count; `tools/rime_corpus.py` gets `sentences()` (simplified text per sentence) and `sentence_runs` calls it;
  `tools/build_dict.py` runs the executable (bounded, like `rime-compile`) and writes `meta.sentence_lines`; a tools
  test with a stubbed executable and a small corpus checks the percentile and the written value
- [x] [Story 2] Rebuild `cedict.sqlite`; kit tests that the shipped lines pass at least 95% of the keyboard's held-out sentences and refuse at least half of
  research R8's technical sample (a fixture, 23 lines; measured 14)

### Unit U4b: SchemaV5 and the rotation count (Story 2)

Expected files: `Kit/Vocabulary/SchemaV4.swift`, `VocabModels.swift`, `StoreMigration.swift`,
`StoreWorker+Practice.swift`, `KitTests/StoreMigrationTests.swift`, `KitTests/Practice/` (a new test file).

- [x] [Story 2] `KitTests/StoreMigrationTests.swift` first: a V4 store opens as V5 with every entry, answer and
  schedule intact and `isRepeat` false
- [x] [Story 2] SchemaV5: `PracticeAnswer.isRepeat`; V4 copied to its own file; lightweight stage; retarget
  `VocabEntry`, `Occasion`, `PracticeAnswer` and `VocabularyStore.schema`
- [x] [Story 2] `record` sets `isRepeat` from `updatesMemory == false`; `readAnswerCount(for:)` on the worker; test:
  the count ignores repeats and other card kinds

### Unit U4c: cut, choose and rotate over the word's own sightings (Story 2)

Expected files: `Kit/Practice/ReadSentenceChooser.swift`, `Kit/Practice/PracticeTypes.swift`, `PracticeSession.swift`,
`StoreWorker+Practice.swift`, `VocabularyStore+Practice.swift`, `KitTests/Practice/ReadSentenceChoiceTests.swift`.

- [x] [Story 2] `KitTests/Practice/ReadSentenceChoiceTests.swift` first, through the session: a sighting is cut to the
  sentence holding the word (a substring that is not the word does not count); the crop is kept only when the
  sentence is the whole sighting; sentences below the line are never chosen; best score first, ties newest;
  successive read cards of the word rotate through its good sentences and a wrong word's repeat keeps its
  sentence; a word with no good sentence of its own gets none from this step (U5b adds the fallback)
- [x] [Story 2] `ReadSentenceChooser` (pure; the language's `sentences(in:)`, `sentenceScore`, `goodSentenceLine`);
  `StoreWorker.passage(for:)` becomes the sighting fetch (newest, bounded) plus the rotation count; delete the
  "newest with a translation, else newest, whole text" rule it replaces; `PracticePassage` becomes the sentence
  (text, stored translation if the sentence is the whole sighting, crop)
- [x] [Story 2] Unit: the first card on 5,000 words stays within 0.5 s and no job ran on the main thread

### Unit U4d: the sentence's translation and the read card (Story 2)

Expected files: `Kit/Practice/PracticeSession.swift`, `App/Practice/PracticeSessionView.swift` (the read card), `App/Testing/UITestProfile.swift`, `App/AppServices.swift`, `Kit/Vocabulary/VocabularyStore+Seed.swift`, `UITests/PracticeFlowsUITests.swift`, `docs/testing.md`.

- [x] [Story 2] Test first: a cut sentence's translation comes from the injected `TextTranslating` after the card is
  shown and does not delay the first card; a whole-sighting sentence keeps its stored translation; a missing
  language pack leaves the translation out and the reveal still shows the reading, definitions and speak control
- [x] [Story 2] The session asks for the translation after the card is shown; the read card renders the sentence with
  the word highlighted and the translation when it arrives; reveal and grade stay 2 taps
- [x] [Story 2] Simulator: `tools/test.sh sim "PracticeFlowsUITests/<read test>"`: a seeded multi-sentence sighting shows
  one sentence, not the passage, its translation hidden before the reveal and shown after (`-uitest-seed-sentence`);
  own `executionTimeAllowance`. The rotation to the next good sentence is the kit test of U4c (a second read card of
  one word needs a second session, which the seeded list does not offer); the audit is `test05`'s, at the largest size

### Unit U5a: the bundled sentence bank and its attribution (Story 2)

Expected files: `Packages/LiteracyKit/Sources/SentenceLine/main.swift`, `tools/build_sentences.py`, the tools test,
`Packages/LiteracyKit/Package.swift`, `Sources/LiteracyDictionary/Resources/sentences.sqlite`, `docs/LICENSES.md`,
the About screen in `App/`, `docs/testing.md`.

- [x] [Story 2] Tools test first (a stubbed executable, a small corpus): the bank holds exactly the corpus
  sentences at or above the line, each with its Tatoeba id and score, and nothing else
- [x] [Story 2] `SentenceLine` gains a `bank` mode (score per sentence, kit scorer); `tools/build_sentences.py` builds
  `sentences.sqlite` from it and the line in `cedict.sqlite`; `Package.swift` copies the resource; the build prints its size: 11.35 MiB with the word index (82,788 sentences from 86,165 corpus rows; 4.37 MiB before the index), not the 1.5 MB R10 first expected (it
  counted only the 49,000 simplified-only lines; the corpus has 86,165 usable rows once traditional ones are converted)
- [x] [Story 2] `docs/LICENSES.md`: shipping Tatoeba sentences (CC BY 2.0 FR, blanket credit, link to tatoeba.org, the
  id kept per row); the About screen's Tatoeba line says the app shows sentences from Tatoeba, not only statistics;
  a test or simulator check that the About text is present
- [x] [Story 2] Review round 2: traditional lines converted by OpenCC `t2s` (pinned 1.4.2, build-time, plan Phase 13,
  `docs/LICENSES.md`) for the bank and the pass line alike; `sentence-line` cuts multi-sentence rows with the kit's
  `sentences(in:)` in both modes; the bank keeps each text once (the id is no longer unique); `meta.sentence_lines`
  and `sentences.sqlite` rebuilt
- [x] [Story 2] Review round 3: a converted line holding a CC-CEDICT traditional form whose simplified form differs
  (as the kit segments it: 著, 牠, 於) is dropped in `rime_corpus.sentence_rows`; pass line and bank rebuilt

### Unit U5b: fallback sentences on the read card (Story 2)

Expected files: `Kit/Dictionary/SentenceBank.swift`, `Kit/Languages/LearningLanguage.swift`, `SimplifiedChinese.swift`
(`exampleSentences(containing:limit:)`), `LearningLanguages.load`, `Kit/Practice/ReadSentenceChooser.swift`,
`PracticeSession.swift`, `KitTests/SentenceBankTests.swift`, `KitTests/Practice/ReadSentenceChoiceTests.swift`.

- [x] [Story 2] `KitTests/SentenceBankTests.swift` first: sentences holding the word as a word come back best score
  first (a substring that is not the word is dropped); a word the bank lacks returns none; a lookup on the whole
  bank is fast (bounded test; round 2 below indexes the words); the file is opened read-only
- [x] [Story 2] `SentenceBank` and the language hook; `LearningLanguages.load` takes the bank file the way it takes the
  dictionary
- [x] [Story 2] Through the session: a word with no good sentence of its own gets a bank sentence, rotated by the same
  count; with none in the bank either the card shows the word alone and still works; a word with a good own
  sentence never reads the bank (the bank's lookup is not called)
- [x] [Story 2] Edge cases: a word whose sightings are all typed uses its inserted text as the sentence; a word whose
  passage is gone uses the bank or the word alone

- [x] [Story 2] Round 2 (review: the `instr` scan took 308 ms for 什 and held the store worker): the bank gets
  `sentence_words(word, n)` built with it (`build_sentences.py`, the kit's segmenter via `rime_corpus.segment_tool`);
  the lookup is one indexed query with no segmentation; bank rebuilt (11.35 MiB, 82,788 sentences, 560,000 word
  entries). Tests: the whole-bank test bounds the slowest of the 200 most indexed words and 什 (3 ms measured; the
  old scan 301 ms); the 5,000-word first card also runs a word that falls back to the bank; "never reads the bank" counts
  the lookups; a word with no sighting at all gets a bank sentence or shows alone

### Closing for Phase 13

- [x] Update `spec.md`: Story 1 and Story 2 statuses and their **Open** lines from the results; the Status line
  counts; `tools/spec_coverage.py 011` passes; `docs/testing.md` maps any new class or stand-in

## Phase 14: the hint (Story 9, owner 2026-11-02, #70)

### Unit H1: the hint in the kit (Story 9)

Expected files: `Kit/Practice/PracticeSession.swift`, `Kit/Practice/ReadSentenceChooser.swift`,
`KitTests/Practice/HintTests.swift`.

- [x] [Story 9] `HintTests` first: the hint is a random pick (injected source) from the word's own good sentences
  and the bank's together; it never returns the sentence the card shows; it is nil when there is no good sentence;
  it runs off the main actor and comes back within 0.3 s on a 5,000-word list (worst case: a word that reads the
  bank); a hinted answer is recorded and scheduled like any other
- [x] [Story 9] `PracticeSession.hint(for:)`; reuse the chooser and the bank lookup, don't copy them

### Unit H2: the Hint control (Story 9)

Expected files: `App/Practice/PracticeSessionView.swift`, `App/Testing/` (if a stand-in is needed),
`LiteracyUITests/PracticeFlowsUITests.swift`, `docs/testing.md`.

- [x] [Story 9] `PracticeSentenceFlowsUITests` first: on write and choose cards, Hint shows a highlighted sentence once,
  with no reading or translation; on a read card it swaps the sentence; for a word with no sentence it is disabled
  and says why; grading after a hint is unchanged; accessibility audit passes
- [x] [Story 9] The control on each card kind, with a VoiceOver label; Story 9's status in `spec.md`, the Status line
  count, `tools/spec_coverage.py 011`
- [x] [Story 9] `AlarmFlowsUITests.test08`: an alarm card offers Hint and a hinted right answer counts (owner 2026-11-03)

## Phase 15: use the word in a sentence (Story 10, owner 2026-11-07, #73)

Order: SP1, SP2 and SP3 are independent; SP4 needs SP1, SP2 and SP3; SP5 needs SP2 and SP4; SP6 needs SP4; SP7 needs SP1
and SP6; SP8 needs all. Each unit is one worker run. Paths: `Kit/` = `Packages/LiteracyKit/Sources/LiteracyKit/`,
`KitTests/` = `Packages/LiteracyKit/Tests/LiteracyKitTests/`.

### Unit SP1: the four kinds and their rules (Story 10)

Expected files: `Kit/Vocabulary/VocabModels.swift` (`CardKind`), `Kit/Practice/Card.swift`,
`Kit/Practice/GapCheck.swift`, `Kit/Practice/PracticeSession.swift`
(`nextKind`'s two cheap rules only), `Kit/Alarm/AlarmChallenge.swift`, `KitTests/Practice/SentenceKindTests.swift`; the
switches over `CardKind` in `App/Practice/` and the tests that compile (`AlarmChallengeTests`, `PracticeSessionTests`).

- [x] [Story 10] `SentenceKindTests` first: `GapCheck` is right for the word typed with or without spaces and wrong for
  anything else (a reading, a longer word); `isSentence` and `isChecked` per kind; `nextKind` skips sentence kinds
  below familiarity 2 and the reading-aid kind for a language without a reading aid (as `CardKind.canBeAsked`); the alarm's step 0 has
  `.fillGap` and no routine has a self-graded kind. The stored-choice rule (owner 2026-11-08) is unit SP7
- [x] [Story 10] The `CardKind` cases, `isSentence`, `isChecked`, `canBeAsked`, `GapCheck`, alarm step 0. Until SP4 `nextKind` passes
  sentence kinds by, `build` returns nil for them, the preferences list hides them and the card view draws nothing; SP4, SP6 and SP7 remove each of these

### Unit SP2: SchemaV6 and the own-sentence store (Story 10)

Expected files: `Kit/Vocabulary/SchemaV5.swift` (V5 frozen), `Kit/Vocabulary/VocabModels.swift` (V6, the stage),
`Kit/Vocabulary/VocabularyStore.swift` (schema), `Kit/Practice/PracticeTypes.swift`, `Kit/Vocabulary/VocabularyStore+Practice.swift`,
`Kit/Vocabulary/StoreWorker+Practice.swift`, `KitTests/StoreMigrationTests.swift`, `KitTests/Practice/OwnSentenceStoreTests.swift`.

- [x] [Story 10] `StoreMigrationTests` first: a store written as V5 (entries, sightings, answers incl. repeats) opens as
  V6 with every row equal and no own sentence; `OwnSentenceStoreTests`: `record(_:ownSentence:)` writes the answer and the
  sentence in one save (a word that is gone keeps neither), off the main actor (the `offMain` check), deleting the entry
  deletes its sentences, `ownSentences(of:limit:)` is newest first, capped, with the total; `deleteOwnSentence(_:)` leaves
  the word and its answers; the V5 store also opens through the move into shared storage and takes a sentence
- [x] [Story 10] `SchemaV6`, `OwnSentence`, the stage, `record(_:ownSentence:)`, `ownSentences(of:limit:)`,
  `deleteOwnSentence(_:)`; V5 to its own file; `data-model.md` corrected to the code

### Unit SP3: the commenter behind its protocol (Story 10)

Expected files: `Kit/Practice/Sentences/SentenceCommenting.swift`, `Kit/Practice/Sentences/SystemSentenceCommenter.swift`,
`KitTests/Practice/Support/FakeSentenceCommenter.swift`, `KitTests/Practice/SentenceCommenterTests.swift`.

- [x] [Story 10] First re-check, in the installed SDK's `FoundationModels.swiftinterface`, the names the plan uses
  (`SystemLanguageModel.default.availability` and its three reasons, `supportsLocale(_:)`, `LanguageModelSession`,
  `@Generable`, `respond(to:generating:)`, the `LanguageModelError` cases); if one differs, change the plan line and go on
- [x] [Story 10] `SentenceCommenterTests` first, on pure functions: the mapping of availability to
  `CommentAvailability` (errors are all one `SentenceCommentError`: `LanguageModelError` is iOS 27 only); the prompt text for each kind (reading-aid says tones optional; translate holds the original); a prompt
  for the longest allowed sentence is under the context size by a rough count; the fake records its calls
- [x] [Story 10] The protocol, the value types, `SystemSentenceCommenter` (thin: one session per comment, no tools, off the
  main actor). The model call itself is not unit-tested (no model on the Mac runner); say so in the commit

### Unit SP4: building the cards and the session flow (Story 10)

Expected files: where `build` lives (`Kit/Practice/PracticeSession.swift`, with `PracticeSession+Sentences.swift` if it grows),
`Kit/Practice/Card.swift` (`SentencePrompt`), `Kit/Practice/ReadSentenceChooser.swift`,
`KitTests/Practice/SentenceCardTests.swift`, `KitTests/Practice/SentenceSessionTests.swift`.

- [x] [Story 10] `SentenceCardTests` first: fill gap blanks every occurrence of the word in a good sentence; translate
  holds the translation and the original and is not built until the translation exists; `nextKind` (now async) skips fill gap for a word with no good sentence and translate when none has a translation yet; the pool is the hint's (one
  implementation: a test fails if `hint(for:)` and the builder disagree); no hint on sentence kinds
- [x] [Story 10] `SentenceSessionTests` first, driving `PracticeSession`: `submit(sentence:)` then `grade(knew:)` is
  accepted while the fake commenter is still suspended (grading never waits); the comment then arrives into
  `comment`; unavailable and failing commenters leave grading working and set the state; the commenter runs off the main actor; the
  answer is recorded and scheduled like any other and the sentence is kept with its kind and grade; `submit(gap:)` is right or wrong at once; a wrong
  sentence card is repeated; leaving mid-comment cancels it; `commentLatency` is measured with the fake clock
- [x] [Story 10] `nextKind` async with the pool rules, the builder cases, `submit(sentence:)`, `submit(gap:)`, `CommentState`, `commentLatency`, the
  `SentenceCommenting` initializer parameter (default `SystemSentenceCommenter`); delete any duplicate good-sentence gathering

### Unit SP5: own examples (Story 10)

Expected files: `Kit/Practice/ReadSentenceChooser.swift`, `Kit/Vocabulary/StoreWorker+Practice.swift`,
`KitTests/Practice/OwnExampleTests.swift`.

- [x] [Story 10] `OwnExampleTests` first: a "Knew" Han sentence that contains the word and scores good is picked by a read card
  and by a hint; a "Forgot" one, a reading-aid one, one that scores below the line and one without the word are not; the
  lookup is one fetch per card (counted); a sentence deleted with `deleteOwnSentence` is no longer picked; and the 5,000-word first card is still within 0.3 s (a test named `latency...`, worst case: a level-2 word whose pool reads the bank and has many own sentences)
- [x] [Story 10] The chooser reads the word's own sentences from the store with the sightings; no second path
- [x] [Story 10] `TranslateAheadTests` first (coordinator 2026-11-08): while a session is open the pool sentences of its
  words are translated ahead through the session's translator, a few per word (bounded), one at a time, off the main
  actor and never before a card; a translate card is then built from any good sentence; only when translate is an
  enabled kind; leaving stops it. `Kit/Practice/PracticeSession.swift`, `KitTests/Practice/TranslateAheadTests.swift`

### Unit SP6: the stand-in, the sentence card screens and the write flows (Story 10)

Expected files: `App/Testing/UITestProfile.swift` (commenter, `-uitest-seed-level`), `App/Practice/SentenceCardViews.swift`,
`App/Practice/PracticeSessionView.swift`, `App/Practice/PracticePreferencesView.swift` (title cases), `docs/testing.md`,
`UITests/PracticeFlowsUITests.swift`.

- [x] [Story 10] `PracticeSentenceFlowsUITests` first (own `executionTimeAllowance` each): flows 2, 3 and 5 of the plan: write, reading-aid and translate cards, with the
  slow commenter (checking, grade before the comment, then the comment) and the unavailable reason; bounded waits, named.
  `test19` to `test22` pass together; each fails with the sentence view removed, and `test19` and `test20` fail with the grade buttons held back until the comment.
- [x] [Story 10] `UITestSentenceCommenter` and its launch arguments, the level-2 seed, the three screens with VoiceOver labels,
  the comment block, the `comment-ms` element; the `docs/testing.md` stand-in row. Also `LearningLanguage.readingAidName` ("pinyin"), the
  reading-aid card's label. Fill gap is drawn by unit SP7

### Unit SP7: fill the gap, preferences and routines (Story 10)

Expected files: `App/Practice/SentenceCardViews.swift`, `Kit/Practice/PracticePreferences.swift`,
`KitTests/Practice/PracticePreferencesTests.swift`, `App/Setup/SetupView.swift` (the same list, check only),
`UITests/PracticeFlowsUITests.swift`, `UITests/AlarmFlowsUITests.swift`.

- [x] [Story 10] `PracticePreferencesTests` first (owner 2026-11-08): an install with the old `practice.kinds` key holding the
  three kinds reads all seven; one that had turned write-the-reading off reads six, still without it; the old key is gone
  after the first read; turning a kind off or on is kept; at least one kind stays on; a new install reads all seven
- [x] [Story 10] `PracticePreferences` stores the kinds switched off (`practice.offKinds`) and converts the old key once

- [x] [Story 10] First, flows 1 and 4: fill gap right and wrong, no Hint control on any sentence card, the four kinds in settings and a level-1 word
  getting none; `AlarmFlowsUITests`: an alarm card can be a fill gap and is never a self-graded sentence card (the flow cannot be reached on the seeds: only 天气 is at level 2, so the alarm never rotates to a gap card; `AlarmChallengeTests` holds step 0's kinds and that a right and a wrong gap answer count, and the card view is the one practice flows 23 and 24 drive)
- [x] [Story 10] The fill-gap view; the preference list shows the new kinds (hidden for a language without a reading aid)

### Unit SP8: the word's sentences, the migration flow and closing (Story 10)

Expected files: `App/ToLearn/EntryDetailView.swift`,
`UITests/PracticeFlowsUITests.swift`, `UITests/CaptureFlowsUITests.swift` (the migration test, `test14`), `specs/011-word-practice/spec.md`,
`specs/011-word-practice/quickstart.md`, `docs/testing.md`.

- [x] [Story 10] First, flows 6, 6b, 7 and 8, and a detail check that kept sentences are listed newest first, capped at 20 with a count, and that a row is deleted only after the confirmation (owner 2026-11-08); the existing migration test (`test14`, `-uitest-seed-from earlier`) still passes through the chain to V6
- [x] [Story 10] The detail's list with its confirmed delete (`deleteOwnSentence`); the seed; the telemetry scan test gets no commenter case: practice writes no telemetry
- [x] [Story 10] Update `spec.md`: Story 10's status and **Open** from the results, the Status line counts, the comment's
  budget left open until measured on the phone; add the phone notes to `quickstart.md` (the model's wording for Chinese,
  the measured comment time, whether the model reads tone-free pinyin); `tools/spec_coverage.py 011` passes
