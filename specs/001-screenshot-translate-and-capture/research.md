# Research

Decisions still in force, and measurements. APIs were checked against the Xcode 27 SDK.

## R1. A sighting is a link to a shared Occasion

`Occasion` holds one passage (text, reading, translation, one crop, origin, date);
entry ↔ occasion is many-to-many and one link is one sighting. A line holds ~8 words, so a crop
per word stores the image ~8× (~70 MB/week vs ~9 MB shared; SC-013). "One sighting per passage"
(FR-024) is structural, and "this passage's sightings" is the natural key for corrections.

`sightingCount` is stored on the entry because a fetch cannot sort by a relationship's count.

## R2. Getting the screenshot in

An App Intent with an image `IntentFile` and `supportedModes = .foreground` runs in the app
process, so the image never touches disk (FR-006). Rejected: share extension (too many taps), URL
scheme (size limits), App Group file handoff (writes the screenshot). A multi-step Shortcut cannot
be installed programmatically, so setup gives instructions plus a link to Shortcuts.

**Unverified on device**: that *Take Screenshot* from the Action button captures the underlying
app and arrives in < 1 s (D2).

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
Measured on 12 lines, cold launch: first English 1.1–1.5 s, all lines 4.4–4.7 s. SC-001 is not met
for 12+ lines; the screen is usable from ~1.3 s.

### R4b. Translation time in real use (release build, 10 captures pulled from the phone)

| Passages | 4 | 20 | 29 | 42 | 46 | 62 | 64 |
|---|---|---|---|---|---|---|---|
| All translated (s) | 3.8 | 5.8 | 15.9 | 11.1–14.1 | 14.1–19.5 | 17.7–21.7 | 18.0–24.4 |

About 0.28–0.35 s per passage, serial, in a release build too. The 4-passage capture spent ~2 s on
model load; the others show none, so the launch warm-up (or the process staying alive) works when the
process is warm. Recognition ends at 0.4–1.1 s, so starting the engine in parallel (FR-043) can save
at most that. Reaching 3 s for all translations therefore needs ≥ 60% of a 20-passage screen
answered without the engine (FR-041, FR-042); a screen of new multi-word passages needs ≥ 6 s.

### R4c. After FR-041–FR-044 (release build on the phone)

| Capture | Passages | First translation | All translated |
|---|---|---|---|
| Cold, new screen | 30 | 1.76 s | 13.6 s |
| Same screen again | 29 | 1.23 s | 1.23 s (all from stored translations) |
| Other screen, same app | 43 | 1.10 s | 12.7 s (≈ 0.29 s per passage: almost nothing stored) |

The engine step ends 0.2–1.6 s after the screenshot (1.6 s cold). Translation starts only after the
re-read (0.5–0.7 s) ends, because the re-read can change a passage's text. No screen of ≤ 20
passages was tried, so SC-014's 8 s is unmeasured (20 new passages should take ~6 s).

## R5. Recognition sample (simulator)

On a zh.wikipedia screenshot every Chinese line was found with aligned boxes (4/4 on a labelled
sample). SC-002/SC-004 need the owner's 20 labelled screenshots in
`Tests/.../Fixtures/reference/` (gitignored); `ReferenceSetTests` is skipped until then.

## To Learn list performance and UX (T024–T027)

- Rows render an `EntryListItem` snapshot taken at fetch time: no reading is decoded and no model is read while drawing, so a deleted entry's row is safe and a familiarity change is patched in place (FR-064, FR-061).
- The search text is still matched after the fetch, because `LearningLanguage.matches` needs the decoded readings (pinyin, definitions) and cannot be a SwiftData predicate. Familiarity and a capture's word list are in the predicate. SC-020 (10,000 entries) is unmeasured until D15.
- `ToLearnListView(services:captureWords:)` opens the list limited to a capture's new words. Wiring the summary chip to it needs the new words' texts, which `CollectionSummary` does not carry yet, so T024 stays open.
- FR-065: the detail runs its delete or report fix from `onDisappear`, after the screen has left, using values captured beforehand; no timer.
