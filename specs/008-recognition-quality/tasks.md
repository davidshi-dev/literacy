# Tasks 008: Recognition Quality

Only open tasks remain; everything else is built and tested (`swift test`).

- [ ] **Owner**: add ordinary system screenshots (home screen with Taobao/Translate/Facebook
  icons; 5+ Chinese app screens) and `expected.json` to the gitignored
  `Tests/LiteracyKitTests/Fixtures/reference/` (research R3). Never commit them. Run `swift test`;
  record the Story 1 results in `research.md`.
- [ ] Write and run Story 1's Sim checks (see "Checks still to automate" below). Never mark one
  passed without running it.
- [ ] After a few days, pull telemetry, set `minimumRecognitionConfidence` and the Story 1
  numbers from the data, re-run the picture-filter check, and record the final thresholds in `research.md` (spec
  first if a requirement changes, then code). Update issue davidshi96/literacy#2.
- [ ] Write and run Story 2's and Story 3's Sim checks (see "Checks still to automate" below).
- [ ] Write and run the re-read Sim checks (see "Checks still to automate" below). Tune the re-read margin from the checks and
  record it in `research.md`.

**Re-read as a check after the first render** (Story 4). Tests first, with the fakes in `Tests/LiteracyKitTests`.

- [x] [P] Tests in `CapturePipelineTests` (001-screenshot-translate-and-capture Story 1): the first `.ready` is yielded before the re-read and before availability and stored lookups; translation starts before the re-read ends; a changed passage arrives as a later update with its old translation cleared and translated again; closing the stream cancels the re-read (Story 4).
- [x] [P] Tests in `PassageRereadTests`: at most 4 reads run at once; a passage with no learning-language text (English-only) is not attempted and a mixed one is (Story 4); the Story 4 guards are unchanged.
- [x] [P] Test `Crop.padding` is 12 (Story 4); fix the tests and fixtures that assume 24, and check the stored crop size tests.
- [x] [P] Tests in `CaptureSessionTests` (Story 4): a re-read change is applied with `VocabularyStore.replaceText` (words, reading, translation) only after collection has finished; a passage tapped, in an open word sheet, merged, split, corrected or reported is changed too and an open word sheet updates; a change to a text already stored removes the sighting.
- [x] Implement the re-read: `CapturePipeline.updates` yields recognized passages, then runs the re-read task group capped at 4 beside translation; `Crop.padding` = 12; `CaptureSession` applies changes.
- [ ] Record the re-read's time and changed count as 007-telemetry-logging Story 3 describe; update research R10 with the decision and with the numbers from the re-read check.
- [ ] Write and run Story 4's Sim and Mac checks (see "Checks still to automate" below); if Story 4 fails, tighten the gate before touching the target.

**Paragraphs** (Story 5; plan "Paragraphs", research R11). Work in the worktree `.worktrees/008-paragraph-join`; tests first, with the fakes in `Tests/LiteracyKitTests`.

