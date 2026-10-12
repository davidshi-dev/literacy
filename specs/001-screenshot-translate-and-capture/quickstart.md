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
| D1 | Sim | Fresh install: setup shows; Done; More → About | Setup steps shown; attribution shown | FR-019, FR-020 | Sim ✓ |
| D1b | Sim | Setup's language-pack step with `-uitest-translator missing`, then `installed` | The step asks for the download, then shows completion | FR-019 | Open (flow to add; the stand-in exists) (Phone ✓) |
| D2 | Sim | Capture a Chinese system screen; tap nothing | Passages shown; "N words · M new"; list gains the words | FR-017, FR-021, FR-027, SC-008 | Sim ✓ |
| D2b | Sim | Run the Translate Screen intent's `perform` with a drawn Chinese screen as its screenshot (`-uitest-intent translate-screen`); toggle | Translated view opens with the stand-in's English over each passage; the toggle shows the original and back. Binding the intent to the Action button is a system setting the app does not own | FR-001, FR-003, FR-004 | Open (needs `-uitest-intent`) (Phone ✓) |
| D3 | Sim | Toggle in the translated view | Label switches to the original and back | FR-004 | Sim ✓ (label only; the translated text is asserted in D2b) |
| D4 | Unit | `NoNetworkTests`: no source opens a connection; the D2 flow runs with a translator that opens none | Capture works and collects with no network use | FR-005, SC-006 | Unit ✓ (Phone ✓) |
| D5 | Sim | The same ~20-passage drawn screen with collection on and with it off (`-uitest-no-collect`), debug timings | The view appears within 0.1 s of the run without collection; collection finishes within 2 s | FR-022, SC-009, SC-010 | Open (needs `-uitest-no-collect`) (SC-001 measured on the phone: not met) |
| D5b | Sim | A ~20-passage drawn screen captured cold, again, then a different screen of the same app, translator latency fixed (30 ms), debug timings | The repeat and any screen with ≥ 60% known or single-word passages: every translation within the stand-in's latency + 0.3 s; any screen: first within 1.5 s, all within 8 s; the repeat translates nothing again (translator call count 0); single-word passages show their definition | FR-041–FR-044, SC-001, SC-014 | Open (unit tests cover the repeat and single-word rules; timings to add) (phone: repeat 1.23 s for all 29, first 1.10–1.76 s, `research.md` R4c) |
| D6 | Sim | Capture the same screen twice | No new words; the word's count unchanged | FR-012, FR-024, FR-040, SC-011 | Sim ✓ |
| D7 | Sim | Tap a passage; merge two words; split one | No selection/Save controls; rows "new" or "seen N times"; merge and split work | FR-008, FR-009, FR-028 | Sim ✓ |
| D8 | Sim | Set a word's familiarity from the list row (2 taps); relaunch | Level shown and kept | FR-032, SC-012 | Sim ✓ |
| D9 | Sim | Filter by level; sort Most seen; search an English definition | Only matching entries; most seen first; rows show counts | FR-015, FR-033, FR-036, FR-037 | Sim ✓ |
| D10 | Sim | Open an entry; delete it | Sightings section; confirmation; word gone | FR-038, FR-039 | Sim ✓ (sighting fields not asserted) |
| D11 | Sim | Capture a screen with no Chinese | "not detected" prompt; nothing collected | FR-005a | Sim ✓ |
| D11b | Sim | `-uitest-translator missing`; capture | Original shown with a download banner | edge cases | Sim ✓ (CaptureFlowsUITests; the word sheet is not asserted) (Phone open) |
| D12 | Sim | After the captures above, scan the app's stored files and database | Crops of 600 px or less; no full screenshot | FR-006, SC-005 | Sim ✓ |
| D13 | Unit | 100 captures of the drawn screens through the pipeline with fakes, then the stored size | ≥ 30 words, storage < 200 MB, no blocking failure | SC-007, SC-013 | Open (replaces "a week of use") |
| D14 | Sim | Debug mode: capture a ≤ 20-passage drawn screen, then another screen of the same app without relaunching | Passages appear within 1.5 s and ≤ 100 ms after recognition ends; the second capture's engine step ≤ 100 ms; translations stream in without the boxes flickering | FR-045, FR-047, FR-048, SC-015, SC-018 | Open (needs timing assertions in the flow) |
| D15 | Sim | Seed ~10,000 sightings (`-uitest-seed`), capture a 70-passage drawn screen, then search and scroll the list; hang detection on | No stall > 100 ms; lookup ≤ 50 ms and collection ≤ 1 s; search results ≤ 300 ms after typing pauses; at most 4 crops at once | FR-046, FR-049–FR-052, FR-061, SC-016, SC-017, SC-020 | Open (unit: `storedTextLookupOn10000SightingsIsFast`; needs `-uitest-seed`) |
| D16 | Sim | Start a capture with `-uitest-translator failing`; tap a rejected outline | Passages stay; a banner says "N of M translated" with a retry; the outline tap says it failed and retries; nothing goes blank | FR-053, FR-054 | Sim partial (CaptureFlowsUITests: passages stay; banner and retry not asserted) |
| D17 | Sim | Tap a passage while collection is held back (`-uitest-collect-delay`) | Merge and split are visible, disabled, with the reason | FR-055 | Open (needs `-uitest-collect-delay`) |
| D18 | Sim | The accessibility audit at the default and largest text size, and the order of the accessibility elements on a 30-passage drawn capture | Text never below 11 pt, truncation marked, full text one tap away; each passage once, in reading order | FR-057, FR-058 | Sim partial (audit at XXXL runs; it finds clipped text in the To Learn list; reading order not asserted) |
| D19 | Sim | Swipe a row to Know and to delete; tap a capture's summary and Mark all Know; Undo; set a familiarity under a filter; check the title | Swipes work, delete asks; the summary opens only that capture's new words and every one is Know in 2 taps; Undo restores; the row stays until the filter changes; title shows "N of M" | FR-059, FR-060, FR-062–FR-064, SC-019 | Open |
| D20 | Sim | Delete 50 entries in a row, leaving the detail at once; file a misread word report the same way | No crash, no fixed delay | FR-065, SC-021 | Open |
| D21 | Unit | `StoreMigrationTests` over a fixture store of each earlier schema; then Sim: install the new build over the previous one with the fixture store | Every entry and sighting is still there; the list opens | FR-050 | Open (Sim half needs the previous build and `-uitest-seed`) |
| D22 | Sim | A re-read that changes a passage (`-uitest-reread changes`; 008-recognition-quality D18) | The overlay shows the new text and its translation in the same box; other passages do not redraw | FR-067 | Open (needs `-uitest-reread`) |
| D23 | Sim | Launch with the store made unreadable (debug launch argument) | A recovery screen with Retry and Report; the store file is untouched | FR-056 | Open |

## Reference set (SC-002, SC-004)

Put 20 real screenshots and an `expected.json` (passage texts, word splits) in
`Packages/LiteracyKit/Tests/LiteracyKitTests/Fixtures/reference/` (gitignored, may hold private
content). `swift test --filter ReferenceSetTests` reports recognition coverage (≥ 90%) and split
accuracy (≥ 85%). Not run: the folder does not exist.

## Unit-tested requirements

FR-002, FR-005a, FR-007, FR-009, FR-011, FR-012, FR-014, FR-015, FR-021–FR-026, FR-029–FR-031, FR-033,
FR-035, FR-037, FR-039, FR-040, SC-008, SC-011: `swift test`. Planned, also unit-tested (T014–T028): FR-045–FR-047, FR-049–FR-052, FR-062, FR-066, FR-067.
