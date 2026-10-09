# Tasks 008: Recognition Quality

Only open tasks remain; everything else is built and tested (`swift test`).

- [ ] T019 **Owner**: add ordinary system screenshots (home screen with Taobao/Translate/Facebook
  icons; 5+ Chinese app screens) and `expected.json` to the gitignored
  `Tests/LiteracyKitTests/Fixtures/reference/` (research R3). Never commit them. Run `swift test`;
  record the SC-001/SC-002 results in `research.md`.
- [ ] T020 Run device checks D1–D8 in `quickstart.md`; record each result there. Never mark one
  passed without running it.
- [ ] T021 D9: after a few days, pull telemetry, set `minimumRecognitionConfidence` and the FR-003
  numbers from the data, re-run T019, and record the final thresholds in `research.md` (spec
  first if a requirement changes, then code). Update `docs/backlog.md` `cad80bb9`.
- [ ] T038 Run device checks D10–D17 in `quickstart.md`; record each result there.
- [ ] T045 Run device checks D18–D19 in `quickstart.md`. Tune the re-read margin from the checks and
  record it in `research.md`.

**Re-read as a check after the first render** (FR-023, FR-026–FR-030, SC-013, SC-015). Tests first, with the fakes in `Tests/LiteracyKitTests`.

- [x] T046 [P] Tests in `CapturePipelineTests` (001-screenshot-translate-and-capture FR-045, FR-047): the first `.ready` is yielded before the re-read and before availability and stored lookups; translation starts before the re-read ends; a changed passage arrives as a later update with its old translation cleared and translated again; closing the stream cancels the re-read (FR-027, FR-026).
- [x] T047 [P] Tests in `PassageRereadTests`: at most 4 reads run at once; a passage with no learning-language text (English-only) is not attempted and a mixed one is (FR-023); the FR-025 guards are unchanged.
- [x] T048 [P] Test `Crop.padding` is 12 (FR-030); fix the tests and fixtures that assume 24, and check the stored crop size tests.
- [x] T049 [P] Tests in `CaptureSessionTests` (FR-028, FR-029, SC-015): a re-read change is applied with `VocabularyStore.replaceText` (words, reading, translation) only after collection has finished; a passage tapped, in an open word sheet, merged, split, corrected or reported is changed too and an open word sheet updates; a change to a text already stored removes the sighting.
- [x] T050 Implement T046–T049: `CapturePipeline.updates` yields recognized passages, then runs the re-read task group capped at 4 beside translation; `Crop.padding` = 12; `CaptureSession` applies changes.
- [ ] T051 Record the re-read's time and changed count as 007-telemetry-logging FR-024 and FR-025 describe; update research R10 with the decision and with the numbers from D19.
- [ ] T052 Run device checks D18–D21 in `quickstart.md`; if SC-013 fails, tighten the gate before touching the target.

**Paragraphs** (FR-031–FR-034, SC-016, SC-017; plan "Paragraphs", research R11). Work in the worktree `.worktrees/008-paragraph-join`; tests first, with the fakes in `Tests/LiteracyKitTests`.

- [ ] T053 [P] [US6] Tests in new `Tests/LiteracyKitTests/ParagraphJoinerTests.swift` (FR-031, FR-034): lines of one paragraph join in reading order with the union box, lowest confidence and tallest relative height; two side-by-side columns give two paragraphs, not interleaved lines; a heading over body text, lines of different height, and a gap larger than a line stay separate; an unlearnable line in the gap stops a join; a rejected passage is never joined and stays in place; output is in screen order; 200 lines join in < 50 ms (SC-017).
- [ ] T054 [P] [US6] Tests (FR-032): `SimplifiedChineseTests` has an empty `lineSeparator`, the default is one space; `PassageRereadTests` joins a multi-line crop reading with the language's separator, and the FR-025 guards still hold for a joined passage.
- [ ] T055 [US6] Add `lineSeparator` to `LearningLanguage` (default one space in the protocol extension, empty in `SimplifiedChinese`); implement `Recognition/ParagraphJoiner.swift` with the R11 starting values as named constants; `PassageReread.reading` takes the separator. Makes T053 and T054 pass.
- [ ] T056 [US6] `VisionTextRecognizer.passages` runs `ParagraphJoiner` on the picture filter's result (FR-034); extend `VisionTextRecognizerTests`/`CapturePipelineTests` so a fake recognizer's paragraph arrives as one passage, is translated once, and is re-read from its whole box (FR-033, FR-024).
- [ ] T057 [US6] Check what else assumes a passage is one line, and fix only what breaks: `CaptureSession` and the collector (sighting text and crop of a joined passage), the overlay and card in `App/` (a translation laid out in a tall box, minimum font size, VoiceOver reading each paragraph once), `ReferenceSetTests` and `BacktestTests` (SC-002, "contains" matching, 0 regressions). Report anything unrelated rather than fixing it.
- [ ] T058 Run `swift test` from `Packages/LiteracyKit`, then build the app from the worktree; record the results.
- [ ] T059 Run device check D22 in `quickstart.md` (and re-run D19 with paragraphs); tune the R11 values from the screens and record them in `research.md`. Say which checks are still open.
