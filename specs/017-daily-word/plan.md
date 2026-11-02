# Plan 017: Word of the Hour

## Approach

All decisions are in LiteracyKit; the widgets, the intent and the app's hooks are adapters (research R8).

- `tools/build_dict.py` writes `word_order` (research R3); `LearningLanguage.learnableWords(after:limit:)` reads it
  in rank order. `SimplifiedChinese` implements it over the dictionary; the default returns none.
- `WordOfTheHour/` in the kit: `WordSchedule` (the file, data-model.md), `WordOfTheHourSettings`, `WordPicker`
  (makes the month's set: the first words in rank order that are learnable and not in the list, in batches, off the
  main actor; the schedule holds the set and the shuffled deck it is played from),
  `WordOfTheHourService` (the one entry point: `timeline()`, `next()`, `current()` (the service's clock is now), `collectDue()`,
  `resetFuture()`), and `SentenceSource` (a protocol; the bank plugs in at U7).
- `CaptureOrigin.wordOfTheHour`; collection stores one sighting per due entry through the existing
  `VocabularyStore.collect`, the sighting's id being the entry's id.
- `collectDue` is called from `PracticeSession.start`, the To Learn list's load, the app becoming active, the
  widget's `getTimeline` and the next intent. One implementation, called from each.
- The word widgets join `LiteracyAlarmWidget` (research R2): `WordWidget` for `accessoryRectangular` and for
  `systemMedium` (one home-screen size: it has room for the sentence and the next button; a smaller size would
  drop the sentence the spec asks for), a provider that calls the service, `NextWordIntent`, `WordWidgetView`.
- App: waking-hours rows in the setup/settings screen, `reloadAllTimelines()` when they or the pair change,
  `collectDue` on becoming active, `.onOpenURL` opening `EntryDetailView` for the tapped word.

## Constitution Check

- **I On-device (5.3.0)**: the schedule, the sighting and the sentence stay on the device; nothing is sent, no new
  category leaves the phone. The word of the hour is the first way into the list that is not a capture: each shown
  word becomes a To Learn entry with exactly one word-of-the-hour sighting holding its example sentence (or the
  word), and no other word of that sentence is collected. Sightings carry no crop, no screen, no typed text. The
  schedule file holds only words the app chose. Pass; the 5.3.0 text already names this.
- **II Apple frameworks**: WidgetKit, App Intents, SwiftData, SQLite3, Foundation file coordination. No dependency.
  Pass.
- **III Shared core**: picker, schedule, collection and timeline are in LiteracyKit; the extension and the screens
  call `WordOfTheHourService`. The schedule and store are in the App Group. Pass.
- **IV Test-first, no phone**: kit tests for every rule with a fake clock and an in-memory store, including the
  month's set and its deck over a month of draws; simulator flows for collection before the list, the deep link, the settings rows and the widget
  views at both text sizes through a DEBUG stand-in (R8, a row in `docs/testing.md`). Not checked without the
  phone, advisory only: a real widget placed, the 160 x 72 fit, the 5-minute and 1 s timings, the extension's
  memory. Pass.
- **V YAGNI**: one home size, no widget configuration, no per-widget language, no history screen, no streak; the
  sentence rule is practice's. The schedule file replaces a store model on purpose (no migration). Pass.
- **VI Fewest taps**: seeing the word 0 taps; the next word 1 tap (the button; it cannot be fewer, and a lock-screen
  button would need an unlock first, so it is not offered there); opening the word in the app 1
  tap on the widget; waking hours 2 taps from settings to the picker (one row per bound, no confirmation).
  Nothing can be removed. Pass.
- **Performance and UX**: choosing a word < 50 ms (a unit test on 5,000 words, no job on the main actor, bounded
  batches); the extension never loads the dictionary: it queries it with SQLite (indexed queries on `word_order` and `entries`, read
  only) and its memory is measured in U5; `collectDue` is one small file read when nothing is due, so the
  list and practice pay nothing in the common case; the widget shows what is in the schedule before any work.
  Latency numbers on the phone are unmeasured. Widget text: VoiceOver reads word, reading, meaning and
  sentence as one label; the next button is labelled "Next word".
- **Licence**: no new dataset. The sentences are 011's Tatoeba bank (its LICENSES entry and About text).

## Layout

- `tools/build_dict.py`, its tools test, `Packages/LiteracyKit/Sources/LiteracyDictionary/Resources/cedict.sqlite`.
- Kit (`Packages/LiteracyKit/Sources/LiteracyKit`): `Languages/LearningLanguage.swift`, `SimplifiedChinese.swift`,
  `Dictionary/CEDICTDictionary.swift`, `Vocabulary/VocabModels.swift` (origin), `WordOfTheHour/` (new),
  `Practice/PracticeSession.swift`, `Vocabulary/VocabularyStore.swift` (a batched "which exist" read if the
  existing `sightingCounts` does not fit; one id-guarded collect).
- Extension: `AlarmWidget/` (`WordWidget.swift`, `WordWidgetView.swift`, `NextWordIntent.swift`, the bundle,
  `LiteracyAlarmWidget.entitlements`), `project.yml`.
- App: `App/Setup/` (waking hours rows), `App/LiteracyApp.swift` (active, `onOpenURL`), `App/ToLearn/` (the list
  load's `collectDue`), `App/Testing/` (DEBUG widget gallery and seed).
- Tests: `KitTests/WordOfTheHour/`, `KitTests/CEDICTDictionaryTests.swift`, `UITests/WordOfTheHourFlowsUITests.swift`.
- Docs: `docs/testing.md`, `specs/017-daily-word/spec.md` (statuses).

## Units

Each is one worker run (about 30 minutes), in this order (details in `tasks.md`):
U1 `word_order` in the build and the kit accessor; U2 schedule, settings and picker; U3 the sighting origin and
collection; U4 the timeline and next; U4r the month's set played as a shuffled deck; U5 the widget extension; U6 the app's wiring (settings,
active, list, link); U7 the sentence; U8 flows, docs and statuses.

- **Starts from main with** 024 (levels in the build) merged, and 011's U4a and U5a merged: U1, 011 U4a and 011 U5a
  each rebuild `cedict.sqlite`, a binary, so they run one after another and never in parallel.
- U7 needs 011 U5b (the sentence lookup) on main; U1 to U6 and U8's flows do not.
- U5 changes `project.yml`, the extension's entitlements and plist: the base simulator is rebuilt once (about 70 s)
  by the first simulator run after it.
