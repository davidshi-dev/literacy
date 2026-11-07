# Tasks 017: Word of the Hour

**Input**: `spec.md`, `plan.md`, `research.md` (R1-R8), `data-model.md`.
**Order**: test first for every LiteracyKit task. Work in `.worktrees/017-daily-word` (branch `017-daily-word`);
paths are from the repo root; `Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` =
`Packages/LiteracyKit/Tests/LiteracyKitTests`. Units are one worker run each (about 30 minutes) and go in order.
**Before U1**: 024 and 011's U4a and U5a are on main (they rebuild `cedict.sqlite`; research R3); fast-forward the
branch to main first. U7 also waits for 011 U5b.

## Unit U1: the word order in the dictionary build and the kit accessor (Story 1)

Expected files: `tools/build_dict.py`, its tools test, `cedict.sqlite`, `Kit/Languages/LearningLanguage.swift`,
`Kit/Languages/SimplifiedChinese.swift`, `Kit/Dictionary/CEDICTDictionary.swift`,
`KitTests/CEDICTDictionaryTests.swift`, `KitTests/SimplifiedChineseTests.swift`.

- [x] [Story 1] Tools test first (a stubbed list, no network): `word_order` holds every word with a level or a
  frequency once, ranks run level ascending (a word with no level after the highest level), then frequency
  descending, then `entries.id`; a word with neither is absent; the build prints the row count and the file size
- [x] [Story 1] `tools/build_dict.py` writes `word_order`; rebuild `cedict.sqlite` with the real inputs
  (`--input`/`--download`; `tools/.cache` is not linked) and report the file's size growth. The shipped file was
  patched in place with `--word-order` (the CEDICT source release is no longer downloadable): 87,183 rows, +1.35 MiB
- [x] [Story 1] `KitTests/CEDICTDictionaryTests.swift` first: `learnableWords(after:limit:)` returns the next words
  in rank order after a given rank, with their ranks, and none past the end; the file opens read-only; a read of
  200 words from rank 0 of the real dictionary is bounded (< 20 ms)
- [x] [Story 1] `LearningLanguage.learnableWords(after:limit:)` (default none) and `CEDICTDictionary`'s query;
  `SimplifiedChinese` returns only words its `isLearnable` accepts; `KitTests/SimplifiedChineseTests.swift` covers
  that a non-Han entry is skipped and that a language without a list returns none
- [x] [Story 1] Unit (the target's source): the first words of the real order are level 1, most common first

## Unit U2: schedule, settings and picker (Story 1)

Expected files: `Kit/WordOfTheHour/WordSchedule.swift`, `WordOfTheHourSettings.swift`, `WordPicker.swift`,
`Kit/Vocabulary/VocabularyStore.swift` (or `+Practice.swift`, a batched exists-read if `sightingCounts` does not
fit), `KitTests/WordOfTheHour/WordScheduleTests.swift`, `WordPickerTests.swift`.

- [x] [Story 1] `WordScheduleTests` first: the file round-trips; a missing or corrupt file reads as empty and is
  replaced on the next write; two writers (the test runs two tasks, as the app and the extension would) never lose
  an entry (`NSFileCoordinator`); dropping the future entries removes their words from `shown` and keeps the
  past ones; pruning keeps the current entry and the uncollected ones
- [x] [Story 1] `WordPickerTests` first, through `WordPicker.pick`: the first learnable word in rank order that is
  neither in the list nor in `shown`; a word deleted from the list becomes eligible again unless it was shown; a
  words-beyond-the-level-list pick comes after the highest level; words skipped (non-learnable, excluded) do not
  count against the batch; a pair with no words returns nil
- [x] [Story 1] Test: on a 5,000-word list the pick takes < 50 ms and no store job ran on the main thread
  (`VocabularyStore.offMain`)
- [x] [Story 1] `WordOfTheHourSettings` (first/last hour, defaults 8 and 22, last never before first); its test
- [x] [Story 1] `WordSchedule`, `WordPicker`; the batched store read (a count per batch of the order, `StoreWorker.unlisted`:
  loading 5,000 rows to test membership took 80-110 ms, a count loads none; `learnableWords` takes a `skipping` closure
  so a listed word costs no reading); delete anything they make unused (nothing)

## Unit U3: the sighting origin and collection (Story 1)

Expected files: `Kit/Vocabulary/VocabModels.swift` (origin), `Kit/Vocabulary/VocabularyStore.swift` (an id-guarded
collect), `Kit/WordOfTheHour/WordOfTheHourService.swift` (`collectDue` only), `Kit/Practice/PracticeSession.swift`,
`KitTests/WordOfTheHour/CollectionTests.swift`, `KitTests/Practice/` (a test file).

- [x] [Story 1] `CaptureOrigin.wordOfTheHour` (title, symbol); compile every switch over it; grep `.keyboard` for
  the others; a test that an unknown stored origin still reads as before
- [x] [Story 1] `CollectionTests` first, a seeded schedule, fake clock, in-memory store: every due entry becomes one
  entry with exactly one word-of-the-hour sighting (the sentence or the word as text) and none of the sentence's
  other words; a word already in the list gets a sighting added; a word of the hour met later in a capture gets
  that capture's sighting too (the edge case); a collected word the user deletes is not collected again; a
  repeated `collectDue` after a simulated crash (collected, not marked) adds nothing (same sighting id); future
  entries are not collected; nothing due reads one small file and writes none
- [x] [Story 1] Through the real entry point: starting a `PracticeSession` with a due entry in the schedule puts
  the word among the session's new words (practice's own rules) because `collectDue` ran first
