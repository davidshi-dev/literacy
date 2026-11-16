# Research 017: Word of the Hour

WidgetKit facts checked against Apple's documentation (2026-10-31); a worker needs them, not to re-check them.
Sizes and the extension memory figure are the only numbers not from Apple (R2 notes which).

### R1 What WidgetKit lets us do

- **Lock-screen size**: `accessoryRectangular` holds about 160 x 72 pt: three lines at the default text size.
  The lock-screen layout is the word at the full height on the left with the reading and meaning in small text beside it, the same at every text size.
- **Buttons on the lock screen** act only after the phone is unlocked, so the next control is on the home-screen
  widget only (owner decision).
- **An interactive widget button runs its App Intent's `perform()` in the widget extension**; WidgetKit reloads the
  timeline when it returns. App Intents run this way are not counted against the 40-70 reloads a day a widget gets.
  `WidgetCenter.shared.reloadAllTimelines()` refreshes the other widget at once.
- **Nothing runs when a timeline entry becomes current.** The entry's view is drawn from the data in it; no code of
  ours executes at the hour. So collection cannot happen "at the hour" (R4).
- **A timeline of the day's waking hours fits the budget**: entries dated on each hour, policy `.after(last entry)`.
  One reload a day plus the app's reloads stays far below the budget.
- **Nothing is scheduled with no widget placed**: WidgetKit calls `getTimeline` only for a placed widget
  (`WidgetCenter.getCurrentConfigurations` lists them). The plan relies on that and never plans words from the
  app (R4), so "while a widget is placed" holds without asking WidgetKit.

### R2 Where the widgets live: the existing extension

- **Decision**: add the two word widgets to the existing `LiteracyAlarmWidget` extension (`AlarmWidget/`), whose
  `WidgetBundle` today holds one Live Activity. No new extension.
- **Why**: the dictionary (23.6 MB `cedict.sqlite`) is bundled once, in the keyboard extension, and
  `DictionaryFile.url(inPlugIns:)` finds it from any other extension through the app's `PlugIns` folder, so no
  choice here adds a copy of it. A new extension would add a second binary linking `LiteracyKit`, another plist and
  entitlement file, and its own base-simulator fingerprint; joining adds one dependency to an extension that exists.
  The Live Activity and the word widgets share no data, so they stay in separate source files of the one target.
- **What the extension gains**: an App Group entitlement (it has none today: the schedule file, the To Learn store
  and the language settings are all in the group), a dependency on `LiteracyKit`, and a URL scheme handled by the app.
