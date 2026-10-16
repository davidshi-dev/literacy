# Research: Recognition Quality — Pictures Are Not Text

Measured on the development Mac (macOS Vision, `RecognizeTextRequest`, `.accurate`,
`zh-Hans` + `en`, language correction on — the app's settings). iOS may differ slightly; device
telemetry (Story 1) confirms.

## R1 — Vision's confidence is coarse

**Finding**: every observation's confidence (and its top candidate's) was exactly 0.3, 0.5 or 1.0
across 48 lines of the `cad80bb9` screenshot and a synthetic Chinese screen. Real text scores all
three: "Apple", "Map" 0.3; "Calculator", "价格：¥99" 0.5; "今天天气很好…" 1.0. A synthetic logo
(white 淘 on an orange square, tilted) scored 0.5.

**Decision**: confidence can't separate pictures from text on its own. Story 1's threshold starts
at 0.3, the lowest value seen, so it rejects nothing until device data says otherwise. The size
and isolation rule (Story 1) does the work; confidence 1.0 exempts a passage from it.

**Alternatives**: a 0.5 threshold would drop real labels at 0.3. The second candidate's confidence
(`topCandidates(2)`) adds nothing: it follows the same three levels.

## R2 — Logos are much taller than the text around them

**Finding**: on the synthetic screen, body text was 0.015–0.023 of the screen height; the logo
glyphs 0.094 (≈ 4.5× the median). Vision joined two side-by-side logos (淘, 文) into one line
"淘文": 2 characters, 0.49 wide.

**Decision**: Story 1 starts at: ≤ 2 characters (whitespace ignored), height ≥ 2.5× the median
height of **all** recognized lines on the screen (any language, so an English UI still sets the
scale), isolated, confidence < 1.0. *Isolated* = no other line of similar height (0.5–2×) within
one of its own heights, above, below or beside it. A label under an icon is far smaller, so it
doesn't count as a neighbour; a big heading beside other big text does.

**Alternatives**: absolute size (fails across zoom levels and screen sizes); aspect ratio (a
2-character line is squarish whether logo or heading).

## R3 — Original `cad80bb9` screen is not available

**Finding**: the backlog image is the translated overlay, not the original home screen (full
screenshots are never kept, constitution I). `Fixtures/reference/` doesn't exist in any checkout,
so Story 1's reference set isn't built yet.

**Decision**: the owner takes ordinary system screenshots (not through literacy) of the home screen
with the Taobao, Translate and Facebook icons and of 5+ Chinese app screens, and copies them to the
gitignored `Fixtures/reference/`. `expected.json` gains an optional `pictures` list per screenshot
(the text Vision reads from pictures). A committed synthetic screen (R2) covers the rule in CI.

## R4 — A custom classifier is not needed yet

**Decision**: no Core ML / Create ML model (spec Assumptions). Revisit only if R1–R2 can't meet
Story 1 on the reference set.

## R5 — Where rejected passages go

**Decision**: the recognizer returns rejected passages alongside kept ones, marked with a reason,
so the overlay can outline them and telemetry can record them. The pipeline translates only kept
passages; `CaptureSession` collects only kept passages and owns accepting one on tap (both screens
share it, repo CLAUDE.md "one implementation per behaviour"). The card (009) lists only kept
passages plus a count of hidden ones (Story 1).

## R6 — Backtests need the original screenshot, not the overlay

**Decision**: a word report from a capture attaches the capture's original image (what the
recognizer saw), not a snapshot of the window, which shows translations drawn over it. From To
Learn it attaches the sighting's crop (re-encoded as PNG so every report image is one format).

## R7 — What each kind can replay

| Kind | Needs | Replay | Passes when |
|---|---|---|---|
| Not text, full screen | screen | recognize + filter | no kept passage contains the captured passage text |
| Not text, crop only | crop | — | never judged: a crop on its own has no screen to compare size with; kept as training data, shown as "crop only" |
| Misread | screen or crop | recognize | a kept passage contains the corrected text |
| Wrong split | passage text | segment | learnable words equal the corrected split |
| Reading/meaning | — | — | open: no expected answer is recorded yet |

