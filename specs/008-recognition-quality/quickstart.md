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

## Word reports and backtest (US3–US4)

- D10 Capture a screen with a logo that is still kept as text; on the word sheet, Report word →
  Not text → Save (≤ 3 taps, SC-005). The word's sighting is gone from To Learn at once (SC-006);
  Reports shows a "word" report with the original screen attached.
- D11 In To Learn, open a word from a misread passage → Report on that sighting → Misread, type the
  right characters. The sighting shows the corrected text; the right word gains it, the wrong one
  loses it (and is removed if it had no other sighting).
- D12 Report a wrong split from the word sheet; the words in To Learn match the corrected split.
- D13 Report pinyin/meaning with a note; To Learn is unchanged.
- D14 Keyboard sighting: only Pinyin/meaning is offered.
- D15 `tools/pull_feedback.sh`, then `swift test --filter Backtest` on the Mac: every word report
  appears as a case with pass/fail/open/crop only (SC-007); `docs/backlog.md` gained no word reports.
  From a worktree, point it at the main checkout's inbox:
  `BACKTEST_INBOX=/path/to/literacy/backlog/inbox swift test --filter runsEveryPulledReport`.
- D16 Revert a fix that made a case pass, rerun: the run fails and names the case (SC-009).
- D17 General Report while a capture is showing: the form lists the translated view, the original and
  the passages, with no toggle (006-error-and-feature-reports FR-005).
- D18 Capture a screen with stylized or small Chinese text: read it with the re-read on. Compare
  with the pre-re-read build or a report of the same screen: misreads fixed, none introduced
  (SC-012, FR-025).
- D19 Debug mode capture on a typical Chinese screen: the `reread` step is ≤ 300 ms and lists
  re-read and changed counts; nothing moves on screen (SC-013, SC-014, FR-024, FR-027).
