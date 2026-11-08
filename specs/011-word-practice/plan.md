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
  Story 1's 0.3 s on a 5,000-word list), and one `PracticeSentenceFlowsUITests` test (hint on each kind, disabled state,
  grading unchanged).

## Phase 15: use the word in a sentence (Story 10, owner 2026-11-07, #73)

### Kit

- `CardKind` gains `writeSentence`, `writeSentenceReading`, `translate`, `fillGap` (raw values stored in
  `PracticeAnswer.kindRaw`, a string, so answers need no change). Two derived properties replace scattered checks:
  `isSentence` (all four) and `isChecked` (`writeReading`, `chooseMeaning`, `fillGap`). `nextKind(for:)` in
  `PracticeSession` (synchronous today; it becomes async, because the last two rules need one bounded pool lookup)
  skips a sentence kind for a word below familiarity 2, for `writeSentenceReading` when
  `checkReading` is nil (the rule write-the-reading already uses), for `fillGap` when the word has no good sentence,
  and for `translate` when no good sentence has a translation yet. Skipping goes to the next enabled kind, as it does now.
- `Practice/Sentences/SentenceCommenting.swift`: the model behind a protocol, so the kit and the simulator never import
  it directly.
  - `protocol SentenceCommenting: Sendable { func availability(for language: String) async -> CommentAvailability;
    func comment(on: SentenceToComment) async throws -> SentenceComment }`.
  - `CommentAvailability`: `.available` or `.unavailable(Reason)` with `Reason` = `deviceNotEligible`, `notEnabled`,
    `notReady`, `languageUnsupported`. `SentenceToComment`: the word, the user's sentence, the kind, the original
    sentence for translate, the learning and native language. `SentenceComment`: `isRight: Bool`, `problem: String?`
    (one line).
  - `SystemSentenceCommenter` (same folder, `import FoundationModels`): `SystemLanguageModel.default.availability`
    (`.available`, or `.unavailable(.deviceNotEligible | .appleIntelligenceNotEnabled | .modelNotReady)`) and
    `supportsLocale(_:)` for the learning language give `availability`. `comment` makes a new
    `LanguageModelSession(instructions:)` per comment (one word and one sentence, far inside the 4,096-token context
    that `contextSize` reports; no tools, no history) and asks for a `@Generable` `{ isRight, problem }`. The instructions
    say the sentence may be pinyin without tones for reading-aid cards, and ask for the problem in the native language.
    Every error except cancellation (`GenerationError` on iOS 26; `LanguageModelError` is iOS 27 only) maps to
    "no comment" (`SentenceCommentError`), never to a grade; the call is `respond(to:generating:)` (iOS 26,
    confirmed in the SDK interface 2026-11-08), marked `@concurrent` so it runs off the main actor. It runs in a detached task, never on the main actor, and
    is cancelled when the card goes. Needs iOS 26.0, under the app's 26.1 target, so no `#available` branch.
    Checked on 2026-11-08 against the iOS 27.0 SDK's `FoundationModels.swiftinterface` in Xcode (not Apple's website,
    which this run could not open); the first worker re-checks the signatures it uses.
- `Practice/Sentences/SentenceCard.swift`: `Card` gains `sentence: SentencePrompt?` (fill gap: the sentence cut at every
  occurrence of the word, a blank between the pieces; translate: the native-language translation and the original; write kinds: nothing,
  the word is on the card). `GapCheck.isRight(typed:word:)` removes all whitespace from both and compares; the typed
  text has to be exactly the word (no tones, no reading aid), so it lives with the card, not in `LearningLanguage`.
- `CardBuilder` builds the four kinds. Fill gap and translate take one good sentence from the same pool the hint uses
  (`ReadSentenceChooser.goodSentences` plus the bank's, Story 2's bounded lookup) with the injected `pick`; fill gap
  blanks every occurrence of the word; translate uses the sentence's stored translation or the one `PracticeSession`
  already requests ahead for read cards (the `translated` cache), and is not built before it exists, so a card never waits
  on Apple Translation. One implementation of "a word's good sentences": `hint(for:)` and the builder share it.