## R8 — Where cases and results live

**Decision**: the backtest reads pulled reports straight from `backlog/inbox/` (gitignored; where
`tools/pull_feedback.sh` already puts them), located from the test file's path. Results per case
(`pass`/`fail`, never text) go to `backlog/inbox/backtest-results.json`, so a later run can tell a
regression (passed before, fails now) from a mistake never fixed.

## R9 — One place applies a report

**Decision**: a kit type `WordReporter` applies the To Learn fix and saves the report; the word
sheet and To Learn only collect the owner's choices (repo CLAUDE.md "one implementation per
behaviour"). Split corrections reuse `VocabularyStore.correct` (001-screenshot-translate-and-capture Story 3).

## R10 — Why a selective re-read

- The `0CED819E` crop (318×92) reads `蜜雪冰城 | 汪氏皮影` on every run: recognition is
  deterministic for a given image. The phone's misread came from a different input, the whole screen.
- Confidence is only 0.3, 0.5 or 1.0 (R1); on three Mac screens 70–85% of passages were below 1.0,
  so a confidence gate alone re-reads almost everything. Gating on learning-language text
  (Story 4) should cut the re-reads to the passages the app collects.
- Mac measurements, 1290×2796 English-heavy screens (not the target language):

| Read | Time |
|---|---|
| Whole screen, accurate | 192–415 ms |
| Every passage re-read from a padded crop, parallel | 1108–1521 ms (46–60 crops) |
| Only passages below 1.0 re-read | 359–1396 ms (15–51 crops) |
| 3 horizontal bands, parallel | 275–494 ms; found more lines but duplicated and cut some |

- About half the re-read passages read differently. Crops fixed `Lakoaway`→`takeaway`,
  `ed emelope-`→`Red envelope..`, `Zhangiiajie`→`Zhangjiajie`, and broke some: neighbour leakage
  gave `volvcllclcc Ol the supermarket`. Story 4 keeps the first text in that case.
- Backtest on the one real Chinese case (`0CED819E`, crop only): the first read was already
  `蜜雪冰城 | 汪氏皮影`; the re-read gave `汪氏皮影 室雪冰城 WANG'S SHADOW` at confidence 0.5, above the
  first read's 0.3. The crop took in the logo and the English line. Story 4 now also rejects a
  re-read with more characters than the first. The case still fails only because the owner's
  correction kept `鹤` and `三`; 0 regressions, 0 gained (Stories 3, 4).
- Five simulator captures of one 15-passage Chinese screen (Mac, no translation pack): the re-read
  ran on 8 passages, changed 4, and took 0.56–0.60 s while the whole-screen read took 0.70–0.91 s.
  What the changes were (fixes or breakage) is not recorded: telemetry holds no text. The phone's
  re-read time is reported as 0.5–0.7 s (001-screenshot-translate-and-capture R4c). Not measured: the
  re-read on drawn Chinese screens in the simulator with the results judged.
- Decision: the re-read is a sanity check that runs after the first render, at most 4 at a time,
  and corrects a changed passage in place (Story 4). A changed passage is translated again,
  costing about 0.3 s each (001-screenshot-translate-and-capture R4b). Only passages with
  learning-language text are re-read; English-only passages never are, and a mixed passage is, with
  the same recognition languages as the first read. The margin is 12 px, halved from the 24 px measured above, so
  neighbour leakage should fall and stored crops get tighter (Story 4); the effect is unmeasured.
- Built (2026-10-01): `CapturePipeline.updates` yields the recognized passages first; the re-read then
  runs beside translation, at most 4 at a time (`BoundedConcurrency`, shared with the crops), and each
  corrected passage is sent to translation at once while a translation of the old text is discarded. The
  event records the re-read step's duration and changed/attempted counts, the first-shown time, and one
  numbers-only `RereadRecord` per passage (not attempted with its reason, unchanged, changed, kept-first).
  Still to fill in from the phone: the re-read's time, the changed count over a day's captures, and
  whether Story 4's 1 s holds with the cap of 4 and the 12 px margin. If those numbers show the re-read
  changes almost nothing, drop the step (CLAUDE.md: keep an expensive step only while it earns its time).

