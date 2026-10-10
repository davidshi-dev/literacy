# Checklist 008: Recognition Quality

Core logic is covered by `swift test`. With private screenshots in
`Tests/LiteracyKitTests/Fixtures/reference/`, `ReferenceSetTests` also checks SC-001 (every
`pictures` entry rejected) and SC-002 (coverage ≥ 90%, ≤ 1 real passage rejected per screenshot).

Where: **Phone** needs the phone; **Mac** runs on the Mac with the kit's tests.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Phone | Overlay on the home screen with the Taobao, Translate and Facebook icons | No translation over the icons; each shows a faint outline | FR-001–FR-003, SC-001 | Open |
| D2 | Phone | Tap one outline | Its translation appears; To Learn gains its words; the pulled event marks that passage `accepted` | FR-004 | Open |
| D3 | Phone | Debug mode on, same screen | Outlines show reason and confidence, e.g. `picture ×4.5 · 0.5` | FR-006 | Open |
| D4 | Phone | A normal Chinese app screen (chat, shop) | Every line translated as before; no outline over real text, or at most one | SC-002 | Open |
| D5 | Phone | Card mode on the D1 screen | Icons aren't listed; the card says how many were hidden; Open shows the overlay with the outlines and tapping one works | FR-008 | Open |
| D6 | Phone | A screen where only pictures have Chinese | Outlines and a "nothing translated" note; no crash | FR-004 | Open |
| D7 | Phone | `tools/pull_telemetry.sh` | Each event lists per-passage confidence, relative height, characters, kept, reason; no passage text | FR-007, SC-004 | Open |
| D8 | Phone | Capture timing on D4's screen, from the debug timing line | Within 50 ms of before | SC-003 | Open |
| D9 | Phone | After a few days' use, pull telemetry and set thresholds | Thresholds recorded in `research.md` | FR-005 | Open |
| D10 | Phone | Capture a screen with a logo still kept as text; word sheet → Report word → Not text → Save | ≤ 3 taps; the sighting is gone from To Learn at once; Reports shows a "word" report with the original screen; one from To Learn carries only the crop | FR-009, FR-012–FR-014, FR-018, SC-005, SC-006, SC-010 | Open |
| D11 | Phone | In To Learn, open a word from a misread passage → Report → Misread, type the right characters | The sighting shows the corrected text; the right word gains it, the wrong one loses it (removed if it had no other sighting) | FR-011, FR-015 | Open |
| D12 | Phone | Report a wrong split from the word sheet | The words in To Learn match the corrected split | FR-011, FR-016 | Open |
| D13 | Phone | Report reading/meaning with a note | To Learn is unchanged | FR-017 | Open |
| D14 | Phone | Keyboard sighting | Only reading/meaning is offered | FR-010 | Open |
| D15 | Mac | `tools/pull_feedback.sh`, then `swift test --filter Backtest`; from a worktree set `BACKTEST_INBOX=/path/to/literacy/backlog/inbox` and use `--filter runsEveryPulledReport` | Every word report is a case with pass/fail/open/crop only; 500 cases < 5 minutes; `docs/backlog.md` gained no word reports | FR-019, FR-020, FR-022, SC-007, SC-008, SC-011 | Open |
| D16 | Mac | Revert a fix that made a case pass, rerun | The run fails and names the case | FR-021, SC-009 | Open |
| D17 | Phone | General Report while a capture is showing | The form lists the translated view, the original and the passages, with no toggle (006-error-and-feature-reports FR-005) | FR-012 | Open |
| D18 | Phone | Capture a screen with stylized or small Chinese text, and one with English lines and Chinese-plus-English passages; compare with a build without the re-read or a report of the same screen | After the first render, misread passages change in place (overlay and card) with a fresh translation; English-only passages never change; a mixed passage keeps its English words; none made worse | FR-023, FR-025, FR-026, SC-012 | Open |
| D19 | Phone | Debug mode capture on a typical Chinese screen, overlay and card | Passages and the card's first page appear before the `reread` step ends; translation starts without waiting; the step lists time, attempted and changed counts; nothing moves on screen; corrections land ≤ 1 s after the first render | FR-024, FR-027, SC-013, SC-014 | Open |
| D20 | Phone | Tap a passage (and open its word sheet) while the re-read runs; on another capture wait for the change; then open To Learn | A changed passage, tapped or not, shows its new text in the open word sheet and in To Learn; words lost by the change are gone; no crash | FR-028, FR-029, SC-015 | Open |
| D21 | Mac | `swift test --filter Backtest` with the 12 px margin; compare results and the stored crops with the 24 px ones | 0 regressions; gained cases reported; stored crops are tighter but still show their passage | FR-030, SC-011, SC-012 | Open |
| D22 | Phone | Capture a screen with wrapped paragraphs, two columns, and a heading over body text; use overlay and card, debug mode for timings | Each paragraph is one box and one translation; columns and heading stay separate; a logo outline next to a paragraph stays its own; joining adds < 50 ms | FR-031–FR-034, SC-016, SC-017 | Open |
| D23 | Phone | Capture a screen with a paragraph of 3+ sentences and one of a single sentence; open To Learn for a word from each | The long paragraph gives one sighting per sentence, each showing only its sentence and the paragraph's crop; each sentence's translation appears shortly after the paragraph's; the single sentence shows the paragraph's translation; capturing the same screen again shows the translations at once with no translation call (debug timings); the first render and the paragraph's translation are no slower | FR-035, SC-018 | Open |