- `PracticeSession`, for the three self-graded kinds: `submit(sentence:)` stores the typed text in `result`
  (new `SentenceResult { typed, original }`), starts the comment task and sets `comment: CommentState`
  (`.checking`, `.ready(SentenceComment)`, `.unavailable(Reason)`, `.failed`). `grade(knew:)` is accepted straight
  after submit, before the comment arrives (it does not wait on it), and records the answer like any other. For a fill-gap card `submit(gap:)`
  checks with `GapCheck` and finishes at once, like `submit(reading:)`. Sentence answers move familiarity and the
  schedule exactly as the other kinds do (Story 5), and a wrong one is repeated as the same kind, through the existing repeat list. `hint(for:)` returns nil for
  sentence kinds and `hintAvailable` is false (the control is not shown).
  `commentLatency: Duration?` is measured from submit to `.ready`/`.failed` with the injected clock.
- The session gets a `SentenceCommenting` through its initializer (default: `SystemSentenceCommenter`), like
  `translator`. Routines build their sessions with their own kinds, so they never ask for a comment: no routine
  config contains a self-graded sentence kind (`AlarmChallenge` step 0 adds `.fillGap`; steps 1 to 3 stay choose-meaning only, because the easier steps must stay guessable: see the unit-test model in `AlarmChallengeTests`).
- `PracticePreferences.kinds` (owner 2026-11-08, unit SP7): the four sentence kinds are on by default, including for an install
  that already chose its kinds. The choice is stored as the kinds switched off (`practice.offKinds`), so a kind added later is
  on unless the owner turned it off; the first read of an install with the old `practice.kinds` key turns it into the off
  set (the kinds missing from it, among the three it knew) and removes the old key. A later toggle writes only the new key. The settings and setup lists show the
  four new kinds (a language without a reading aid hides the reading-aid kind, as it hides write-the-reading).

### Store and migration (data-model.md, Phase 15)

- `SchemaV6` = V5 plus a new model `OwnSentence` (cascade-deleted with its entry). V5 moves to its own file
  `SchemaV5.swift` like V4 did. The change adds a model and defaulted attributes only, so the stage is
  `.lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self)`; every entry, sighting and answer carries over
  untouched. The owner's store is the first test: a V5 store seeded with sightings and answers opens as V6 with the
  same rows and no sentence, in `StoreMigrationTests`, and the existing UI-test seed (`-uitest-seed-from earlier`, built) opens through the whole chain, now ending at V6, so one flow
  proves the migration on the real app; the seed itself is not changed.
- `VocabularyStore.record(_:ownSentence:)`: the answer and the sentence are written in one store job and one save, so a
  sentence is never kept without its grade or the reverse. Off the main actor (`offMain`), one job per graded card, no
  per-word loops. `ownSentences(of:limit:)` gives the detail's list (newest first, with the total) and
  `deleteOwnSentence(_:)` removes one; the word and its answers stay. Practice queries are not changed: the extra model is
  fetched only for the detail and for the sentence pools.
- `ReadSentenceChooser` / the shared pool add the word's "Knew" own sentences that contain the word in the learning
  script and pass `goodSentenceScore` (computed on read, not stored, so a new corpus changes it without a migration).
  A reading-aid sentence is never an example. Hints and read cards (Stories 2 and 9) therefore pick them without any code of their own.

### App

