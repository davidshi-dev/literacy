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
  the sentence (Phase 13 below replaces the old newest-sighting rule; no sentence left means the word alone); choose-meaning picks 3 wrong meanings from other list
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

## Phase 13: new words by level, good read-card sentences (owner 2026-10-31)

Story 1's order is plan 024 (units U1 and U2; `specs/024-word-levels/plan.md`). Story 2's sentences, in the kit
behind `LearningLanguage`:

- **Cut**: a sighting is split with `LearningLanguage.sentences(in:)`; the sentences holding the word (as a
  segmented word, not a substring) are the candidates. The crop is kept only when the sentence is the whole sighting.
- **Score and line** (research R8): `LearningLanguage.sentenceScore(_:)` is the word count and the mean of log(frequency + 1)
  over the sentence's words (Chinese: `entries.frequency`, segmented by the app's own segmenter, unknown words 0). The
  pass line is the 5th percentile of that score over the ordinary corpus (Tatoeba) per word count (a count with at
  least 100 corpus sentences; longer sentences use the last line), computed by the build with the same kit scorer
  through a package executable `sentence-line`, run by `tools/build_dict.py` like `rime-compile`, and stored in
  `cedict.sqlite` `meta.sentence_lines`. A sentence is good when its score is at or above the line for its word count. No line is
  tuned: the one choice is "ordinary" = the corpus, and the percentile is its tolerance (95% of ordinary
  sentences pass).
- **Choose and rotate** (research R9): good sentences ranked best score first, then newest; the card shows
  index `readAnswers mod count`, where `readAnswers` counts the word's read answers that are not repeats. A
  repeat card reuses the card as built, so it keeps its sentence. `PracticeAnswer` gains `isRepeat` (SchemaV5,
  lightweight, data-model.md) because a repeat cannot be told from an answer otherwise.
- **Bound**: only the newest sightings are examined (a fixed bound, a latency cap, not a quality rule); the chooser
  runs on the store worker (off the main actor) and a unit test holds the 0.5 s first card on 5,000 words.
- **Fallback** (research R10): `sentences.sqlite` (new resource in `LiteracyDictionary`) holds the corpus
  sentences that pass the line, with score and Tatoeba id, built by `tools/build_sentences.py` through the same
  executable. `LearningLanguage.exampleSentences(containing:limit:)` (default none; Chinese reads the bank through
  its word index, built with the bank by the kit's segmenter: one indexed query, nothing segmented at lookup). It is asked only when the word has
  no good sentence of its own, and its sentences rotate by the same count; with none there either the card shows
  the word alone. The bank is built from converted lines (OpenCC, below), each row cut into sentences by the
  kit's `sentences(in:)` and each sentence scored alone; a text appears once, and a cut row's sentences share its id.
- **Translation**: an own sighting that is the whole sentence keeps its stored translation; a cut sentence and a
  bank sentence are translated on device by the existing `TextTranslating` the session is given, after the first
  card shows (the reveal waits for it only to fill in the translation line; a missing language pack leaves the
  line out and everything else shows).

Constitution Check additions:

- I On-device: the bank is bundled; translation is on-device; nothing is sent or downloaded. Pass.
- II Apple frameworks: SQLite, NaturalLanguage; the executable uses the kit. One build-time dependency, not shipped:
  OpenCC (PyPI `opencc`, pinned 1.4.2 released 2026-08-22, past the two-week rule; Apache-2.0; entry in
  `docs/LICENSES.md`). Reason: Tatoeba's traditional lines (about 40,000 of 89,000) must become standard simplified
  by phrase; CC-CEDICT's per-character pairs left 什麽, 於 and 著 forms nobody writes. It is installed into the
  gitignored `tools/.cache/py` by `python3 tools/rime_corpus.py` (run by `tools/test.sh unit`), never linked from
  another checkout. `rime_corpus.converter()` is the one place that converts; the pass line and the bank read through it
  now; the keyboard's grammar model and prediction files (`RimeEngine/Resources/rime/*`, `zh-hans-literacy.gram`) are rebuilt
  from the cleaned corpus (004 research R30). Pass.
- III Shared core: cut, score, rotation and fallback are kit code behind `LearningLanguage`; the read card only
  renders the card it is given (a second routine reusing practice gets the same sentences). Pass.
- IV Test-first: `SentenceScoreTests`, `ReadSentenceChoiceTests`, `SentenceBankTests`, a V4 to V5 migration test,
  a tools test for the line and the bank; one simulator flow for the read card. Reuses the translation stand-in
  (confirm in U4d). Pass.
- V YAGNI: the bank carries a word index (the `instr` scan measured 308 ms for 什, over the first card's budget), no
  stored cursor, no native-language sentence pairs. Pass.
- VI Fewest taps: a read card is still 2 taps (reveal, grade); sentences add no control. Pass.
- Dataset licence: Tatoeba sentences are CC BY 2.0 FR. They are already a build input; shipping them needs
  attribution in the About screen (blanket credit with a link to tatoeba.org; each row keeps its Tatoeba id so a
  per-sentence link is possible) and an updated `docs/LICENSES.md`. Pass with that task (U5a).
- Performance: choosing runs off the main actor; one first-card budget (0.5 s); the bank is read only when a word
  has no good sentence of its own.

Layout additions: `Kit/Practice/ReadSentenceChooser.swift`, `Kit/Dictionary/SentenceBank.swift`,
`Kit/Vocabulary/SchemaV4.swift` (V4 copied to its own file) and `SchemaV5` in `VocabModels.swift`;
`Packages/LiteracyKit/Sources/SentenceLine/main.swift` (executable) in `Package.swift`; `tools/rime_corpus.py`
(`sentences()` shared with `sentence_runs`), `tools/build_dict.py`, `tools/build_sentences.py`;
`Packages/LiteracyKit/Sources/LiteracyDictionary/Resources/sentences.sqlite`; `App/Practice/ReadCardView.swift`;
About screen text in `App/`.

## Phase 14: the hint (Story 9, owner 2026-11-02, #70)

- Kit: `PracticeSession` gets `hint(for:)`, run off the main actor. It gathers the word's good sentences: its own,
  from `ReadSentenceChooser.goodSentences`, plus the bank's, from `exampleSentences(containing:limit:)` with Story 2's
  bounded lookup. It returns one at random, never the sentence the card already shows, or nil when there is none.
  The random source is injected so tests are deterministic. The card's grading path is untouched (Story 5).
- App: `PracticeSessionView` shows a "Hint" control on each card kind. On write and choose cards it reveals the
  sentence once, highlighted, with no reading or translation. On read cards it swaps the shown sentence. When nothing
  can be shown it is disabled and its label says why. It has a VoiceOver label.
- Checks: kit unit tests (random pick over own and bank sentences, excludes the shown one, nil case, off main, within
  Story 1's 0.3 s on a 5,000-word list), and one `PracticeFlowsUITests` test (hint on each kind, disabled state,
  grading unchanged).
