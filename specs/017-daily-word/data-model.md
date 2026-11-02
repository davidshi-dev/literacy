# Data Model 017: Word of the Hour

**No schema change.** `SchemaV5` stays as it is; there is no migration and no owner approval for a store change
is needed. The word-of-the-hour sighting is an ordinary `Occasion` whose origin string is new; the schedule is a
file beside the store, not a model in it.

## Sighting origin (Vocabulary/VocabModels.swift)

`CaptureOrigin` gains `wordOfTheHour` (stored raw value `"wordOfTheHour"`, title "Word of the Hour", SF Symbol
`sun.max`). `Occasion.originRaw` is already a `String`, and an unknown raw value reads as `.screenshot`, so an
older build opening the store shows such a sighting as Reading, and loses nothing. The sighting:

| Field | Value |
|---|---|
| `id` | the schedule entry's id (collected once, R4) |
| `text` | the example sentence, or the word itself when the bank has none |
| `reading` | the sentence's reading, or the word's |
| `translation` | nil |
| `cropJPEG` | nil |
| `capturedAt` | the entry's date |
| words linked | only the word of the hour, never the other words of the sentence |

Every switch over `CaptureOrigin` (the list row, the detail, filters, telemetry) gets the new case; the compiler
finds them, and a grep for `.keyboard` checks the rest.

## Schedule (`LiteracyKit/WordOfTheHour/WordSchedule.swift`)

One JSON file, `wordofthehour.json`, in the App Group container (`AppGroup.container`), read-modified-written under
`NSFileCoordinator`. Per pair key `"<learning>|<native>"` (as the store's two columns):

```
WordSchedule { pairs: [String: PairSchedule] }
PairSchedule {
  entries: [ScheduledWord]        // by date; the last with date <= now is the current word
  shown: [String]                 // every word ever scheduled for the pair, sorted; never shrinks except R5
}
ScheduledWord {
  id: UUID                        // also the sighting's id
  date: Date
  word: String
  reading: String                 // what the widget draws, so no dictionary read when drawing
  meaning: String
  sentence: String?               // nil until 011 U5b, or when the bank has none
  collected: Bool                 // set after the sighting is stored
}
```

Rules: a word appears in `shown` the moment it is planned; dropping future entries (settings or pair change) also
removes their words from `shown`; collected entries older than the current one are pruned. A missing or unreadable
file is an empty schedule (the next widget run plans from now); an unreadable file is replaced, never repaired.

## Settings (`WordOfTheHourSettings`, App Group defaults, like `PracticePreferences`)

| Key | Meaning | Default |
|---|---|---|
| `wordOfTheHour.firstHour` | first waking hour, 0-23 | 8 |
| `wordOfTheHour.lastHour` | last waking hour, at or after the first | 22 |

A word is planned for each whole hour from the first through the last, so the default is 15 words a day.
Changing either, or the language pair, drops the future entries (R5).

## Dictionary build (`cedict.sqlite`)

New table `word_order(rank INTEGER PRIMARY KEY, word TEXT NOT NULL)`, built by `tools/build_dict.py` (R3); the
build prints its row count and the file size. Nothing else in the dictionary changes. The binary is rebuilt, so
this unit runs in sequence with the other units that rebuild it (plan.md, Units).

## Not stored

The "which words are in the list" check and the level are never copied; the list is asked in batches and the level
is in `word_order`'s order. No widget state besides the schedule; no setting for whether a widget is placed.