- [x] [P] [Story 5] Tests in new `Tests/LiteracyKitTests/ParagraphJoinerTests.swift`: lines of one paragraph join in reading order with the union box, lowest confidence and tallest relative height; two side-by-side columns give two paragraphs, not interleaved lines; a heading over body text, lines of different height, and a gap larger than a line stay separate; an unlearnable line in the gap stops a join; a rejected passage is never joined and stays in place; output is in screen order; 200 lines join in < 50 ms.
- [x] [P] [Story 5] Tests: `SimplifiedChineseTests` has an empty `lineSeparator` and splits Chinese text into sentences at 。！？; the protocol default is one space and the system sentence split; `PassageRereadTests` joins a multi-line crop reading with the language's separator, and the Story 4 guards still hold for a joined passage.
- [x] [Story 5] Add `sentences(in:)` and `lineSeparator` to `LearningLanguage` (defaults in the protocol extension, Chinese override); implement `Recognition/ParagraphJoiner.swift` with the R11 starting values as named constants; `PassageReread.reading` takes the separator. Makes the paragraph-join tests pass.
- [x] [Story 5] Wire the joiner into `VisionTextRecognizer.passages`. Test it in `VisionTextRecognizerTests` with `TextImage.render`: wrapped lines come back as one passage, two columns as two, a logo beside a paragraph stays a rejected outline. The existing tests there (for example `rejectsALogoGlyphAndKeepsTheText`, lines 120 px apart) must still pass unchanged: adjust a threshold, not the test. In `CapturePipelineTests` (fake recognizer) check one joined passage is translated once and re-read from its whole box (Stories 4, 5).
- [x] [P] [Story 5] Tests first for per-sentence sightings in `CollectorTests`, `CaptureSessionTests` and `VocabularyStoreTests`: a 3-sentence passage gives 3 occasions sharing one crop, each with its sentence's words and reading; a one-sentence passage is unchanged; sentences already stored are skipped (001-screenshot-translate-and-capture Story 2); a paragraph whose sentences all have stored translations is shown them joined with no translate call, and a partly stored one does not translate the stored sentences again; the paragraph's translation is saved only on a one-sentence passage; the other sentences are translated afterwards, at most 4 at a time, never before the first render or the paragraph's translation, and each is saved with its sighting; a re-read that changes a multi-sentence passage keeps the sightings (and translations) of unchanged sentences and replaces only the changed ones.
- [x] [Story 5] Implement sentence occasions: `Collector.occasions` splits by `language.sentences(in:)` and encodes the crop once; `CaptureSession` keeps the passage → occasion ids and translates the sentences in the background through the pipeline's translator; the pipeline checks stored sentence translations first (one query per capture).
- [x] [Story 5] Check what else assumes a passage is one line, and fix only what breaks: the overlay and card in `App/` (a translation laid out in a tall box, minimum font size, VoiceOver reading each paragraph once), `ReferenceSetTests` and `BacktestTests` (Story 1, "contains" matching, 0 regressions), word reports from a sighting (the sentence is the passage text), and the doc comments and `data-model.md` that still call a passage a line (`Passage.swift`, `CapturePipeline`). Report anything unrelated rather than fixing it.
- [x] Run `swift test` from `Packages/LiteracyKit`, then build the app from the worktree; record the results.
- [ ] Write and run Story 5's Sim checks (see "Checks still to automate" below) (and re-run the re-read check with paragraphs); record the `recognize` step time with and without joining (Story 5); tune the R11 values from the screens and record them in `research.md`. Say which checks are still open.

