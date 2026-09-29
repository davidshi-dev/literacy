# Quickstart: Recognition Quality

## Automated

```sh
cd Packages/LiteracyKit && swift test
```

Expected: all pass, including `PictureFilterTests` (rules on synthetic boxes), the synthetic-logo
case in `VisionTextRecognizerTests`, and `CapturePipelineTests` / `CaptureSessionTests` for
kept-only translation and collection and `accept`.

With private screenshots in `Tests/LiteracyKitTests/Fixtures/reference/` (R3), `ReferenceSetTests`
also checks SC-001 (every `pictures` entry rejected) and SC-002 (coverage ≥ 90%, ≤ 1 real passage
rejected per screenshot).

## Device checklist (constitution IV)

- D1 Home screen with the Taobao, Translate and Facebook icons, overlay mode: no translation over
  the icons; each shows a faint outline (SC-001).
- D2 Tap one outline → its translation appears; To Learn gains its words; the pulled event marks
  that passage `accepted`.
- D3 Debug mode on, same screen: outlines show reason and confidence, e.g. `picture ×4.5 · 0.5`.
- D4 A normal Chinese app screen (chat, shop): every line translated as before; no outline over
  real text, or at most one (SC-002).
- D5 Card mode on the D1 screen: icons aren't listed; the card says how many were hidden; Open
  shows the overlay with the outlines, and tapping one works.
- D6 A screen where only pictures have Chinese: outlines and "nothing translated" note; no crash.
- D7 `tools/pull_telemetry.sh`: each event lists per-passage confidence, relative height,
  characters, kept, reason; no passage text (SC-004).
- D8 Capture timing on D4's screen within 50 ms of before (SC-003), from the debug timing line.
- D9 After a few days' use, pull telemetry and set thresholds (FR-005); record them in spec.md.
