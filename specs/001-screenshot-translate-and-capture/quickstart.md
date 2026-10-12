# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

The simulator flows feed a drawn Chinese screen in through the debug capture and take translations from the UI-test translator. Timing budgets are checked on the simulator against what the app adds, with the stand-in translator's fixed latency left out ("Timing budgets" in `docs/testing.md`); the phone's own numbers are advisory.

## Story 1: Read any screen in your native language with one press

- Automated (simulator): Run the Translate Screen intent's `perform` with a drawn Chinese screen as its screenshot (`-uitest-intent translate-screen`); toggle → Translated view opens with the stand-in's English over each passage; the toggle shows the original and back. Binding the intent to the Action button is a system setting the app does not own. (`CaptureBehaviourFlowsUITests.test01`) (seen on the phone earlier)
- Automated (simulator): Toggle in the translated view → Label switches to the original and back. (label only; the translated text is asserted in the Translate Screen flow)
- Automated (unit test): `NoNetworkTests`: no source opens a connection; the capture flow runs with a translator that opens none → Capture works and collects with no network use. (seen on the phone earlier)
- Automated (simulator): A ~20-passage drawn screen captured cold, again, then a different screen of the same app, translator latency fixed (30 ms), debug timings → The repeat and any screen with ≥ 60% known or single-word passages: every translation within the stand-in's latency + 0.3 s; any screen: first within 1.5 s, all within 8 s; the repeat translates nothing again (translator call count 0); single-word passages show their definition. Sim run (`CaptureScaleFlowsUITests.test02`): cold first translation and all under 8 s met; the repeat and the mostly-known screen miss latency + 0.3 s because the second read corrects passages (research R6)
- Automated (simulator): Capture a screen with no Chinese → "not detected" prompt; nothing collected.
- Automated (simulator): Debug mode: capture a ≤ 20-passage drawn screen, then another screen of the same app without relaunching → Passages appear within 1.5 s and ≤ 100 ms after recognition ends; the second capture's engine step ≤ 100 ms; translations stream in without the boxes flickering. (`CaptureScaleFlowsUITests.test01`); boxes not flickering is the coalescing unit test
- Automated (simulator): Seed ~10,000 sightings (`-uitest-seed`), capture a 70-passage drawn screen, then search and scroll the list; hang detection on → No stall > 100 ms; lookup ≤ 50 ms and collection ≤ 1 s; search results ≤ 300 ms after typing pauses; at most 4 crops at once. Sim run (`CaptureScaleFlowsUITests.test04`): collection within 1 s and scrolling met; the 70-passage first frame (116 ms) and a 10,000-word search (0.5–1.1 s) miss (research R6); the cap of 4 crops is a unit test
- Automated (simulator): A re-read that changes a passage (`-uitest-reread changes`, as in spec 008) → The overlay shows the new text and its translation in the same box; other passages do not redraw. (`CaptureBehaviourFlowsUITests.test02`)

## Story 2: Every word from any capture is collected

- Automated (simulator): Capture a Chinese system screen; tap nothing → Passages shown; "N words · M new"; list gains the words.
- Automated (simulator): The same ~20-passage drawn screen with collection on and with it off (`-uitest-no-collect`), debug timings → The view appears within 0.1 s of the run without collection; collection finishes within 2 s. (`CaptureScaleFlowsUITests.test03`)
- Automated (simulator): Capture the same screen twice → No new words; the word's count unchanged.
- Automated (unit test): 100 captures of the drawn screens through the pipeline with fakes, then the stored size → ≥ 30 words, storage < 200 MB, no blocking failure. (`CollectionVolumeTests`)
- Automated (simulator): Seed ~10,000 sightings (`-uitest-seed`), capture a 70-passage drawn screen, then search and scroll the list; hang detection on → No stall > 100 ms; lookup ≤ 50 ms and collection ≤ 1 s; search results ≤ 300 ms after typing pauses; at most 4 crops at once. Sim run (`CaptureScaleFlowsUITests.test04`): collection within 1 s and scrolling met; the 70-passage first frame (116 ms) and a 10,000-word search (0.5–1.1 s) miss (research R6); the cap of 4 crops is a unit test
- Not automated (unit test): `StoreMigrationTests` over a fixture store of each earlier schema; then Sim: install the new build over the previous one with the fixture store → Every entry and sighting is still there; the list opens. (no fixture store of an earlier schema; the simulator half needs the previous build)

## Story 3: See a passage's words and correct a wrong split

- Automated (simulator): Tap a passage; merge two words; split one → No selection/Save controls; rows "new" or "seen N times"; merge and split work.
- Automated (simulator): Tap a passage while collection is held back (`-uitest-collect-delay`) → Merge and split are visible, disabled, with the reason. (`CaptureBehaviourFlowsUITests.test03`)

## Story 4: Browse and search the To Learn list