## R11 — When lines are one paragraph

**Decision**: a pure `ParagraphJoiner` runs on the kept passages after the picture filter (Story 5).
Line `b` can follow line `a` when all hold (starting values, in units of the lines' height `h`, the
smaller of the two):

| Test | Starting value |
|---|---|
| `b` is below `a` and overlaps it horizontally | yes |
| Heights are similar | ratio 0.8–1.25 |
| Same left edge or same right edge | within 1.0 h |
| Gap between `a`'s bottom and `b`'s top | −0.2 h … 0.6 h |

A line that ends a sentence (full stop, question or exclamation mark, colon, ignoring closing quotes) and
stops more than 1.0 h short of the right edge of the lines in its column has no follower: it ends the
paragraph. Real screens (report E02DB4BF, a speech with no gap or indent between paragraphs) need this;
a short line that doesn't end a sentence (the next line starts with a long word) keeps going.
Vision may drop a one- or two-character last line (`儿。`); that is the recognizer's, not the joiner's.

Each line takes its nearest passing follower; a follower with several predecessors keeps the
nearest; the resulting chains are the paragraphs. Any other line in the gap (an English line, a
rejected line) makes the gap too large, so nothing is bridged.

- Alternatives: Vision's own grouping (Vision returns lines, not paragraphs; no API for it);
  joining neighbours in screen order (interleaves two columns); joining before the picture filter
  (a logo line would be swallowed, and the filter's "no similar neighbour" test would see paragraphs
  instead of lines).
- Left or right edge only: centred text is not joined. Chinese paragraph indents (two characters) are
  larger than 1.0 h and split the first line from the rest; tune on the paragraph check before widening.
- Tuning: Story 5 on the reference set and the paragraph check; record final values here.

## R12 — The status-bar strip (#3, #4)

The clock read as 日 ("Ri", #3) and the Back Tap banner (#4) were collected as text. The owner chose to ignore the strip, not to wait for the banner.

- **Where.** `StatusBarStrip`, applied only to literacy's own screenshots (`CaptureSession` passes `origin == .screenshot`, which covers the overlay, the card and the Translate Screenshot intents). Camera photos (`.viewing`) and shared pictures, even shared screenshots, are never filtered (owner, 2026-10-17). `CapturePipeline.updates(on:ignoringStatusBar:)` asks the recognizer; `VisionTextRecognizer` drops the strip's lines first, before the picture filter and the joiner, and any other recognizer (the fakes) is stripped straight after `passages(in:)`. Either way the re-read, translation, collection, outlines and card never see a dropped passage. The image's size is the only input. One pass over the passages: O(n), measured 0.03-0.05 ms for 200 passages (debug build, three runs); the test asserts < 50 ms.
- **Height.** A fraction of the image height, 7%, not a point value: a `CGImage` carries pixels and no scale. iPhone 17 Pro (1206 x 2622 px, 402 x 874 pt) and Pro Max (1320 x 2868 px, 440 x 956 pt) both have a 62 pt bar, which is 7.1% and 6.5% of the height; earlier notch and Dynamic Island iPhones are 5-6%. Content starts below the bar, so the centre of the first line under it is past 7% of the height.
- **Edge.** A passage is dropped when its centre is in the strip, which is where most of it lies. Tests cover both sides.
- **Landscape.** iPhone landscape screenshots have no status bar, so a screenshot that is not taller than wide drops nothing. (iPad and its 24 pt bar are not supported.)
- **Telemetry.** The recognize step's `done` is the passages kept and its `note` is `statusBar N` when N were dropped. No text is recorded. An all-strip screen has `done` 0, so it ends as no learnable text.
- **Order.** The strip goes before the picture filter and the joiner, inside the recognizer. Run after them, a banner touching the first line below it (a test image with both reads as one passage) joins it, and the joined passage's centre is below the strip, so the banner text survived; strip lines also moved the median and counted as neighbours. `aBannerInTheStripIsNotJoinedToTheLineBelow` holds it with real Vision.
- **Unmeasured.** The 7% is from device geometry, not a real screenshot set; check on the phone's screenshots (task in `tasks.md`).