**Status-bar strip** (Story 1, #3, #4, research R12).

- [x] [P] Tests in new `StatusBarStripTests`: a clock and a "Back Tap detected" banner in the strip are dropped (iPhone 17 Pro and Pro Max sizes) and text just below is kept; a passage straddling the edge goes by its centre; landscape drops nothing; the recognize step notes how many were dropped; 200 passages filter in < 50 ms; only a `.screenshot` session filters (a `.viewing` session and a picture not asked to keep its top text); a banner touching the line below is not joined to it.
- [x] Implement `Recognition/StatusBarStrip.swift` and apply it for literacy screenshots only (`CaptureSession` origin) inside the recognizer, before the picture filter and joiner; fixtures that put text in the top 7% of a portrait image moved below it.
- [ ] Simulator: a drawn screen with a clock and banner drawn in the top strip, plus real text below it, in the overlay → only the text below is outlined or translated, and To Learn gains none of the strip's words. Measure the strip on a real iPhone screenshot and adjust `heightFraction` if text just under the bar is lost.

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Story 1] Simulator: Overlay on a drawn home screen with three app icons that carry Chinese or Latin text → No translation over the icons; each shows a faint outline.
- [ ] [Story 1] Simulator: Tap one outline → Its translation appears; To Learn gains its words; the telemetry event marks that passage `accepted`.
- [ ] [Story 1] Simulator: Debug mode on, same screen → Outlines show reason and confidence, e.g. `picture ×4.5 · 0.5`.
- [ ] [Story 1] Simulator: A drawn chat screen and a drawn shop screen → Every line translated as before; no outline over real text, or at most one.
- [ ] [Story 1] Simulator: Card mode on the drawn home screen with three app icons → Icons aren't listed; the card says how many were hidden; Open shows the overlay with the outlines and tapping one works.
- [ ] [Story 1] Simulator: A drawn screen where only pictures have Chinese → Outlines and a "nothing translated" note; no crash.
- [ ] [Story 1] Simulator + Mac: Capture drawn screens; read the container's telemetry (`pull_telemetry.sh` against it) → Each event lists per-passage confidence, relative height, characters, kept, reason; no passage text.
- [ ] [Story 1] Simulator: The drawn chat and shop screens with the filter on and off, debug timing line → Within 50 ms of before.
- [ ] [Story 1] Mac: Run the reference set and the backtest over pulled reports to set thresholds; record them in `research.md` → Thresholds recorded; Story 1 pass. (needs real screens in `Fixtures/reference/`; tuning is on data, not on the phone)
- [ ] [Story 2] Simulator: Capture a drawn screen with a logo kept as text; word sheet → Report word → Not text → Save → ≤ 3 taps; the sighting is gone from To Learn at once; Reports shows a "word" report with the original screen; one from To Learn carries only the crop.
- [ ] [Story 2] Simulator: In To Learn, open a word from a misread passage → Report → Misread, type the right characters → The sighting shows the corrected text; the right word gains it, the wrong one loses it (removed if it had no other sighting).
- [ ] [Story 2] Simulator: Report a wrong split from the word sheet → The words in To Learn match the corrected split.
- [ ] [Story 2] Simulator: Report reading/meaning with a note → To Learn is unchanged.
- [ ] [Story 2] Simulator: A keyboard sighting (`-uitest-seed`), open its word sheet → Only reading/meaning is offered.
- [ ] [Story 2] Simulator: General Report while a drawn capture is showing → The form lists the translated view, the original and the passages, with no toggle (006-error-and-feature-reports Story 1).
- [ ] [Story 3] The backtest copies word reports from the server: the server and backtest tasks are in `006-error-and-feature-reports/tasks.md`.
- [ ] [Story 3] Mac: `tools/pull_feedback.sh`, then `swift test --filter Backtest`; from a worktree set `BACKTEST_INBOX=/path/to/literacy/backlog/inbox` and use `--filter runsEveryPulledReport` → Every word report is a case with pass/fail/open/crop only; 500 cases < 5 minutes.
- [ ] [Story 3] Mac: Revert a fix that made a case pass, rerun → The run fails and names the case.
- [ ] [Stories 3, 4] Mac: `swift test --filter Backtest` with the 12 px margin; compare results and the stored crops with the 24 px ones → 0 regressions; gained cases reported; stored crops are tighter but still show their passage.
- [ ] [Story 4] Simulator: Drawn screens with small stylized Chinese text, English lines and Chinese-plus-English passages (the re-read stand-in `-uitest-reread` replaces the second pass where the drawn text reads the same twice); a build without the re-read as the baseline → After the first render, misread passages change in place (overlay and card) with a fresh translation; English-only passages never change; a mixed passage keeps its English words; none made worse. (`-uitest-reread` not built; the re-read rule is unit-tested)
- [ ] [Story 4] Simulator: Debug mode capture of a drawn Chinese screen, overlay and card → Passages and the card's first page appear before the `reread` step ends; translation starts without waiting; the step lists time, attempted and changed counts; nothing moves on screen; corrections land ≤ 1 s after the first render.
- [ ] [Story 4] Simulator: Tap a passage (and open its word sheet) while the re-read runs (`-uitest-reread` with a delay); on another capture wait for the change; then open To Learn → A changed passage, tapped or not, shows its new text in the open word sheet and in To Learn; words lost by the change are gone; no crash.
- [ ] [Story 5] Simulator: A drawn screen with wrapped paragraphs, two columns, and a heading over body text; overlay and card, debug timings → Each paragraph is one box and one translation; columns and heading stay separate; a logo outline next to a paragraph stays its own; joining adds < 50 ms. (joining is unit-tested)
- [ ] [Story 5] Simulator: A drawn screen with a paragraph of 3+ sentences and one of a single sentence; open To Learn for a word from each; capture the same screen again → The long paragraph gives one sighting per sentence, each showing only its sentence and the paragraph's crop; each sentence's translation appears shortly after the paragraph's; the single sentence shows the paragraph's translation; the second capture shows the translations at once with the translator called 0 times; the first render and the paragraph's translation are no slower.