- `PracticeSessionView` picks a card view by kind; the four new views live in `App/Practice/SentenceCardViews.swift`
  and share a `SentenceEntryField` (a multi-line field, Submit disabled while empty, `autocorrectionDisabled`; the Chinese
  keyboard is the owner's, the field forces no input mode).
  - Write a sentence: the word, its reading and meaning hidden until graded, the field, "Submit". After: the user's
    sentence, the comment block, "Forgot" and "Knew" buttons (the same buttons as read cards).
  - Write in the reading aid: the same view with a prompt that says "in pinyin, tones optional" (the language
    supplies the label), the field in Latin script.
  - Translate: the native translation as the prompt, the field, "Submit"; after: the user's sentence, the original, the comment, the grade buttons.
  - Fill the gap: the sentence with a visible blank, a field, "Check"; after: right or wrong with the word, as write-the-reading
    shows its result. No Hint control.
  - The comment block says "Checking..." until the comment arrives, then "Looks right" or "Not quite" and the one line;
    when unavailable, one line naming the reason (device not eligible, Apple Intelligence off, model not ready, language
    not supported) and nothing blocks the grade buttons. It has VoiceOver labels, and an accessibility announcement
    (`AccessibilityNotification.Announcement`) when the comment arrives. Dynamic Type: the block wraps, no fixed height.
- `PracticePreferencesView` and the setup step list the new kinds through the same `ForEach(CardKind.allCases)`;
  `CardKind.title` gains four cases.
- `EntryDetailView` lists the word's own sentences (sentence, kind, grade, time) under the last answers; the list is capped
  at the 20 newest with a count (a word can be written many times; Constitution V bounds on growth). Each row can be deleted
  after a confirmation, as a sighting can (001 Story 12: the `confirmDelete` the card's sentence uses); it calls
  `VocabularyStore.deleteOwnSentence(_:)`, off the main actor. The sentence stops being an example at once, because the
  pool reads the store (unit SP5).
- The timings: a practice card has no debug timings line today, so one is added to the sentence cards (DEBUG): the comment's
  milliseconds as a one-point element `comment-ms`, as `stall-meter` does (`docs/testing.md`). The number is read on the phone
  to set Story 10's budget; until then the target is the shape (off main, grading never waits).

### Stand-in

- `FakeSentenceCommenter` (kit tests) and its app twin `UITestSentenceCommenter` in `App/Testing/UITestProfile.swift`:
  `-uitest-commenter available|slow|unavailable-<reason>|failing`. `slow` takes `-uitest-comment-delay <ms>` (so the "checking" state and
  "grade before the comment" are observable); the verdict is right when the typed text holds the word, else not right
  with a fixed problem line. A `docs/testing.md` row records it with its launch arguments and the flows that use it.
  The real model is not run on the simulator; what it says is advisory phone checks in `quickstart.md`.
- The seeded word for these flows needs familiarity 2 and a good sentence with a translation: the existing one-word
  seed (天气, Story 2) gets a second variant `-uitest-seed-level 2` (see the tasks).

## Constitution Check, Phase 15

- I On-device: the sentence, the original and the comment never leave the phone. `SystemLanguageModel` runs on-device
  (the system model; the Private Cloud Compute model class in the SDK is never used, so there is no server call); the
  kit imports no networking for it. Own sentences are stored in the To Learn store, cascade-deleted with the word, and are not in telemetry or
  bug reports: practice writes no telemetry (`PracticeSession` has no telemetry writer), so there is no sentence
  case to add to the existing "no Han text in telemetry" scan. Pass.
- II Apple frameworks: FoundationModels, SwiftData, SwiftUI. Pass.
- III Shared core: kinds, building, checking, the comment state and the grading flow are in LiteracyKit; the
  views are adapters that render `PracticeSession`; the alarm and other routines reuse the same session. Pass.
- IV Test-first, no phone: kit tests with `FakeSentenceCommenter`, a migration test, and flows on a stand-in. The model
  itself is not testable in the simulator: that is stated, with the stand-in row; its wording quality is an advisory
  phone note. Pass, with that limit.
- V YAGNI: no scoring by the model, no model-generated sentences or hints, no editing kept sentences, no cloud model. A kept sentence can be deleted from the word's detail (owner 2026-11-08).
  Pass.
- VI Fewest taps: a sentence card is type, Submit, one grade tap; a fill gap is type, Check. Pass.

## Flows (Phase 15)

`PracticeSentenceFlowsUITests`, on the stand-in commenter and the level-2 seed:
1. a word at level 2 gets each of the four kinds, and a level-1 word gets none (the kinds list in settings is the lever);
2. write a sentence: Submit, "checking" while slow, the grade buttons present before the comment, then the comment, then Knew; the sentence appears in the word's detail;
3. reading aid and translate cards show their prompts; translate shows the original after submit;
4. fill the gap: right and wrong, no Hint control on it or on any other sentence card, and an alarm card offers fill gap but no self-graded sentence kind;
5. unavailable commenter: the reason is shown and Knew still records;
6. a Knew sentence becomes a read-card or hint example only when good (the seeded sentence is good; a pinyin one is not);
6b. deleting a kept sentence in the detail asks first, removes it, and it is no longer a read-card or hint example;
7. migration: `-uitest-seed-from earlier` still opens through the chain to V6 (its 7 words listed, no sentences);
8. accessibility audit on each card, at default and large Dynamic Type.