- **Memory**: a widget extension is killed near 30 MB (a community figure, not Apple's). So it never loads the
  dictionary: SQLite opens it read-only and reads pages (R3). It does open the To Learn store (SwiftData, as the
  keyboard does), only for "which of these words are already in the list", a batched query on the text column.
  The schedule file is small JSON (data-model.md). Measure the extension's footprint once on the phone: advisory.
- **Rejected**: a new extension (above); loading the word list into memory (the dictionary's size).

### R3 Choosing a word without loading the dictionary

- The spec's order is level ascending (none after the highest), then most common first. Today
  `commonWords(limit:excluding:)` sorts the whole `entries` table with `GROUP BY` and `MAX(frequency)`: a scan of
  every row for each pick, which is neither under 50 ms on a phone nor friendly to a widget's memory.
- **Decision**: the dictionary build writes the order once, as `word_order(rank INTEGER PRIMARY KEY, word TEXT)`:
  every word with a level or a frequency, one row each, ordered level ascending (a word with no level after level 7),
  frequency descending, then `entries.id`. A pick reads `rank` ascending in small batches and takes the first word
  that is not excluded and is learnable (the language's rule): no sort, no `GROUP BY`, and only the pages it reads.
- **Cost** (measured): 87,183 rows of short text, +1.35 MiB in `cedict.sqlite` (the build prints its size, as
  `sentences.sqlite` does). A list of 5,000 words means making the set skips about 5,000 rows (the list, plus
  the words the user deleted): a few light queries, the basis of the 50 ms target (a 300-word set, tested). No
  cursor is kept: a word the user deletes from the list becomes eligible again, and a cursor would hide it.
- **Excluded words**: the To Learn words of the pair (one batched store query per batch of candidates, off the main
  actor) and the words the user deleted after they were collected (the schedule's `deleted` set). A word of an
  earlier month's set that was never collected is not excluded: it may come into a later set, as the order gives it.
- **Rejected**: `ORDER BY` on a partial index (the `GROUP BY` over a word's several rows still needs a sort); a
  second copy of the word list in the schedule file; `commonWords` itself (it keeps working for its own callers).

### R4 When a shown word is collected

- WidgetKit runs no code at the hour (R1), so the schedule is the record of what was shown: `(date, word, collected)`,
  persisted in the App Group, beside the month's `set`, the `deck` still to play and `listed` (the set's words
  already in the list). Every entry with `date <= now` and not `collected` is **due**. Due entries are
  collected, each with one sighting, and marked collected, by whichever of these runs first: the app becoming active
  (before the list or practice reads), the widget's `getTimeline`, the next control's `perform()`.
- **Always before the list or practice opens**: `collectDue` runs inside the list's load and `PracticeSession.start`
  (kit calls, so a session started by an alarm or a screen test goes through it too), not only on scene-active.
- **A deleted word stays deleted**: the marker is on the schedule entry, not derived from the list, so a collected
  word the user deletes is not collected again. The next planning notices (a `listed` word no longer in the list), takes it out of the set and
  the deck and adds it to `deleted`, which the sets of later months skip. `deleted` is kept for good and grows only
  by the user's own deletions.
- **Repeats collect nothing**: the deck shows a word several times a month. A word in `listed`, or planned and not yet
  collected, is entered as collected, so only its first showing adds a sighting.
- **Collected once**: the sighting's id is the schedule entry's id. A crash between "collect" and "mark" re-runs the
  collection with the same id, which adds nothing (a test). The schedule file is read-modified-written under
  `NSFileCoordinator`, because the app and the extension can run at the same moment.
- **Planning is the widget's only**: the app never picks words; `getTimeline` and the next control do. With no
  widget placed neither runs, so nothing is planned and nothing new is collected. Entries already shown still are.
  The app's part is to collect, and to call `reloadAllTimelines()` when the settings or the language pair change.
- **Hours the widget did not show**: a due entry is collected even if nobody looked at that hour (the phone was
  asleep, the widget was off the visible page). The owner chose this: shown means scheduled to show.

### R5 Schedule semantics

- The schedule per pair is a log of entries by date. The current word is the last entry with `date <= now`.
  `getTimeline` makes sure there is an entry for every waking hour from now to the end of today's waking hours (and
  the first hour of the next day when today's are over), picks words for the missing ones, and returns one
  timeline entry per hour plus one for now.
- **Next**: collect what is due, draw the deck's next word (never the one just shown), append an entry dated now, collect
  it, reload both widgets. The hours already planned later keep their words.
  "The hour's schedule carries on from it": the next hour brings its own planned word.
- **Settings change** (waking hours) or **language pair change**: entries dated after now are dropped, and their words
  go back to the front of the deck (they were never shown); the next `getTimeline` plans again. Entries at or before now stay.
- **First run**: with no entry for the pair, one is made for now, even outside waking hours, so the widget is never
  empty. Outside waking hours the last word stays (no entry is added).
- **Pruning**: collected entries older than the current one are deleted. The set (at most 300 words) is replaced each
  month; `deleted` is the only list kept for good.
- **The month's set**: made by the first planning of a calendar month (or of a pair), from `WordOfTheHourService.unlisted`; the deck is
  the set shuffled, drawn from the front; when empty it is shuffled again, so every word comes once before any repeats.

### R6 The word's data on the widget

- A schedule entry holds what the widget draws (word, reading, main meaning, sentence), so rendering and the next
  control need no dictionary read after the pick. The meaning is the first definition of the word's first reading,
  as the list shows it (`readings(for:)`). The sentence is the best-scored bundled sentence holding the word as a
  word (`exampleSentences(containing:limit:)`, 011 U5b; the bank is `sentences.sqlite`, 011 U5a), or none.
- **Until 011 U5b is on main** the sentence source is a protocol with an empty default, so units U1 to U6 do not wait
  for it; U7 plugs the bank in.

### R7 Opening a word from the widget

- `widgetURL` on the lock-screen widget and on the word area of the home widget (the next button stays a button):
  `literacy://word?language=zh-Hans&native=en&text=...`. The app handles it with `.onOpenURL`, runs `collectDue`
  (the word is now in the list), and opens the existing `EntryDetailView`. One tap from the widget.
- The detail already shows readings, definitions, sightings (the example) and a speak control; the character
  breakdown joins it when 022 lands, with no work here.
- A URL scheme needs `CFBundleURLTypes` in the app's plist (`project.yml`).

### R8 What a test can reach

- Everything with a decision is in LiteracyKit: the picker, the schedule, collection, the timeline's entries and the
  next step, driven by a fake clock (`WallClock`) and in-memory store. `getTimeline`, the intent and the views are
  adapters that call them.
- The simulator cannot place a real widget. Stand-in: a DEBUG launch argument that opens a screen drawing the same
  `WordWidgetView` (shared source, compiled into the app in DEBUG) for each family at default and largest text
  size, from a seeded schedule; the flows run the accessibility audit on it. The real placement, the 160 x 72
  fit, the 5-minute and 1 s timings and the extension's memory are phone-only: advisory.
