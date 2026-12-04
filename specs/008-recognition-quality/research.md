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

**Decision** (the height test is dropped for single characters by R13): Story 1 starts at: ≤ 2 characters (whitespace ignored), height ≥ 2.5× the median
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
the backtest copies them from the server), located from the test file's path. Results per case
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

## R13 — Single isolated characters are rejected whatever their size or position

**Finding**: the 9:30 clock was read as "Ri" (issue #3). It is small and sits in the status bar, so R2's
"much larger" test never applied. (Superseded for capture-trigger screenshots: the owner chose, 2026-12-04,
to read them without the status-bar strip, spec Story 1.)

**Decision**: R2's rule keeps its size test for 2-character passages (≥ 2.5× the median line) but loses it for
single characters: a 1-character passage with no similar-sized line near it (the same isolation test as R2) is
picture-like unless its confidence is 1.0. The bar is the top level: Vision gives only 0.3, 0.5 or 1.0 (R1), so
"high" can only mean 1.0. Reviewer's probe: clean body text also reads at 0.5, and applying the any-size rule to
2-character passages had hidden about 8% of short labels, hence the narrowing. Reading the owner's telemetry did not settle it: Analytics Engine
holds no per-passage confidences (they stay in the on-phone copy, 007 data model), the iPhone was not
reachable, and the pulled reports in `backlog/inbox/` carry only summary lines. A real isolated single-character
word read at 0.3 or 0.5 (a lone button label) is now an outline the owner can tap.

- Alternatives: a bar of 0.5 (keeps more lone labels, but R1 saw a logo at 0.5); a size or position
  limit (owner dropped it).
- Tuning: read per-passage records from the server (`tools/telemetry.py`) and count rejected
  1-character passages by confidence and whether the owner tapped them (`accepted`); record the result here.

## R14 — Measuring the picture filter on the pulled reports (2026-11-23, owner: measure first, fix only if clean)

Sample: `backlog/inbox/` on this Mac, 16 reports (not committed): 13 word reports (11 "not text", 1 misread, 1 meaning, 1 more
misread) and 2 bug/feature reports; `Fixtures/reference/` is absent. Method: `BacktestTests.runsEveryPulledReport` results
(`backtest-results.json`): pass 1, fail 1, open 1, cropOnly 10 (cropOnly 11 counting the second misread).

- Every "not text" report (内 卤 面 山 中 口, 10 of 10) was filed from To Learn, so its image is the sighting's crop (300-450 px
  wide), not a screen. `PictureFilter` decides from the passage's confidence, its height against the screen's median line, and
  whether a similar-sized line is near it; a crop has no screen, so none of these can be reproduced. The backtest marks them
  cropOnly, as designed (R7).
- Most of the readings are not whole-passage pictures: the picture glyph sits inside a real line ("油泼面¢Q", "新磯羊肉拌面c山②",
  "补菜木耳Q卤", "酸汤肥牛面 c山"). A filter that rejects whole passages cannot remove 山 from these without rejecting
  the dish name beside it. Only 山, 口 and 山✕-like passages are alone, and for those the 1-character rule (R13) already applies
  when the full screen has no neighbour.
- The only full screens are the 2 bug/feature reports. The Taobao/Facebook logo screen is English; it holds no Chinese
  passage, so it neither shows a picture reading nor real text lost.
- Result: the sample has 0 captures that show both a reported picture reading and the real text around it, so no rule can be
  derived or checked for "loses no real text". Nothing changed in the filter. Trade-off: loosening isolation to catch a glyph
  inside a line would reject real text lines; tightening nothing is safe.
- To measure next: file "Not text" from a capture (it keeps the full screen), or add `passage boxes + confidence` to the word
  report from To Learn. Then the same backtest can replay the filter.
