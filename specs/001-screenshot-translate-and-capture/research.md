# Research

Decisions still in force, and measurements. APIs were checked against the Xcode 27 SDK.

## R1. A sighting is a link to a shared Occasion

`Occasion` holds one passage (text, reading, translation, one crop, origin, date);
entry ↔ occasion is many-to-many and one link is one sighting. A line holds ~8 words, so a crop
per word stores the image ~8× (~70 MB/week vs ~9 MB shared; Story 2). "One sighting per passage"
(Story 2) is structural, and "this passage's sightings" is the natural key for corrections.

`sightingCount` is stored on the entry because a fetch cannot sort by a relationship's count.

## R2. Getting the screenshot in

An App Intent with an image `IntentFile` and `supportedModes = .foreground` runs in the app
process, so the image never touches disk (Story 11). Rejected: share extension (too many taps), URL
scheme (size limits), App Group file handoff (writes the screenshot). A multi-step Shortcut cannot
be installed programmatically, so setup gives instructions plus a link to Shortcuts.

**Unverified on device**: that *Take Screenshot* from the Action button captures the underlying
app and arrives in < 1 s.

## R3. Recognition, segmentation, dictionary, crops

- Vision `RecognizeTextRequest`, `.accurate`; a line with a learning-language character becomes a
  passage. `RecognizeDocumentsRequest` (paragraphs) is the fallback if the reference set shows line
  fragments translate poorly.
- `NLTokenizer` word unit, then re-split unknown multi-character tokens by longest dictionary match,
  else single characters.
- CC-CEDICT compiled by `tools/build_dict.py` into a committed SQLite file so builds never need the
  network. One form can have several readings; lookup returns all, the sheet shows the first.
- Crop: passage box + 12 px padding, ≤ 600 px, JPEG q 0.7 (~20–60 KB).
- Corrections: a merge is the user saying "this is a word", so a merged word with no dictionary
  entry (typically a name) is collected. Only automatic collection skips such words.
- Collection runs once, on the first recognition result, off the main actor except the single
  save (all-or-nothing). It continues if the view closes.

## R4. Translation latency (iPhone 15 Pro Max, debug build)

| Case | Time |
|---|---|
| New session, first call after launch | 1.27–1.41 s (model load) |
| Same session, 2nd call | 0.33–0.44 s |
| Low-latency strategy | 0.40–0.59 s (no gain) |
| 10 lines, one batch | 2.85–2.96 s (≈ 290 ms/line, serial) |
| 10 lines joined into one call | 2.36 s |
| 10 lines over 2 / 3 parallel sessions | 2.35 / 2.42 s |

Cost is proportional to text and the engine is serial, so batching, joining, parallelism and
strategy give ≤ 20%. Decision: warm the model at launch and stream translations line by line.
Measured on 12 lines, cold launch: first English 1.1–1.5 s, all lines 4.4–4.7 s. Story 1 is not met
for 12+ lines; the screen is usable from ~1.3 s.

### R4b. Translation time in real use (release build, 10 captures pulled from the phone)

| Passages | 4 | 20 | 29 | 42 | 46 | 62 | 64 |
|---|---|---|---|---|---|---|---|
| All translated (s) | 3.8 | 5.8 | 15.9 | 11.1–14.1 | 14.1–19.5 | 17.7–21.7 | 18.0–24.4 |

About 0.28–0.35 s per passage, serial, in a release build too. The 4-passage capture spent ~2 s on
model load; the others show none, so the launch warm-up (or the process staying alive) works when the
process is warm. Recognition ends at 0.4–1.1 s, so starting the engine in parallel (Story 1) can save
at most that. Reaching 3 s for all translations therefore needs ≥ 60% of a 20-passage screen
answered without the engine (Story 1); a screen of new multi-word passages needs ≥ 6 s.

### R4c. After Story 1 (release build on the phone)

| Capture | Passages | First translation | All translated |
|---|---|---|---|
| Cold, new screen | 30 | 1.76 s | 13.6 s |
| Same screen again | 29 | 1.23 s | 1.23 s (all from stored translations) |
| Other screen, same app | 43 | 1.10 s | 12.7 s (≈ 0.29 s per passage: almost nothing stored) |