- [x] [Story 1] `WordOfTheHourService.collectDue` and the id-guarded collect; the hook in `PracticeSession.start`

## Unit U4: the timeline, the next step and the year (Story 1)

Expected files: `Kit/WordOfTheHour/WordOfTheHourService.swift`, `SentenceSource.swift` (empty default),
`KitTests/WordOfTheHour/TimelineTests.swift`, `YearSimulationTests.swift`.

- [x] [Story 1] `TimelineTests` first, fake clock and in-memory store: `timeline()` returns an entry for now and
  each remaining waking hour of the day, and the first hour of the next day once today's are over; outside waking
  hours the last word stays (no entry added); with no entry a word is made for now even outside the hours;
  `next()` collects what is due, returns a different word at once, collects it, and the hours planned later
  keep their words; the language pair or the hours changed: the future entries are dropped and the next timeline
  plans for the new pair; nothing is planned by `collectDue` alone
- [x] [Story 1] `WordOfTheHourService.timeline`, `next`, `current`, `resetFuture`; `SentenceSource` (empty default). A timeline plans all
  its missing hours from the deck in one write (reworked by U4r)
- [ ] ~~`YearSimulationTests`~~ dropped by the owner 2026-11-02 (spec changed to monthly shuffled sets; see U4r)

## Unit U4r: the month's set, played as a shuffled deck (Story 1; owner 2026-11-02; reworks U2-U4 on the branch)

