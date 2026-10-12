# Checklist

Every row is a **Unit** check (`swift test`), a **Sim** check (`tools/test.sh sim`: the app on the simulator, a
drawn Chinese screen fed in through the debug capture, translations from the UI-test translator) or a **Mac**
check. Nothing needs the phone (`docs/testing.md`). A **Result** of `Sim ✓` or `Unit ✓` means the check exists and
passes; `Open` means it is not automated yet and names the stand-in it needs. `Phone ✓` in brackets is what the owner
saw on the phone earlier; it is history, not the check. Build and unit tests: see CLAUDE.md.

Timing budgets are checked on the simulator against what the app adds, with the stand-in translator's fixed latency
left out ("Timing budgets" in `docs/testing.md`); the phone's own numbers are advisory.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Fresh install: setup shows; Done; More → About | Setup steps shown; attribution shown | Story 8 | Sim ✓ |
| D1b | Sim | Setup's language-pack step with `-uitest-translator missing`, then `installed` | The step asks for the download, then shows completion | Story 8 | Sim ✓ (`CaptureBehaviourFlowsUITests.test05`; setup's pack check follows `-uitest-translator`) (Phone ✓) |
| D2 | Sim | Capture a Chinese system screen; tap nothing | Passages shown; "N words · M new"; list gains the words | Story 2 | Sim ✓ |
| D2b | Sim | Run the Translate Screen intent's `perform` with a drawn Chinese screen as its screenshot (`-uitest-intent translate-screen`); toggle | Translated view opens with the stand-in's English over each passage; the toggle shows the original and back. Binding the intent to the Action button is a system setting the app does not own | Story 1 | Sim ✓ (`CaptureBehaviourFlowsUITests.test01`) (Phone ✓) |
| D3 | Sim | Toggle in the translated view | Label switches to the original and back | Story 1 | Sim ✓ (label only; the translated text is asserted in D2b) |
| D4 | Unit | `NoNetworkTests`: no source opens a connection; the D2 flow runs with a translator that opens none | Capture works and collects with no network use | Stories 1, 11 | Unit ✓ (Phone ✓) |
| D5 | Sim | The same ~20-passage drawn screen with collection on and with it off (`-uitest-no-collect`), debug timings | The view appears within 0.1 s of the run without collection; collection finishes within 2 s | Story 2 | Sim ✓ (`CaptureScaleFlowsUITests.test03`) |
| D5b | Sim | A ~20-passage drawn screen captured cold, again, then a different screen of the same app, translator latency fixed (30 ms), debug timings | The repeat and any screen with ≥ 60% known or single-word passages: every translation within the stand-in's latency + 0.3 s; any screen: first within 1.5 s, all within 8 s; the repeat translates nothing again (translator call count 0); single-word passages show their definition | Story 1 | Sim run (`CaptureScaleFlowsUITests.test02`): cold first translation and all under 8 s met; the repeat and the mostly-known screen miss latency + 0.3 s because the second read corrects passages (research R6) |
| D6 | Sim | Capture the same screen twice | No new words; the word's count unchanged | Story 2 | Sim ✓ |
| D7 | Sim | Tap a passage; merge two words; split one | No selection/Save controls; rows "new" or "seen N times"; merge and split work | Story 3 | Sim ✓ |
| D8 | Sim | Set a word's familiarity from the list row (2 taps); relaunch | Level shown and kept | Story 5 | Sim ✓ |
| D9 | Sim | Filter by level; sort Most seen; search an English definition | Only matching entries; most seen first; rows show counts | Stories 4, 5, 6 | Sim ✓ |
| D10 | Sim | Open an entry; delete it | Sightings section; confirmation; word gone | Stories 4, 6 | Sim ✓ (sighting fields not asserted) |
| D11 | Sim | Capture a screen with no Chinese | "not detected" prompt; nothing collected | Story 1 | Sim ✓ |
| D11b | Sim | `-uitest-translator missing`; capture | Original shown with a download banner | edge cases | Sim ✓ (CaptureFlowsUITests; the word sheet is not asserted) (Phone open) |
| D12 | Sim | After the captures above, scan the app's stored files and database | Crops of 600 px or less; no full screenshot | Story 11 | Sim ✓ |
| D13 | Unit | 100 captures of the drawn screens through the pipeline with fakes, then the stored size | ≥ 30 words, storage < 200 MB, no blocking failure | Story 2 | Unit ✓ (`CollectionVolumeTests`) |
| D14 | Sim | Debug mode: capture a ≤ 20-passage drawn screen, then another screen of the same app without relaunching | Passages appear within 1.5 s and ≤ 100 ms after recognition ends; the second capture's engine step ≤ 100 ms; translations stream in without the boxes flickering | Story 1 | Sim ✓ (`CaptureScaleFlowsUITests.test01`); boxes not flickering is the coalescing unit test |
| D15 | Sim | Seed ~10,000 sightings (`-uitest-seed`), capture a 70-passage drawn screen, then search and scroll the list; hang detection on | No stall > 100 ms; lookup ≤ 50 ms and collection ≤ 1 s; search results ≤ 300 ms after typing pauses; at most 4 crops at once | Stories 1, 2, 4 | Sim run (`CaptureScaleFlowsUITests.test04`): collection within 1 s and scrolling met; the 70-passage first frame (116 ms) and a 10,000-word search (0.5–1.1 s) miss (research R6); the cap of 4 crops is a unit test |
| D16 | Sim | Start a capture with `-uitest-translator failing`; tap a rejected outline | Passages stay; a banner says "N of M translated" with a retry; the outline tap says it failed and retries; nothing goes blank | Story 9 | Sim partial (`CaptureBehaviourFlowsUITests.test06`: passages stay, banner and Retry; the rejected-outline accept is not asserted) |
| D17 | Sim | Tap a passage while collection is held back (`-uitest-collect-delay`) | Merge and split are visible, disabled, with the reason | Story 3 | Sim ✓ (`CaptureBehaviourFlowsUITests.test03`) |
| D18 | Sim | The accessibility audit at the default and largest text size, and the order of the accessibility elements on a 30-passage drawn capture | Text never below 11 pt, truncation marked, full text one tap away; each passage once, in reading order | Story 10 | Sim partial (`CaptureBehaviourFlowsUITests.test08`: one element per passage in order; audit runs at XXXL and finds clipped text in the list; 11 pt and truncation not asserted) |
| D19 | Sim | Swipe a row to Know and to delete; tap a capture's summary and Mark all Know; Undo; set a familiarity under a filter; check the title | Swipes work, delete asks; the summary opens only that capture's new words and every one is Know in 2 taps; Undo restores; the row stays until the filter changes; title shows "N of M" | Stories 4, 7 | Sim ✓ (`CaptureBehaviourFlowsUITests.test09`) |
| D20 | Sim | Delete 50 entries in a row, leaving the detail at once; file a misread word report the same way | No crash, no fixed delay | Story 6 | Sim ✓ (`CaptureBehaviourFlowsUITests.test10`: 50 deletes; the word-report path is not in it) |
| D21 | Unit | `StoreMigrationTests` over a fixture store of each earlier schema; then Sim: install the new build over the previous one with the fixture store | Every entry and sighting is still there; the list opens | Story 2 | Open (no fixture store of an earlier schema; the simulator half needs the previous build) |
| D22 | Sim | A re-read that changes a passage (`-uitest-reread changes`; 008-recognition-quality D18) | The overlay shows the new text and its translation in the same box; other passages do not redraw | Story 1 | Sim ✓ (`CaptureBehaviourFlowsUITests.test02`) |
| D23 | Sim | Launch with the store made unreadable (debug launch argument) | A recovery screen with Retry and Report; the store file is untouched | Story 9 | Sim ✓ (`CaptureBehaviourFlowsUITests.test07`; the stand-in never touches the file) |

## Reference set (Stories 1, 3)

Put 20 real screenshots and an `expected.json` (passage texts, word splits) in
`Packages/LiteracyKit/Tests/LiteracyKitTests/Fixtures/reference/` (gitignored, may hold private
content). `swift test --filter ReferenceSetTests` reports recognition coverage (≥ 90%) and split
accuracy (≥ 85%). Not run: the folder does not exist.

## Unit-tested stories

Stories 1–6 and 11 are covered by `swift test` (the speed, scale and upkeep tasks T014–T028 also have unit tests).