The engine step ends 0.2–1.6 s after the screenshot (1.6 s cold). Translation starts only after the
re-read (0.5–0.7 s) ends, because the re-read can change a passage's text. No screen of ≤ 20
passages was tried, so Story 1's 8 s is unmeasured (20 new passages should take ~6 s).

## R5. Recognition sample (simulator)

On a zh.wikipedia screenshot every Chinese line was found with aligned boxes (4/4 on a labelled
sample). Stories 1, 3 need the owner's 20 labelled screenshots in
`Tests/.../Fixtures/reference/` (gitignored); `ReferenceSetTests` is skipped until then.

## To Learn list performance and UX

- Rows render an `EntryListItem` snapshot taken at fetch time: no reading is decoded and no model is read while drawing, so a deleted entry's row is safe and a familiarity change is patched in place (Stories 4, 7).
- The search text cannot be a SwiftData predicate, because `LearningLanguage.matches` needs the readings (pinyin, definitions). Profile (10,000 words, macOS, in memory): the old reload materialised all 10,000 rows (about 160 ms) and decoded their readings (about 55 ms) on every search; `propertiesToFetch` did not shorten the fetch (about 200 ms). The store worker now keeps each word's text and readings after its first search (readings never change once stored; `fetchIdentifiers` finds new and deleted words in under 1 ms), matches over those, and fetches only the matched words through the predicate, so a later search loads only its matches (`VocabularyScaleTests.latencySearchOf10000EntriesLoadsOnlyTheMatchedRows`). The first search after launch still loads every row once. Familiarity and a capture's word list are in the predicate.
- `ToLearnListView(services:captureWords:)` opens the list limited to a capture's new words. Wiring the summary chip to it needs the new words' texts, which `CollectionSummary` does not carry yet, so T024 stays open.
- Story 6: the detail runs its delete or report fix from `onDisappear`, after the screen has left, using values captured beforehand; no timer.

## R6. Simulator timings and UI-thread stalls (`CaptureScaleFlowsUITests`)

Measured on the simulator's debug build with the stand-in translator (30 ms per passage), nothing else running.
The numbers bound what the app adds; the phone's are advisory.

