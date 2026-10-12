# Checklist 008: Recognition Quality

Every row is a Unit, Sim or Mac check; nothing needs the phone (`docs/testing.md`). **Sim** runs the app on the
simulator with screens the test draws itself (icons, logos, paragraphs, columns, stylized text) and the stand-ins
for translation; **Mac** runs on the Mac with the kit's tests. Vision is the real recognizer in both: the
simulator's Vision is not the phone's, so thresholds are tuned on drawn screens and the reference set, and a
real-world miss becomes a drawn screen or a backtest case that fails first. Core logic is covered by `swift test`.
With private screenshots in `Tests/LiteracyKitTests/Fixtures/reference/`, `ReferenceSetTests` also checks Story 1
(every `pictures` entry rejected) and Story 1 (coverage ≥ 90%, ≤ 1 real passage rejected per screenshot).

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Overlay on a drawn home screen with three app icons that carry Chinese or Latin text | No translation over the icons; each shows a faint outline | Story 1 | Open |
| D2 | Sim | Tap one outline | Its translation appears; To Learn gains its words; the telemetry event marks that passage `accepted` | Story 1 | Open |
| D3 | Sim | Debug mode on, same screen | Outlines show reason and confidence, e.g. `picture ×4.5 · 0.5` | Story 1 | Open |
| D4 | Sim | A drawn chat screen and a drawn shop screen | Every line translated as before; no outline over real text, or at most one | Story 1 | Open |
| D5 | Sim | Card mode on the D1 screen | Icons aren't listed; the card says how many were hidden; Open shows the overlay with the outlines and tapping one works | Story 1 | Open |
| D6 | Sim | A drawn screen where only pictures have Chinese | Outlines and a "nothing translated" note; no crash | Story 1 | Open |
| D7 | Sim + Mac | Capture drawn screens; read the container's telemetry (`pull_telemetry.sh` against it) | Each event lists per-passage confidence, relative height, characters, kept, reason; no passage text | Story 1 | Open |
| D8 | Sim | D4's screens with the filter on and off, debug timing line | Within 50 ms of before | Story 1 | Open |
| D9 | Mac | Run the reference set and the backtest over pulled reports to set thresholds; record them in `research.md` | Thresholds recorded; Story 1 pass | Story 1 | Open (needs real screens in `Fixtures/reference/`; tuning is on data, not on the phone) |
| D10 | Sim | Capture a drawn screen with a logo kept as text; word sheet → Report word → Not text → Save | ≤ 3 taps; the sighting is gone from To Learn at once; Reports shows a "word" report with the original screen; one from To Learn carries only the crop | Story 2 | Open |
| D11 | Sim | In To Learn, open a word from a misread passage → Report → Misread, type the right characters | The sighting shows the corrected text; the right word gains it, the wrong one loses it (removed if it had no other sighting) | Story 2 | Open |
| D12 | Sim | Report a wrong split from the word sheet | The words in To Learn match the corrected split | Story 2 | Open |
| D13 | Sim | Report reading/meaning with a note | To Learn is unchanged | Story 2 | Open |
| D14 | Sim | A keyboard sighting (`-uitest-seed`), open its word sheet | Only reading/meaning is offered | Story 2 | Open |
| D15 | Mac | `tools/pull_feedback.sh`, then `swift test --filter Backtest`; from a worktree set `BACKTEST_INBOX=/path/to/literacy/backlog/inbox` and use `--filter runsEveryPulledReport` | Every word report is a case with pass/fail/open/crop only; 500 cases < 5 minutes; `docs/backlog.md` gained no word reports | Story 3 | Open |
| D16 | Mac | Revert a fix that made a case pass, rerun | The run fails and names the case | Story 3 | Open |
| D17 | Sim | General Report while a drawn capture is showing | The form lists the translated view, the original and the passages, with no toggle (006-error-and-feature-reports Story 1) | Story 2 | Open |
| D18 | Sim | Drawn screens with small stylized Chinese text, English lines and Chinese-plus-English passages (the re-read stand-in `-uitest-reread` replaces the second pass where the drawn text reads the same twice); a build without the re-read as the baseline | After the first render, misread passages change in place (overlay and card) with a fresh translation; English-only passages never change; a mixed passage keeps its English words; none made worse | Story 4 | Open (`-uitest-reread` not built; the re-read rule is unit-tested) |
| D19 | Sim | Debug mode capture of a drawn Chinese screen, overlay and card | Passages and the card's first page appear before the `reread` step ends; translation starts without waiting; the step lists time, attempted and changed counts; nothing moves on screen; corrections land ≤ 1 s after the first render | Story 4 | Open |
| D20 | Sim | Tap a passage (and open its word sheet) while the re-read runs (`-uitest-reread` with a delay); on another capture wait for the change; then open To Learn | A changed passage, tapped or not, shows its new text in the open word sheet and in To Learn; words lost by the change are gone; no crash | Story 4 | Open |
| D21 | Mac | `swift test --filter Backtest` with the 12 px margin; compare results and the stored crops with the 24 px ones | 0 regressions; gained cases reported; stored crops are tighter but still show their passage | Stories 3, 4 | Open |
| D22 | Sim | A drawn screen with wrapped paragraphs, two columns, and a heading over body text; overlay and card, debug timings | Each paragraph is one box and one translation; columns and heading stay separate; a logo outline next to a paragraph stays its own; joining adds < 50 ms | Story 5 | Open (joining is unit-tested) |
| D23 | Sim | A drawn screen with a paragraph of 3+ sentences and one of a single sentence; open To Learn for a word from each; capture the same screen again | The long paragraph gives one sighting per sentence, each showing only its sentence and the paragraph's crop; each sentence's translation appears shortly after the paragraph's; the single sentence shows the paragraph's translation; the second capture shows the translations at once with the translator called 0 times; the first render and the paragraph's translation are no slower | Story 5 | Open |
