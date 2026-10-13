# Plan 011: Word Practice

## Approach

All practice logic lives in a new `Practice/` folder in LiteracyKit; the app only renders a session's
state.

- `Scheduler` (pure functions, FSRS, research R1): given a memory state, a grade and a time, returns
  the new state and next due time; maps the run of right answers to familiarity (R2).
- `PracticeSession` (`@MainActor @Observable`, one per session): holds the queue, the current
  `Card`, and the answers given. Built with a `SessionConfiguration` (length, card kinds, number of
  meanings, word order, whether to fill from common words) and a `Clock`. `answer(_:)` grades the
  card, saves the answer through the store at once, schedules a wrong word's repeat at the end (the
  repeat is saved but leaves the memory state alone, R2), and prepares the next card. `undoKnown()`
  restores the snapshot kept before "I know this" (R7). "Don't know" on a write card is a wrong
  answer. Routines (alarm, gate, watch, feed) create their own sessions with their own
  configuration and read `answers` as they arrive.
- `CardBuilder`: turns an entry into a read, write-the-reading or choose-meaning card. Read cards pick
  the sighting (newest with a translation; no passage left means the word alone); choose-meaning picks 3 wrong meanings from other list
  words' first definitions, then `commonWords` (R5), never equal to the right one.
- `LearningLanguage.checkReading(_:readings:)` (R3) and `commonWords(limit:excluding:)`; Simplified
  Chinese implements both. A language without a reading aid returns nil and the kind is skipped.
- `VocabularyStore` gains practice queries and writes on the store worker: `practiceCounts` (due now,
  new left today, practised today, next due time), `dueEntries(limit:)`, `newEntries(limit:)`, `record(_ answer:)`, and `setFamiliarity` now also
  resets the schedule (R2).
- `PracticePreferences` (shared defaults, like `KeyboardSettingsStore`): enabled kinds, cards per
  session, new words per day.
- Nothing due and no new words left today: `PracticeView` says nothing is due and when the next
  word is, and offers "Learn more new words", a session built with the extra-new-words limit (R6).

App: a practice button in the bottom bar opens `PracticeView` (counts, start, next due, "Learn more new words") and `PracticeCardView`
(one view per card kind, a reveal that reuses `SpeakButton`), then `PracticeSummaryView`. Setup gets
a practice step; the same `PracticePreferencesView` is reachable from settings. The word detail adds
next due time and the last five answers.

## Constitution Check

- I On-device: memory state and answers live in the To Learn store, are deleted with the entry
  (cascade), and nothing is sent. Pass.
- II Apple frameworks: SwiftData and SwiftUI only; FSRS is written in the kit. Pass.
- III Shared core: scheduling, card building, answer checking and session flow are in LiteracyKit, so
  the alarm, watch and gate reuse them; screens are adapters. Pass.
- IV Test-first, no phone: `SchedulerTests` (run bands, hand-set levels, repeat leaves state), `CardBuilderTests`, `PracticeSessionTests` (fake clock,
  in-memory store), `ReadingCheckTests` before code; a practice flow on the simulator with a seeded
  list (`-uitest-seed`). No new stand-in: practice uses no OS service. Pass.
- V YAGNI: no parameter fitting, no streaks, three card kinds. Pass.
- VI Fewest taps: first card in 2 taps from the main screen; 1 tap to answer choose-meaning, 2 for
  read; undo is one tap with no confirmation. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/`: `Scheduler.swift`, `PracticeSession.swift`,
  `SessionConfiguration.swift`, `Card.swift`, `CardBuilder.swift`, `PracticePreferences.swift`,
  `PracticeSummary.swift`; `Support/Clock.swift` (new: the kit has no clock yet).
- `Vocabulary/VocabModels.swift`: `SchemaV4` (see `data-model.md`), lightweight migration from V3.
- `Vocabulary/StoreWorker.swift`, `VocabularyStore+Practice.swift`: the practice queries and writes.
- `Languages/LearningLanguage.swift`, `SimplifiedChinese.swift`: `checkReading`, `commonWords`.
- `App/Practice/`: `PracticeView`, `PracticeCardView`, `ReadCardView`, `WriteReadingCardView`, `ChooseMeaningCardView`, `PracticeSummaryView`,
  `PracticePreferencesView`; a bottom-bar button; a step in `App/Setup/SetupView.swift`.
- `App/ToLearn/EntryDetailView.swift`: next due and last answers.
- Tests: `Packages/LiteracyKit/Tests/LiteracyKitTests/Practice/`; `UITests/PracticeFlowsUITests.swift`.