| What | Number | Target | Reading |
|---|---|---|---|
| First passages shown (14 passages) | under 1.5 s, and within 100 ms of recognition ending (asserted) | < 1.5 s; ≤ 100 ms after recognition | Met |
| Second capture's engine step | ≤ 100 ms (asserted; 0 ms seen) | ≤ 100 ms | Met |
| Cold capture, first translation | under 1.5 s (asserted) | < 1.5 s | Met |
| Cold capture, all 14 translated | under 8 s (asserted) | < 8 s | Met |
| Collection after the view appears (14 passages; 70 passages with 10,000 words stored) | under 2 s; under 1 s (asserted) | ≤ 2 s; ≤ 1 s | Met |
| View time with and without collection | within 100 ms (asserted) | ≤ 100 ms | Met |
| Repeat of a screen: passages asked of the engine | 0 of 14 (asserted) | 0 | Met |
| Repeat: all translated after the view | under 1 s (asserted); under 0.3 s in most runs, 360 ms in one under load | ≤ stand-in latency + 0.3 s | Partly met |
| Mostly-known screen: engine asked for | its 2 new passages, plus those the second read corrected | only what is new | Partly met |
| Longest main-thread stall, 70-passage capture, 10,000 words stored | Measured on the app launched without XCUITest (`tools/test.sh` stall check, docs/testing.md): 52-69 ms in five runs on an earlier tip, and 56-79 ms over 20 runs on 2026-11-08 on a quiet machine (the 63-125 ms readings before were taken while another stall run was loading it; the check now holds every simulator lease while it runs). A lighter first frame was tried and kept out: not loading the Translation modifier until Download is tapped read 57-72 ms against 59-74 for 5 baseline runs, and adding the toolbar's eye and Report buttons from the second frame read 51-59 ms, 5-10 ms below the 15-run baseline (56-79, median 62), not clear of the noise (debug build, simulator). Earlier, under XCUITest: 140–190 ms in three flow runs after the store work left the main thread (108–151 before; once under 100); a Time Profiler run shows no CPU burst over 41 ms in any 150 ms window. Re-measured 2026-11-08 on 690b000: the stall is presenting the screen (SwiftUI view-graph update, hosting-view layout, first render, and the main thread waiting on the dyld lock in system logging), not the picture: with the picture replaced by a grey view it is unchanged; launched without XCUITest it is about 90 ms in debug and 85-119 ms in release; under XCUITest, accessibility loading adds 60-200 ms | ≤ 100 ms, measured without XCUITest | **Met** on the simulator (checked by `tools/test.sh`); unmeasured on the phone |
| 10,000-word list, search | Measured on the app launched without XCUITest (stall check, 2026-11-08, three runs after a 70-passage capture on 10,000 words): no stall over 50 ms (none logged) and results 194-225 ms after the typing pause. Under XCUITest the same search read 670-980 ms (#83): the harness's accessibility snapshot of a 10,000-row list, so `CaptureScaleFlowsUITests/test04` no longer asserts it. Earlier flows: 430–620 ms stalls in three of four after the other scale flows (was 0.5–1.1 s with the match on the main thread) | ≤ 0.3 s after typing pauses; no stall over 100 ms | **Met** on the simulator (checked by `tools/test.sh` stall check); unmeasured on the phone |
| 10,000-word list, scrolling | no stall over 100 ms (asserted) | ≤ 100 ms | Met |
| Stored-translation lookup, 10,000 sightings in 10,000 words | under 50 ms (unit test); 61–62 ms in two full runs before the lookup stopped joining on entries | ≤ 50 ms | Met |

**Repeat captures.** The second read runs after the first render and replaces a passage's text when it reads
better, and what is stored is the corrected text. A repeat's first read gives the uncorrected text again, which
found nothing stored, so the engine was asked for 2–3 of 14 passages. The correction is now remembered
(`ReadCorrections`, a bounded map of first read → corrected text in a small file beside the store, so the store's
schema is untouched), and the stored-translation lookup tries the corrected text for a first read it knows.
The repeat asks the engine for nothing. A correction is deleted with the last word or sighting of its passage and
expires after 90 days (008-recognition-quality Story 4).

**Search.** The list used to fetch every entry on the main actor and match the query there, because the match
needs the decoded readings. The fetch, the match and each row's decoded reading now run on the store's background
actor (`VocabularyStore.listItems`) and only row values come back; a newer reload cancels one still running.

**What a stall reading includes.** XCUITest's own accessibility queries stall the app for 100–400 ms each and its
accessibility loading adds 60-200 ms to the presentation itself, so a flow cannot hold the capture to 100 ms (the owner
chose, 2026-11-08, to measure it without the harness). `test04` no longer asserts the capture's stall; `tools/test.sh`
launches the app with `simctl` and reads the stall meter's log line (docs/testing.md, "Stall check"). The meter
restarts when the capture opens (four seconds after launch under `-uitest-probes`) and logs that restart, so launch-time
stalls are not counted. A stall that spans several 10 ms meter ticks logs one line per tick (153, 142, 132 …): the
first is the longest. The search and scrolling stalls are still read by flows, where the queries come after the measured action.

**The store worker was on the main thread.** A Time Profiler run of a 70-passage capture (`xctrace record` attached to
the app on the simulator, the fixture opened by `LITERACY_DEBUG_CAPTURE`) showed `StoreWorker.collect` and its SQLite
fetches on the main thread. A `@ModelActor` runs each job on the thread that enqueued it, so every call made from the
main actor ran there. `VocabularyStore` now calls the worker through a detached task (`offMain`), and a unit test counts
jobs that ran on the main thread (`everyWorkerCallRunsOffTheMainThread`). Main-thread samples in the capture window
fell from 564 to 246. The re-read's corrections (`replaceText`, `removeOccasion`) also moved to the worker.

**Decoding.** A screenshot is decoded off the main actor and fully at that point (`CaptureRouter.present`,
`UprightImage`): the decode was 115 ms on the main thread. The boxes over the picture are drawn one frame after
the picture. That brought the first frame from about 330 ms to 116 ms.

**Fitting a translation to its box.** The translation is measured with UIKit's text metrics with a 4% width margin,
and every box has a line limit, so a line SwiftUI wraps beyond the measured ones ends in the system's tail ellipsis
instead of being clipped. Flows `test15b` (grow clear of the passage below, audit at the largest size, "Shortened") and
`test15c` (boxes end above the summary chip and don't change when it appears or hides) hold it. The capture card never
truncates, so it has no growing to do.
