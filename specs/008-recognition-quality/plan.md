# Plan 008: Recognition Quality

## Approach

**Picture filter.** Filter after recognition, since Vision can't be trained. Vision's confidence is
only ever 0.3 / 0.5 / 1.0 (research R1), so an isolation rule does most of the work: a
single-character passage, or a 2-character passage ≥ 2.5× the screen's median line height, with no
similar-sized neighbour and confidence below 1.0, is a picture whatever its position (R2, R13). Rejected passages travel with kept ones, are never
translated or collected, show as tappable outlines in the overlay and are counted on the card.
Per-passage numbers go into telemetry so thresholds are tuned on the reference set and backtest.

**Word reports and backtest.** A word report (a new report kind, JSON, no migration) is filed from
the word sheet or a To Learn sighting. One kit type applies the To Learn fix (remove the sighting,
replace the passage text, or reuse merge/split) and saves the report with the capture's original
screen or the sighting's crop (R6, R9). On the Mac, a backtest in the test target replays every
pulled word report per its kind (R7) and compares with the last run's results to flag regressions
(R8).

**Re-read.** The pipeline yields the recognized passages first and starts translation. Beside it,
the recognizer reads each kept, not fully confident passage with learning-language text again from a 12 px-padded crop of its box, in a task group of at most 4, and
a pure rule accepts or keeps the first text (R10). An accepted change reaches the session as a later
update: the passage's translation is cleared and redone, and once collection has finished the
session calls `VocabularyStore.replaceText` (as a word report does) unless the owner has touched
the passage. The pipeline records the re-read as its own telemetry step. The backtest calls the same
methods, so a replay matches a capture.

**Paragraphs.** After the picture filter, a pure `ParagraphJoiner` joins the kept lines of one
paragraph into one passage inside `VisionTextRecognizer.passages`, so everything downstream (first
render, translation, collection, card, overlay, re-read, backtest) sees paragraphs and nothing else
changes. A line's follower is the nearest kept line below it that passes the Story 5 test (similar
height, same left or right edge, small gap), found among all kept lines rather than the next in
screen order, so side-by-side columns never interleave; lines chain into groups (R11). The joined
passage has the lines' text in reading order joined by the language's line separator (Story 5), the
union box, the lowest confidence (so the re-read still checks it) and the tallest line's relative
height. The re-read already reads a crop's lines in reading order; it uses the same separator.

