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

- [ ] [Story 4] Choose-meaning card: no reading before the tap; after it, the word's reading shows with the right meaning (checked and alarm sessions alike)
- [ ] [Story 4] Simulator: tap a meaning → the reading appears; before the tap it is absent

- [ ] Open (phone, advisory): a week of daily sessions feels right; typing pinyin with the system
  keyboard is comfortable; the migration keeps the owner's real list (see `quickstart.md`)