Expected files: the U2-U4 files above, `data-model.md` and `plan.md` (the schedule's set and deck, the setting),
`YearSimulationTests.swift` (deleted).

- [x] [Story 1] Tests first, fake clock: a set is made on the 1st (or the first timeline of a pair with none) with the
  words-per-month number, cut to the share of the month left when made mid-month; level order, none in the list;
  fewer words left → what is left; a changed setting applies from the next month
- [x] [Story 1] Deck: each hour and each `next` take the deck's next word; every word of the set comes once before
  any repeats, then the deck is shuffled again (the target, over one month); a repeat collects nothing new; a
  collected word the user deletes leaves the set; a pair change uses that pair's set
- [x] [Story 1] `WordOfTheHourSettings.wordsPerMonth`: 50 to 300 in steps of 50, default 150; its test
- [x] [Story 1] Test: making the month's set on a 5,000-word list takes < 50 ms (worst case) off the main actor
- [x] [Story 1] Rework `WordSchedule` (`shown` → the month's set and deck position), `WordPicker` (makes the set),
  `WordOfTheHourService`; delete `YearSimulationTests` and whatever the rework leaves unused (`pick(shown:)` single)

Measured (debug build, this machine): making a 300-word set on a 5,000-word list and `latencyNext...` (which makes it) hold the < 50 ms and < 1 s budgets (numbers in U4r's report).
Also from U3's review: `collectDue` marks only what the store saved; `PracticeSession` reports a failed collection
(`report`, the app sends it to telemetry) and carries on; the plan's Performance and UX line says the extension queries
the dictionary with SQLite and its memory is measured in U5.

## Unit U5: the widget extension (Story 1)

Expected files: `AlarmWidget/AlarmWidget.swift` (bundle), `WordWidget.swift`, `WordWidgetView.swift`,
`NextWordIntent.swift`, `AlarmWidget/LiteracyAlarmWidget.entitlements`, `project.yml`, `docs/testing.md`.
Compile with `xcodegen generate` and `xcodebuild` (the app target builds the extension); no test run of its own.

- [x] [Story 1] `project.yml`: `LiteracyAlarmWidget` depends on `LiteracyKit`, gets the App Group entitlement and
  its file; the Info plist keeps `widgetkit-extension`; the extension's display name reads "Literacy" widgets
- [x] [Story 1] `WordWidgetView` (compiled into the extension and, under `#if DEBUG`, the app: `sources` in
  `project.yml`): the lock-screen layout (word and reading, then meaning; at accessibility text sizes two lines,
  the word with its reading first), the home layout (word, reading, meaning, the sentence when there is one, the
  Next button); one accessibility label for the text, "Next word" on the button; `widgetURL` carrying the word
- [x] [Story 1] `WordWidget` provider: `getTimeline` calls `collectDue` then `service.timeline()` and returns
  `.after(last entry)`; its placeholder and snapshot use the schedule without planning; the family list is
  `accessoryRectangular` and `systemMedium`; no dictionary is opened outside the service's pick
- [x] [Story 1] `NextWordIntent` (runs in the extension, `openAppWhenRun` false): `service.next()`, then
  `WidgetCenter.shared.reloadAllTimelines()`; a bounded run (the pick's own bounds)
- [x] [Story 1] Build the app and the extension for the simulator and for `generic/platform=iOS`; record the
  extension's size change in the commit message; `docs/testing.md` is updated at U8

## Unit U6: the app's wiring (Story 1)

Expected files: `App/Setup/` (the waking-hours and words-per-month rows: `WordOfTheHourSections.swift`, placed in `SetupView.swift`),
`App/LiteracyApp.swift`, `App/ToLearn/ToLearnListView.swift`, `App/Resources/` plist (`CFBundleURLTypes`) via `project.yml`, `App/AppServices.swift`,
`Kit/WordOfTheHour/WordLink.swift`, `KitTests/WordOfTheHour/WordLinkTests.swift`.

- [x] [Story 1] `WordLinkTests` first (delivered by U5): a word's link round-trips (language, native, text with non-ASCII and
  reserved characters); a malformed or foreign link is nil; then `WordLink`
- [x] [Story 1] Settings: first and last hour rows (VoiceOver labels; the last cannot go before the first, shown
  by the picker's range, not an error); a change drops the future entries and calls `reloadAllTimelines()`; the
  language pair change does the same (where the pair is saved, one call: `LanguageSettings.onPairSaved`)
- [x] [Story 1] Settings: a words-per-month row (50 to 300 in steps of 50, default 150); a change applies from the
  next month, so it drops nothing (owner 2026-11-02)
- [x] [Story 1] The app becoming active runs `collectDue` once (off the main actor), and the To Learn list's load
  (`App/ToLearn/ToLearnListView.swift`, through `AppServices`) awaits it before it reads: the flow is U8's
- [x] [Story 1] `.onOpenURL`: parse with `WordLink`, `collectDue`, open `EntryDetailView` for the entry; a word not
  in the list (cannot normally happen) shows nothing and does not crash
- [x] [Story 1] Compile the App; the UI flows are U8
- [x] [Story 1] From U5's review: `NextWordIntent` and the provider report a failure to the group's telemetry
  (`WordWidgetServices.report`) as `PracticeSession` does; the home layout drops the reading line when it is empty

## Unit U7: the example sentence (Story 1; needs 011 U5b on main)

Expected files: `Kit/WordOfTheHour/SentenceSource.swift`, `Kit/WordOfTheHour/WordOfTheHourService.swift`,
`KitTests/WordOfTheHour/WordOfTheHourSentenceTests.swift`, `AlarmWidget/WordWidgetView.swift` (if it needs a layout
tweak).

- [x] [Story 1] Tests first: the entry's sentence is the best-scored bundled sentence holding the word as a word
  (not a substring), nil when the bank has none; the sighting's text is that sentence; a word with no sentence
  collects with the word as text; the bank is read once per pick, not per render
- [x] [Story 1] `SentenceSource` backed by the language's `exampleSentences(containing:limit:)`; the extension
  opens the bank read-only through `DictionaryFile` like the dictionary
- [x] [Story 1] The home layout shows the sentence; none when nil (the spec carries no reading for the sentence)

## Unit U8: simulator flows, docs, statuses (Story 1)

Expected files: `UITests/WordOfTheHourFlowsUITests.swift`, `App/Testing/` (the DEBUG seed and widget gallery),
`docs/testing.md`, `specs/017-daily-word/spec.md`.

- [x] [Story 1] `WordOfTheHourFlowsUITests` (own `executionTimeAllowance`, bounded waits), run once with
  `tools/test.sh sim "WordOfTheHourFlowsUITests"`: a seeded schedule with due entries shows those words in the
  list the first time it opens (collection before the list); the seeded word's link opens its detail with its
  example and a speak control; the waking-hours rows exist and the last cannot precede the first; the widget
  gallery (`-uitest-word-widget`) draws both families at default and at the largest text size, passing the
  accessibility audit, with the lock-screen layout at two lines at the largest size
- [x] [Story 1] `docs/testing.md`: the class's row, the gallery stand-in's row (what the simulator lacks: a placed
  widget; `-uitest-word-widget`); the phone-only checks under advisory (placement, 160 x 72 fit, the 5-minute and 1 s
  timings, extension memory)
- [x] [Story 1] `spec.md`: the story's status and **Open** line from the results (the phone checks stay open);
  `tools/spec_coverage.py 017` passes
