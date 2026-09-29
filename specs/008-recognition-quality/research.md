# Research: Recognition Quality — Pictures Are Not Text

Measured 2026-09-29 on the development Mac (macOS Vision, `RecognizeTextRequest`, `.accurate`,
`zh-Hans` + `en`, language correction on — the app's settings). iOS may differ slightly; device
telemetry (FR-007) confirms.

## R1 — Vision's confidence is coarse

**Finding**: every observation's confidence (and its top candidate's) was exactly 0.3, 0.5 or 1.0
across 48 lines of the `cad80bb9` screenshot and a synthetic Chinese screen. Real text scores all
three: "Apple", "Map" 0.3; "Calculator", "价格：¥99" 0.5; "今天天气很好…" 1.0. A synthetic logo
(white 淘 on an orange square, tilted) scored 0.5.

**Decision**: confidence can't separate pictures from text on its own. FR-002's threshold starts
at 0.3, the lowest value seen, so it rejects nothing until device data says otherwise. The size
and isolation rule (FR-003) does the work; confidence 1.0 exempts a passage from it.

**Alternatives**: a 0.5 threshold would drop real labels at 0.3. The second candidate's confidence
(`topCandidates(2)`) adds nothing: it follows the same three levels.

## R2 — Logos are much taller than the text around them

**Finding**: on the synthetic screen, body text was 0.015–0.023 of the screen height; the logo
glyphs 0.094 (≈ 4.5× the median). Vision joined two side-by-side logos (淘, 文) into one line
"淘文": 2 characters, 0.49 wide.

**Decision**: FR-003 starts at: ≤ 2 characters (whitespace ignored), height ≥ 2.5× the median
height of **all** recognized lines on the screen (any language, so an English UI still sets the
scale), isolated, confidence < 1.0. *Isolated* = no other line of similar height (0.5–2×) within
one of its own heights, above, below or beside it. A label under an icon is far smaller, so it
doesn't count as a neighbour; a big heading beside other big text does.

**Alternatives**: absolute size (fails across zoom levels and screen sizes); aspect ratio (a
2-character line is squarish whether logo or heading).

## R3 — Original `cad80bb9` screen is not available

**Finding**: the backlog image is the translated overlay, not the original home screen (full
screenshots are never kept, constitution I). `Fixtures/reference/` doesn't exist in any checkout,
so SC-002's reference set isn't built yet.

**Decision**: the owner takes ordinary system screenshots (not through literacy) of the home screen
with the Taobao, Translate and Facebook icons and of 5+ Chinese app screens, and copies them to the
gitignored `Fixtures/reference/`. `expected.json` gains an optional `pictures` list per screenshot
(the text Vision reads from pictures). A committed synthetic screen (R2) covers the rule in CI.

## R4 — A custom classifier is not needed yet

**Decision**: no Core ML / Create ML model (spec Assumptions). Revisit only if R1–R2 can't meet
SC-001 and SC-002 on the reference set.

## R5 — Where rejected passages go

**Decision**: the recognizer returns rejected passages alongside kept ones, marked with a reason,
so the overlay can outline them and telemetry can record them. The pipeline translates only kept
passages; `CaptureSession` collects only kept passages and owns accepting one on tap (both screens
share it, repo CLAUDE.md "one implementation per behaviour"). The card (009) lists only kept
passages plus a count of hidden ones (008 FR-008).