- Automated (simulator): Filter by level; sort Most seen; search an English definition → Only matching entries; most seen first; rows show counts.
- Automated (simulator): Open an entry; delete it → Sightings section; confirmation; word gone. (sighting fields not asserted)
- Automated (simulator): Seed ~10,000 sightings (`-uitest-seed`), capture a 70-passage drawn screen, then search and scroll the list; hang detection on → No stall > 100 ms; lookup ≤ 50 ms and collection ≤ 1 s; search results ≤ 300 ms after typing pauses; at most 4 crops at once. Sim run (`CaptureScaleFlowsUITests.test04`): collection within 1 s and scrolling met; the 70-passage first frame (116 ms) and a 10,000-word search (0.5–1.1 s) miss (research R6); the cap of 4 crops is a unit test
- Automated (simulator): Swipe a row to Know and to delete; tap a capture's summary and Mark all Know; Undo; set a familiarity under a filter; check the title → Swipes work, delete asks; the summary opens only that capture's new words and every one is Know in 2 taps; Undo restores; the row stays until the filter changes; title shows "N of M". (`CaptureBehaviourFlowsUITests.test09`)

## Story 5: Rate familiarity

- Automated (simulator): Set a word's familiarity from the list row (2 taps); relaunch → Level shown and kept.
- Automated (simulator): Filter by level; sort Most seen; search an English definition → Only matching entries; most seen first; rows show counts.

## Story 6: See how often words turn up and remove a word

- Automated (simulator): Filter by level; sort Most seen; search an English definition → Only matching entries; most seen first; rows show counts.
- Automated (simulator): Open an entry; delete it → Sightings section; confirmation; word gone. (sighting fields not asserted)
- Automated (simulator): Delete 50 entries in a row, leaving the detail at once; file a misread word report the same way → No crash, no fixed delay. (`CaptureBehaviourFlowsUITests.test10`: 50 deletes; the word-report path is not in it)

## Story 7: Clear new words from the list quickly

- Automated (simulator): Swipe a row to Know and to delete; tap a capture's summary and Mark all Know; Undo; set a familiarity under a filter; check the title → Swipes work, delete asks; the summary opens only that capture's new words and every one is Know in 2 taps; Undo restores; the row stays until the filter changes; title shows "N of M". (`CaptureBehaviourFlowsUITests.test09`)

## Story 8: First-run setup

- Automated (simulator): Fresh install: setup shows; Done; More → About → Setup steps shown; attribution shown.
- Automated (simulator): Setup's language-pack step with `-uitest-translator missing`, then `installed` → The step asks for the download, then shows completion. (`CaptureBehaviourFlowsUITests.test05`; setup's pack check follows `-uitest-translator`) (seen on the phone earlier)

## Story 9: A failure never takes away what is on screen

- Partly automated (simulator): Start a capture with `-uitest-translator failing`; tap a rejected outline → Passages stay; a banner says "N of M translated" with a retry; the outline tap says it failed and retries; nothing goes blank. (`CaptureBehaviourFlowsUITests.test06`: passages stay, banner and Retry; the rejected-outline accept is not asserted)
- Automated (simulator): Launch with the store made unreadable (debug launch argument) → A recovery screen with Retry and Report; the store file is untouched. (`CaptureBehaviourFlowsUITests.test07`; the stand-in never touches the file)

## Story 10: Readable and usable with large text and a screen reader

- Partly automated (simulator): The accessibility audit at the default and largest text size, and the order of the accessibility elements on a 30-passage drawn capture → Text never below 11 pt, truncation marked, full text one tap away; each passage once, in reading order. (`CaptureBehaviourFlowsUITests.test08`: one element per passage in order; audit runs at XXXL and finds clipped text in the list; 11 pt and truncation not asserted)

## Story 11: Captures stay on the device

- Automated (unit test): `NoNetworkTests`: no source opens a connection; the capture flow runs with a translator that opens none → Capture works and collects with no network use. (seen on the phone earlier)
- Automated (simulator): After the captures above, scan the app's stored files and database → Crops of 600 px or less; no full screenshot.

## Edge cases and cross-cutting

- Automated (simulator): `-uitest-translator missing`; capture → Original shown with a download banner. (CaptureFlowsUITests; the word sheet is not asserted) (phone check open)

## Reference set (Stories 1, 3)

Put 20 real screenshots and an `expected.json` (passage texts, word splits) in
`Packages/LiteracyKit/Tests/LiteracyKitTests/Fixtures/reference/` (gitignored, may hold private
content). `swift test --filter ReferenceSetTests` reports recognition coverage (≥ 90%) and split
accuracy (≥ 85%). Not run: the folder does not exist.

## Unit-tested stories

Stories 1–6 and 11 are covered by `swift test` (the speed, scale and upkeep work also has unit tests).