**Sightings per sentence (Story 5).** `Collector` splits a joined passage with the language's
`sentences(in:)` (default: the system sentence tokenizer for the language's locale) and makes one
`NewOccasion` per sentence, each with its own id, words and reading and one shared crop of the
paragraph's box (encoded once). `CaptureSession` keeps the passage → occasion ids map. A one-sentence
passage behaves as today. For a longer one, after the paragraph's translation is shown the session
translates the sentences that have no stored translation, at most 4 at a time, and saves each with
`setTranslations`; nothing waits for them. A re-read that changes a multi-sentence passage removes its
sightings of changed sentences and collects the new ones, keeping unchanged sentences (compared by text)
with their words and translations (Story 4); a one-sentence passage keeps `replaceText`. Before translating
a paragraph, the pipeline looks up its sentences in the stored translations (one query per capture, with
the existing lookup of stored translations): all found → their join is the translation, no call; some found → those
are not translated again.

## Picking several words (Story 2, #80; Story 3 case)

**Report model.** `WordReport.word: String` becomes `words: [String]`: the picked words in passage order, never empty. The
opening word is the first one picked. The Codable keeps old reports readable: a report with a `word` and no `words`
decodes as `words = [word]` (the server stores, and the Mac inbox holds, reports in the old shape). New reports encode
`words` only. `WordReporter.check` throws `Error.noWordPicked` for an empty list; `describe` joins the words ("Not text: 日, 本").
`WordReporter.file` already removes, replaces or corrects a whole sighting, so a not-text report takes every word the
sighting produced whichever words were picked; nothing else in the fix changes. `WordReport.Source` gains `practice`
(crop only, like `toLearn`; the report's `screen` reads "Practice"). No schema change: reports are JSON files, the store is untouched.

**Report sheet.** `WordReportDraft` swaps `word` for `words` (every word of the sentence, in order) and `opening`.
`WordReportView` shows the image (the existing preview and attach toggle, now shown first), the sentence's words as
toggle chips below it (the opening one on; VoiceOver "picked"/"not picked"; wrapping at the largest text size), then the
kind picker as today. Save is disabled with the reason "Pick at least one word" when none is picked. Taps to report a
not-text word stay at Report then Save. The picked words go into `WordReport.words`.

**Entry points** (all build a `WordReportDraft`; none runs the fix itself):
- Capture word sheet: `WordSheetModel.reportDraft(for:)` passes the sentence's tokens as `words`.
- To Learn: `EntryDetailView.draft(for:)` passes the sighting's words in passage order. That ordering is moved into the
  kit (`Occasion` extension used by both this and the practice lookup) so there is one copy.
- Practice card and hint (new): `PracticePassage` and the hint's sentence carry `sightingID` (added by 001 Story 12, #78).
  `VocabularyStore.reportSighting(id)` (new, off the main actor through `offMain`, one fetch) returns the sighting's text,
  words in passage order, crop and origin. `PracticeSession.reportDraftSource(for:)` wraps it so the view only forwards.
  A bundled library sentence (no `sightingID`) shows no Report, like Delete; a keyboard sighting offers meaning only.
  After a not-text, misread or split fix the session swaps the card's sentence as it does after a delete (#78's rotation).

**Spec 001 Story 12 (#78).** It adds Delete controls to `EntryDetailView`, `WordSheetView`, `PracticeSessionView` and the
`sightingID` fields. This work edits the same four files, so it starts from a `main` that contains #78's merge, never
parallel to it, and puts the Report control beside Delete using the same shared confirm/alert wiring. Order inside the
phase: report model first, practice entry last.

**Consumers of the report format** (grepped, `word:`/`.word`/`"word"`):
- App: `App/WordSheet/WordReportView.swift`, `WordSheetModel.swift`, `WordSheetView.swift`; `App/ToLearn/EntryDetailView.swift`;
  `App/Practice/PracticeSessionView.swift`; `App/Feedback/ReportsListView.swift` (shows `description` and `note` only; no change).
- Kit: `Feedback/WordReport.swift`, `WordReporter.swift`; `FeedbackStore.swift` (reads `word.note` only; no change).
- Kit tests: `WordReporterTests`, `FeedbackStoreTests` (lines 56, 196), `BacktestTests` (line 21), `Support/Backtest.swift`.
- Server (`server/`): `src/issue.ts` (`StoredReport.word.word`, `issueTitle`, `issueBody`), `src/reportLimits.ts` (`word.word`),
  tests `issue.test.ts`, `reportLimits.test.ts`, `owner.test.ts` (fixture and line 69). `owner.ts` and `retention.ts` read only `kind`;
  `reports.ts`, `cron.test.ts`, `scan.test.ts` only the kind: no change.
- `tools/pull_feedback.sh` reads only report ids: no change. Docs: 008 `data-model.md` (field table), 006 `data-model.md`.
- Server issue filing reads `words` (title "Word: 日, 本 (not text)", a "Words:" line) and falls back to `word`. `reportLimits.ts`
  checks `word.words` with the split-list rule (count and total characters, each word within `LIMITS.word`) and still accepts `word`.

**Backtest.** `Backtest.Case` is still one report. The expected and actual text name every picked word; pass/fail stays
decided on the passage (a not-text report passes when no kept passage has its text; a split when the corrected split
is produced), which covers each picked word. Old-shape reports in `backlog/inbox/` decode through the compatibility
decode, so their cases are unchanged.

**Constitution Check (this change).** I: no new data leaves the phone; the report carries the picked words, which are
words of the passage text it already carried, and the same image. III: the fix, the lookup and the draft ordering are
in LiteracyKit; the sheet and views only forward taps. IV: kit and server tests precede each screen; simulator flows below.
V: one report type, one sheet for all three entry points, no new setting. VI: Report then Save is still two taps from
the word; chips add none. Performance: the practice lookup is one off-main fetch; the sheet is built from the sentence
already in memory.

**Simulator flows.** `CaptureReportFlowsUITests` (To Learn: `test13` stays as is; a new two-word report on the
`-uitest-seed-sentence YES` sighting: Save disabled with none picked, both words gone with the sighting, the Reports row lists both; a new capture word-sheet
test: opening word picked, a second picked, reading/meaning filed, To Learn unchanged),
`PracticeSentenceFlowsUITests` (a card's Report opens with its word picked; a library sentence shows none). Largest-text audit of the sheet
with many chips. No new stand-in; `-uitest-seed-sentence` is reused (it does not change `App/Testing/`).

## Kit responsibilities

- `PictureFilter` (pure): sets each passage's relative height and rejection from the passage and
  every line box on the screen; tested without Vision.
- `Passage` gains confidence, relative height and an optional rejection; `LearningLanguage` gains
  its minimum recognition confidence.
- `ParagraphJoiner` (pure, new): groups kept passages into paragraphs and joins them (Story 5);
  tested without Vision.
- `LearningLanguage` gains `sentences(in:)` and `lineSeparator` (default one space; empty for Simplified Chinese); the separator is used by
  the joiner and `PassageReread.reading`, the sentence split by `Collector`.
- `VisionTextRecognizer` returns kept (joined) and rejected passages in screen order, and re-reads.
- `CapturePipeline` translates kept passages only, runs the re-read step, and reports "no learnable
  text" only when there are no passages at all.
- `CaptureSession` collects kept passages only, accepts a tapped rejected passage (translate,
  collect, mark accepted) and exposes how many are hidden for the card.
- `PassageReread` (pure): the Story 4 rule and the concurrent apply.
- `PassageRecord` in the telemetry event holds the Story 1 numbers, never text.
- `WordReport` (`words`, picked), the report kind "word" and `WordReporter` (applies the fix, then saves the report);
  `VocabularyStore` gains remove-sighting and replace-text.
- Backtest (test target, Mac only): reads pulled reports, replays each, writes a results file.

## Constitution Check

| Principle | Status |
|---|---|
| I On-device & private | ✅ Capture processing on-device (re-read crops live only in memory); telemetry is numbers only. Sent, via report delivery only (spec Story 2): word, passage text and split, correction, note, filter numbers, language pair, and the capture's screen or the sighting's crop. Pulled reports stay in gitignored `backlog/inbox/` (R8). |
| II Apple frameworks first | ✅ Vision only. Custom classifier rejected (R4). |
| III LiteracyKit | ✅ Filter, pipeline, session, telemetry, reporter and store changes in the kit; `App/` only draws outlines and forms and forwards taps. |
| IV Test-first | ✅ Filter, pipeline, session, reporter and re-read rule test-first; Sim and Mac checks in `quickstart.md`. |
| V Simplicity | ✅ One filter type, one session method, one reporter; the backtest lives in the test target. One joiner, no new passage type or setting. |
| VI Fewest Taps | ✅ A paragraph is one tap target and one word sheet entry instead of several. |

## Layout

```text
Packages/LiteracyKit/Sources/LiteracyKit/
  Recognition/   Passage, PictureFilter (new), PassageReread (new), ParagraphJoiner (new), VisionTextRecognizer, CapturePipeline
  Languages/     LearningLanguage (lineSeparator), SimplifiedChinese
  Capture/       CaptureSession
  Telemetry/     TelemetryEvent (PassageRecord, reread step), CaptureTelemetry
  Feedback/      FeedbackStore (kind word), WordReport (new), WordReporter (new)
  Vocabulary/    VocabularyStore
  Imaging/       Crop (shared padded region)
Packages/LiteracyKit/Tests/LiteracyKitTests/
  PictureFilterTests, ParagraphJoinerTests (new), PassageRereadTests, WordReporterTests, BacktestTests (new); Support/Backtest.swift
  ReferenceSetTests (+ `pictures`), and the recognizer, pipeline, session, telemetry, store tests
App/
  Overlay/TranslatedScreenView         outlines, tap to accept, debug label
  Capture/TranslateScreenshotCardIntent  kept rows and "N hidden" line
  WordSheet/WordReportView (new), WordSheetView; ToLearn/EntryDetailView   Report word entry points
  Feedback/ReportButton, ReportsListView
```

## Open items

- The R11 join thresholds are starting values; the paragraph check and the reference set tune them (Story 5). Tightly
  stacked separate items may join.
- A paragraph's re-read crop is larger, so its Vision request may take longer than a line's; the cap of
  4 and Story 4 still apply and the re-read check is re-run with paragraphs.
- A paragraph partly found in the store is still translated as a whole when any sentence is missing,
  so the stored ones are only skipped in the background sentence pass; measure in the sentence-occasion check.
- The overlay and card must lay a translation out in a box much taller than a line; checked in the paragraph check.
- `ReferenceSetTests` and the backtest compare by "contains" text; check that joined passages keep
  Story 1 and the cases passing.

- Story 1 can't be measured until the owner adds reference screenshots (R3).
- Story 4 needs misread cases that have a full screen; only word reports filed from a capture
  qualify, so the backtest may show 0 gained until more arrive.
- Starting thresholds come from one synthetic screen; tuning on the reference set is expected to change them.
