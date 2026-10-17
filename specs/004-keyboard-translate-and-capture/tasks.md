# Tasks 004: Keyboard (Type & Capture)

Only open tasks are listed; finished ones are in git history. Kit tasks are test-first: write the
failing test named in the task, then the code. Paths are from the repo root; `Pkg` =
`Packages/LiteracyKit`, `Src` = `Pkg/Sources`, `Tests` = `Pkg/Tests`. Targets are those in `plan.md`
(`LiteracyKit`, `KeyboardCommon`, `KeyboardSearch`, `KeyboardTyping`, `RimeEngine`, `KeyboardKit`).
Work in the worktree `.worktrees/004-keyboard-translate-and-capture`. ⚑ marks a task that needs the owner's decision; never mark one done without running its check.

## Phase 1: Spike (gates everything below; typing feel in Phase 7 doesn't depend on it)

Goal: know, before building on librime, that it opens our data, fits the extension's memory, is
licensed for release and decodes well enough (Story 1).

- [x] Add the `librime-xcframework` static product to `Pkg/Package.swift` as a new `RimeEngine` target and a `RimeEngineTests` target; `swift build` and `swift test` must run on the macOS slice. Record the binary size added to the app in `research.md`.
- [x] Licence check: read the xcframework release's `THIRD_PARTY_NOTICES.md` for librime, Boost, LevelDB, marisa, OpenCC, yaml-cpp, glog, octagram, Lua and predict. Add one entry each to `docs/LICENSES.md` and record in `research.md`. If any is not usable in a commercial release (octagram and marisa are the ones to read closely), stop and tell the owner: the fallback is a custom build without it.
- [x] [P] `tools/build_rime_dict.py`: read `cedict.sqlite` and write `literacy_pinyin.schema.yaml` and `literacy_pinyin.dict.yaml` (word, toneless syllables, weight from `entries.frequency`; simplified only; no tones, no fuzzy rules, no octagram); add a small `RimeCompile` executable target that compiles them into `.table.bin`, `.prism.bin` and `.reverse.bin` under `Src/RimeEngine/Resources/`. Commit the generated tables only if their size is acceptable (record it).
- [x] [P] `Tests/RimeEngineTests/Fixtures/sentences.tsv`: 100 common sentences as unspaced full pinyin with the expected hanzi, and 200 common words (no screenshots or private text). `RimeDecoderQualityTests` computes top-3 for sentences and top-5 for words and prints both rates (Story 1).
- [x] `Tests/RimeEngineTests/RimeDecoderTests.swift`: `nihao` offers 你好; `xian` and `xi'an` split differently; letters that are not pinyin come back as typed; then `Src/RimeEngine/RimeDecoder.swift`: librime setup, one session, key in, composition and candidates out, on its own serial queue, never on the main actor.
- [x] ⚑ GATE (passed: sentences 88%, words 99.5%, with the grammar model of research R19): report the Story 1 rates from the sentence and word fixtures. If sentences are below 80% in the top 3 or words below 95% in the top 5, stop and ask the owner before Phase 2: options are tuning weights, adding the grammar model (if its licence passed the licence check), or adding a phrase list.
- [ ] ⚑ GATE: simulator spike (engine and translation together). A bare keyboard that loads `RimeDecoder` from the extension bundle, types `nihaoma`, and also translates a fixed phrase through the stand-in. Confirm the prebuilt tables open in the simulator's extension process, and record peak memory in `research.md`. Whether Apple's translation runs in the extension is an advisory phone note: the keyboard shows "Translation isn't available" if it does not (unit test). Stop and tell the owner if the tables do not open or memory is above 60 MB (the earlier line below is this task's translation half).
- [ ] ⚑ Folded into the simulator spike above; delete this line when that is done.

## Phase 2: Foundational: module split (no behaviour change)

Existing tests keep passing at every step; the keyboard looks and works as before.

- [x] Add targets `KeyboardCommon`, `KeyboardSearch`, `KeyboardTyping`, `KeyboardKit` and one test target each to `Pkg/Package.swift` with the dependencies in `plan.md` (modes depend only on `KeyboardCommon`; `KeyboardKit` on all three).
- [x] [P] Move `HostEdit`, `KeyboardLayout`, `KeyboardCollecting` + `StoreKeyboardCollector`, `KeyboardSettingsStore`, `Suggestion` (becoming `BarItem`: text, detail, familiarity) and the typing-feel pieces already in the kit (`KeyHitTester`, `ShiftState`, `DeleteRepeat`, `KeyboardSignposts`) from `Src/LiteracyKit/Keyboard/` to `Src/KeyboardCommon/` with their tests; add `Composition` (letter buffer, append, delete-last, clear) test-first in `Tests/KeyboardCommonTests/CompositionTests.swift`.
- [x] Move the suggestion logic of `KeyboardSession` (debounce, translation, dictionary matches, `choose`, collection, status) into `Src/KeyboardSearch/SearchSession.swift`; move `KeyboardSessionTests` to `Tests/KeyboardSearchTests/SearchSessionTests.swift` unchanged in behaviour; Story 3.
- [x] `Tests/KeyboardKitTests/KeyboardBoundaryTests.swift` first: sources under `KeyboardSearch` never import or name `KeyboardTyping` types, and the reverse; `KeyboardCommon` imports neither (Story 3). Then confirm each mode target builds alone.
- [ ] (partly done: the extension uses `KeyboardController` and one bar for both modes; still to do: the `Keys/` and `Bar/` folders, one key for delete and letters) Split `Keyboard/KeyboardView.swift` into `Keyboard/Keys/` (grid, key touch, bubble, colours, `touchable()`) and `Keyboard/Bar/` (one bar, one list, one cell, all drawing `BarItem`); merge `KeyTouch` and `DeleteKey` into one key with an optional repeat; point the view at `SearchSession` through a stub `KeyboardController`. Check in the simulator that search looks and behaves as before and that the numbers and symbols pages and shift still work in both modes (simulator checks; Story 1).
- [ ] Dead code: grep for what the split orphaned (`Src/LiteracyKit/Keyboard/`, the old `KeyboardSession`, `SuggestionBar`/`SuggestionList` names, unused parameters) and delete it in the same change.

## Phase 3: Story 1 (P1) Type the learning language

Goal: with the keyboard open, pinyin typed gives hanzi candidates, partial commit, space and return as specified.
Independent test: `swift test` for `TypingSessionTests` and `RimeDecoderTests`; Sim checks for typing.

- [x] [Story 1] `Tests/KeyboardTypingTests/TypingSessionTests.swift` with a `FakeDecoder`: letters form a composition with syllable separators and candidates appear on every keystroke with no pause; `xian`/`xi'an` and the apostrophe key; sentence, then words, then characters, each with a reading; choosing a candidate covering the start inserts it and keeps the rest; space inserts the first candidate, plain space with nothing typed; return inserts the letters as typed, or a line break; delete removes a letter, then deletes from the field; punctuation keys give `，。？！` with no composition; letters that are not pinyin are the only candidate (Edge Cases); typed letters stay in the composition bar until something is inserted.
- [x] [Story 1] `Src/KeyboardTyping/ReadingDecoder.swift` (protocol: feed a key, composition, candidates, choose, reset) and `TypingSession.swift`. It has no collector, so Story 3 can't be broken.
- [x] [P] [Story 1] `Tests/LiteracyKitTests/SimplifiedChineseTests.swift`: `readingInput` is non-nil for Chinese (schema id, punctuation map) and nil for a language without it; then `LearningLanguage.readingInput` in `Src/LiteracyKit/Languages/` (language-specific behaviour stays behind the language layer).
- [x] [Story 1] Finish `RimeDecoder`: `ReadingDecoder` conformance with syllable-separated preedit, apostrophe, partial commit via candidate selection, and the data folder from `Src/RimeEngine/Resources/`; `RimeDecoderQualityTests` becomes the Story 1 test (fails below 80% / 95%).
- [ ] (partly done: candidates, composition, mode label and cancel are in the bar; the full list scrolls both modes' items) [Story 1] `Keyboard/Bar/`: the bar shows the composition with separators and candidates with their reading; the arrow opens the list of all candidates, scrolling vertically, for both modes; candidate taps and the first-candidate space go through `TypingSession`.
- [ ] [Story 1] `Keyboard/KeyboardServices.swift`: build the decoder off the main thread, keep one per language, never block the keyboard appearing (Story 2); `Tests/RimeEngineTests`: first candidate within 100 ms at the 95th percentile on the Mac as a floor for Story 1.

## Phase 4: Story 3 (P2) Hold space for search

Goal: hold space, type English, insert a suggestion, and land back in typing.
Independent test: `KeyboardControllerTests`.

- [x] [Story 3] `Tests/KeyboardKitTests/KeyboardControllerTests.swift` with fakes: the keyboard opens in typing mode whatever it was in (Story 1); a hold switches to search, the lift inserts no space, a tap on space still inserts the first candidate; letters in the composition are cleared when search opens; search ends on insert, return or cancel and typing resumes empty; typing candidates are never collected, search insertions are.
- [x] [Story 3] `Src/KeyboardKit/KeyboardController.swift`: current mode, key routing to the active session, `[BarItem]` and status for the view; replaces the earlier stub. `Keyboard/` shows a mode label on the bar and space bar and a cancel key in search.
- [x] [Story 3] The hold: after the touch surface exists, a touch on space starts a 0.4 s timer in `Src/KeyboardCommon/` (pure timing, tested) that fires a haptic and calls the controller; lifting before it fires is a tap. (built as `KeyboardInput` hold with a 0.4 s timer; the haptic and label are in the extension)
- [ ] [Story 3] Write and run Story 3's Sim checks (see "Checks still to automate" below).

## Phase 5: Story 4 (P3) Learning my choices

Goal: a candidate chosen once ranks first next time; the user can clear them.
Independent test: `RimeDecoderTests` for the ranking and clearing.

- [x] [Story 4] `Tests/RimeEngineTests/LearningTests.swift`: choosing a rare candidate for its letters makes it first next time; the stored data holds only text and letters, and the field's text is never read (Stories 4, 6); `NoNetworkTests` also scans `Src/KeyboardTyping/` and `Src/RimeEngine/`. Then the user-data folder parameter on `RimeDecoder`, set to the App Group's `rime/user` by `KeyboardServices`.
- [x] [Story 4] `Tests/RimeEngineTests/LearningTests.swift`: `clearLearnedChoices()` empties the folder and ranking returns to default; then the function and a "Clear learned choices" button in the keyboard step of `App/Setup/SetupView.swift` with a confirmation. (built: `LearnedChoices` in LiteracyKit erases the folder and leaves a stamp in the shared defaults; `RimeDecoder.clearLearnedChoices()` restarts the engine over the empty folder; the keyboard compares the stamp each time it appears; the button is `App/Setup/ClearLearnedChoicesRow.swift`)
- [x] [Story 4] Write and run Story 4's Sim check (see "Checks still to automate" below).

## Phase 6: Typing feel (Story 2), both modes

Measure first, then fix in this order; the hit-testing is pure logic and goes in LiteracyKit, test first.

- [x] Story 2: add `os_signpost` intervals in `Keyboard/` for touch down to redraw, `viewWillAppear` to first touchable keys, and pause to first suggestion; record the baseline in `research.md` before changing anything (the simulator's numbers come from the signpost measurements).
- [x] Story 2: `KitTests/KeyHitTesterTests.swift`, then `Kit/Keyboard/KeyHitTester.swift`: from the key frames and a point, the nearest key with the gaps and screen-edge margins assigned to it; touches tracked by id with press, move (slide to a neighbour), lift and cancel; two overlapping touches stay independent and enter in landing order.
- [x] Story 2: replace the per-key `DragGesture`s in `Keyboard/KeyboardView.swift` with one UIKit touch surface over the grid that reports touches to `KeyHitTester`; SwiftUI only draws the keys. Pressed state and bubble live in their own small observable read only by the key and `KeyPopup`, so a press rebuilds neither the grid nor the bar (remove `pressed` from `KeyboardView`'s state).
- [x] Story 2: `KitTests` for shift state (single, caps lock, auto-shift from the field's capitalization setting), then the state in the kit and the key's look in `KeyboardView`.
- [x] Story 2: delete repeat that accelerates, in the kit (timing as a pure function, tested), driven from the touch surface.
- [x] Story 2: `KeyboardViewController` builds the hosting controller once in `viewDidLoad` and only swaps the session on `viewWillAppear`; `KeyboardServices` loads the language, store and translator off the main thread and keeps one `AppleTranslator` per pair, calling `warmUp()` in the background.
- [x] Story 2: `KeyboardSession.choose` returns the text at once; collection runs after it, and the "+N new" note and the Story 3 notice follow. Test in `KeyboardSessionTests` that the text is returned before a slow collector finishes.
- [x] Story 2: the lookup and the splitting stop at the next key (check `Task.isCancelled`, no detached tasks that ignore cancellation); test that a stale lookup is cancelled and never publishes.
- [ ] Story 2: a UI test that types 100 keys in a burst, and with two overlapping touches, into the composition on the simulator.
- [ ] Write and run the touch and signpost Sim checks (see "Checks still to automate" below); record results.

## Phase 7: Polish

- [ ] About screen: add the Tatoeba attribution (`docs/LICENSES.md`) and the librime notices to `App/Setup/AboutView.swift`.
- [x] Simulator flow checks: `UITests/KeyboardFlowsUITests.swift` (12 flows, passing) in the app's own test host, run by `tools/test.sh keyboard`; method in `docs/testing.md`. Still to do: snapshot tests of the keyboard view (needs the view moved into a package target).
- [ ] Dead code and overlap: grep for what the change orphaned or duplicated (old `KeyboardSession`, per-mode copies of the bar or key code, unused `Suggestion` fields, unused `Package.swift` resources) and delete it.
- [ ] `tools/spec_coverage.py`; `swift test`; `xcodegen generate` and build the app and the extension from the worktree; update the layout section of `CLAUDE.md` for the new targets.
- [ ] Adopt snapshot testing for the keyboard view and record references (see "Checks still to automate" below).
- [ ] Write and run the remaining Sim and Unit checks (see "Checks still to automate" below), including (the held-out check: held-out sentences, sentence timing against the system keyboard, no network); never mark one passed without running it.

## Phase 8: Suggestion quality

- [x] Fixture `phrases.tsv`: 100 conversational phrases (2-8 syllables, everyday chat, written by the assistant and held out from tuning; the owner may replace them with their own typing, `nizhezhou` → 你这周 among them) held out from tuning; the Story 1 quality test and the Story 1 test, written first and failing; record the starting numbers in `research.md` (R22 has the first three probes).
- [x] Story 1: `TypingSession` drops single characters for input of two or more syllables when a longer candidate exists (fake decoder test first).
- [ ] Story 1 (settings swept, phrases first 72% and top 3 85%, target 90%; what is left is the composer or a corpus, R22): raise `max_sentences` and choose and add a conversational grammar corpus (licence line in `docs/LICENSES.md` first); rebuild with `tools/build_rime_dict.py` and `tools/build_rime_grammar.py`; Story 1 must stay above its targets and extension memory is re-measured.
- [ ] Story 4: `CapturedPhrases` protocol in `KeyboardTyping`, a store-backed adapter in `KeyboardCommon` (words with readings and their sentences, capped, built off the main actor), placement among the top candidates; tests first with a fake.
- [ ] Write and run the conversational-phrase check (the phrase list through `RimeDecoder` and, in the host, the system keyboard's first choices); never mark it passed without running it.
- [x] [Story 1] Issue #14: typing `daole` (also with an apostrophe, `dao'le`) offers 到了 among the first candidates; a failing `RimeDecoder` test first, then the fix (dictionary, grammar or ranking), and Story 1's quality numbers must not drop. Done in the dictionary build: words are also typable by their characters' own readings (R26); `daoleOffersDaole` expects the top 3.

## Phase 9: Keyboard feel

- [x] Story 2: semi-transparent fill; one bubble size on every row, sized to the room over the top row (owner's choice; a bubble can't rise above the keyboard, R24); `testThePreviewBubbleIsTheSameSizeOnEveryRow` passes on iOS 26.5 and 27.0.
- [x] Story 2: `testEdgeKeysAreEnteredEveryTime` passes (taps 8 pt from the edges). Taps within about 5 pt of the edge never reach the keyboard (R25); no extension-side fix found.

## Dependencies

Tasks run in the order listed within each phase, with these exceptions. The spike gates everything
after Phase 1. Phase 6 does not depend on Phases 1 and 3-5, except that its touch surface comes after the
keyboard controller and its candidate-bar work after the search mode. The wiring task in Phase 4 needs
all of Phases 2-3, and the final check needs everything else.

## Parallel

The sentence and word fixtures can be built beside the dictionary build and the licence check. The two
tasks that touch different targets can run together, and the first two foundational tasks can start
during the spike.

## Strategy

MVP is Phases 1-3: prove the engine (the spike is the gate), split the modules, then typing works in
the keyboard. Phase 4 then gives the mode switch, Phase 5 learning, Phase 6 the typing feel. Stop after
the grammar-model gate and the simulator spike for the owner before building further.

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Story 1] Simulator: Change the native language in the app (`-uitest-catalog on`), return to the host → The keyboard follows the change.
- [ ] [Story 1] Simulator: Snapshots of the keyboard in light and dark, idle, typing, search and list, against recorded references (swift-snapshot-testing, `docs/testing.md`); tapping the typed text in the bar inserts it as typed → Key shapes, spacing, colours, the preview bubble, the shift and delete keys and the bar match the reference; the bar tap inserts as typed. (snapshot testing not adopted; the keyboard view must move out of the extension first)
- [ ] [Story 1] Simulator: In the host tap `123`, then `#+=`, type a few symbols, tap `123`, then `ABC` → `#+=` sits at the left of the bottom letter row on the numbers page; the symbols page shows `[ ] { } # % ^ * + =` / `_ \ | ~ < > € £ ¥ •` with `123` in its place; each symbol joins the text in the bar, `123` returns to the numbers page, `ABC` to the letters.
- [ ] [Story 1] Simulator (partly done): Type "friend", tap the arrow at the right of the bar (corners and edge of its 52 pt width, first time every time), scroll the list, tap a suggestion; open again and long-press one; tap the up arrow; clear the text while it is open → The list replaces the keys at the same keyboard height; the bar never scrolls sideways; a tap inserts and closes; long-press shows definitions; the up arrow restores the keys; clearing the text closes the list. (list, meaning, arrow and closing on empty are flows; the edge taps and the height are not)
- [ ] [Story 1] Simulator: Tap letters, space, delete, shift and `123` slowly and as fast as the burst flow, in light and dark (`xcrun simctl ui appearance`) → Each key shows its pressed state while the finger is down, even on the quickest tap (a held touch in the flow); a letter shows a bubble above it, inside the keyboard on the top row too; the bubble goes when the finger lifts. (needs a held-touch assertion on the key's state)
- [ ] [Stories 1, 6] Simulator (partly done): The keyboard in the host loads the engine and types "nihaoma"; XCTMemoryMetric on the process → 你好吗 offered; the engine opens the prebuilt tables; peak memory recorded and under a ceiling set from the limit. (你好吗 is offered in the typing flow; memory not measured)
- [ ] [Story 1] Simulator: Type `woxiangchifan`, `xian`, `xi'an`, `xyz`, `hello` → Sentence candidate first; `xian` and `xi'an` split differently; invalid letters stay as typed. (`RimeEngineTests` cover the decoding)
- [ ] [Story 1] Simulator (partly done): Type `nihaoma`, choose 你好, then space → 你好 is inserted at once; `ma` stays with new candidates; space inserts the first. (the partial-choice flow and the space flow)
- [ ] [Story 1] Simulator (partly done): Type `ni`, return; space and delete with nothing typed; `，。？！` → Letters inserted as typed; ordinary space and delete; Chinese punctuation. (return inserts the letters as typed; punctuation and bare space and delete not asserted)
- [ ] [Stories 1, 6] Mac: `swift test` over a held-out set of 100 new sentences through `RimeDecoder`; Sim: type 10-syllable sentences in the burst flow against the system keyboard's time in the same run; `NoNetworkTests` → Top 3 ≥ 80% on the held-out set; within 25% of the system keyboard; works with no network. (the held-out set is not written)
- [ ] [Story 1] Mac + Simulator: Type the 100 conversational phrases (list in `Tests/RimeEngineTests/Fixtures/phrases.tsv`), `nizhezhou` first, through `RimeDecoder`; and in the host's system-keyboard field in the same run, note the system keyboard's first candidate → The phrase is first for ≥ 70% and in the top 3 for ≥ 90% (`swift test`); the system keyboard's first choice is first for ≥ 80% of the list, recorded as the comparison; no single character in the first 5 for a multi-syllable input.
- [ ] [Story 1] Mac: `swift test`: 100 sentences, 200 words and 100 conversational phrases through `RimeDecoder` → Sentences top 3 ≥ 80%, words top 5 ≥ 95%, phrases top 1 ≥ 70% and top 3 ≥ 90%; no single character in the first 5 of a multi-syllable input.
- [ ] [Story 2] Simulator (partly done): Burst and overlapping-touch flows; appearance time over 20 appearances; XCTMemoryMetric on the keyboard process → Appears in < 1 s; suggestions update < 0.2 s per key; no crash or blank keyboard; memory under a recorded ceiling. (`testBurst`, `testOverlappingTouches` and the appear-again flows pass; timings and memory not asserted)
- [ ] [Stories 2, 3] Unit test + Simulator: `KeyboardControllerTests`: one haptic per key and none when off (a recording stand-in for the generator); Sim: type a 10-word sentence and a long one in the burst flow → A tap per key and the click if on; a spinner (not text) while translating; no dropped keys; no taps when haptics are off. (needs a haptic seam; the burst flow drops no keys)
- [ ] [Story 2] Simulator (partly done): `KeyboardTouchUITests`: two thumbs, taps in gaps and at the edges (q, p, delete), a slide from one key to its neighbour before lifting, double-tap shift, hold delete; the same text typed in a system-keyboard field in the same run → No tap in a gap or at an edge is lost; overlapping thumbs enter every key in order; sliding changes the letter; double-tap shift turns caps lock on; held delete speeds up; time per key within 10% of the system keyboard's in the same run. (burst and overlapping touches pass; gaps, edges, slide, caps lock, held delete and the comparison to add; record in `research.md` which keys the system keyboard enters on landing or lifting)
- [ ] [Story 2] Simulator: `XCTOSSignpostMetric` on the keyboard's signposts, and a unit test per interval's shape → Pressed state within one frame; keys respond < 0.3 s after the keyboard appears; no key waits for a suggestion, dictionary lookup or save; peak memory under a recorded ceiling. The numbers are the simulator's: the budgets bound what the app adds, not the phone's chip.
- [ ] [Story 3] Simulator: Install the new build over the previous one with a seeded store (`-uitest-seed`); open To Learn → Every earlier word and its examples are there, counts unchanged. (`StoreMigrationTests` cover the move) (seen on the phone earlier)
- [ ] [Story 3] Simulator: In the host with the translator stand-in, type "where is the station" → A translation with pinyin appears within the stand-in's latency + 0.3 s (the keyboard adds no wait) and is inserted on tap. (the keyboard's own translation path is not stood in yet; `-uitest-translator` reaches the app only) (seen on the phone earlier: Apple translation works inside the keyboard)
- [ ] [Story 3] Simulator: Type "train station" with the translator stand-in; wait; tap 火车站; open the app → A spinner shows while typing and 火车站 with pinyin appears after the pause; it is in To Learn, the sighting shows the word, pinyin, "train station", keyboard marker. (needs the keyboard's translator stand-in; the keyboard and app share one store on the simulator)
- [x] [Story 3] Unit test: `SearchSessionTests`: insert a sentence translation → Its words are collected once each; one example lists them.
- [ ] [Story 3] Simulator (partly done): Type "friend", "eating", then "qzxvkj" in the host → 朋友 first, then other words for friend; "eating" finds 吃; the nonsense gets a translation or "Translation isn't available" and return inserts it as typed. (hold-space search for "friend" finds 朋友; "eating" and the nonsense case not asserted)
- [ ] [Story 3] Simulator (partly done): Long-press a candidate → All its definitions, nothing inserted. (the long press shows the meaning and keeps what was typed; a translation suggestion is not stood in)
- [x] [Story 3] Unit test: `SearchSessionTests`: insert the same word twice; delete the entry → Two sightings, one entry; deleting removes both.
- [ ] [Story 3] Simulator: In the host type "where is it", tap `?`, then `123` and `!`; tap return; repeat but tap a suggestion instead of return → Nothing reaches the field until return or a suggestion: the bar reads "where is it?!" and the field stays empty; with nothing typed, a symbol goes straight to the field.
- [x] [Story 3] Unit test: `CollectionVolumeTests`: 100 keyboard insertions and 100 captures through the kit, then the stored size → ≥ 20 new words, no blocking failure. (replaces "a week of daily use")
- [ ] [Story 3] Simulator (partly done): Hold space with and without letters typed; insert a suggestion; try return and cancel → The mode label; no space inserted; typed letters are cleared and search opens empty; each exit returns to typing, empty. The haptic: a recording stand-in as in the haptic check above. (hold, insert, cancel and hold with letters pass; return and the haptic not asserted)
- [ ] [Story 3] Simulator: Type words by pinyin; open To Learn; then insert a search suggestion → Typed words absent; the search word present. (the keyboard and app share the group container on the simulator)
- [ ] [Story 3] Mac: `swift test`: `KeyboardBoundaryTests` and per-mode builds → No mode imports the other; each builds alone.
- [x] [Story 4] Simulator + Unit test: Choose a rare phrase for its letters, retype them; clear learned choices; retype (`tools/test.sh` clears `rime/user` between runs, so the flow checks it within one run) → It ranks first next time, then not after clearing. (`KeyboardFlowsUITests.testALearnedChoiceRanksFirstUntilTheChoicesAreCleared`: the clear button sits in a sheet of the test host; "bian", 鞭 against 便)
- [ ] [Story 4] Mac: `swift test`: capture a word and a sentence in the app, then type their letters → Each is in the top 3 without having been chosen on the keyboard.
- [ ] [Story 4] Simulator: seed the shared group store with one captured word through a UI-test stand-in (`App/Testing/UITestProfile.swift`), type its letters in the keyboard → The word is in the top 3 of the bar, also when the letters were typed before the captured list loaded.
- [ ] [Story 5] Simulator: Setup screen with `-uitest-fullaccess off`, then `on` → The step explains Full Access, shows complete once enabled, stays reachable. (needs `-uitest-fullaccess`)
- [ ] [Story 6] Unit test: `NoNetworkTests`; the keyboard flows run with a translator that opens no connection; the stand-in's `missing` mode → Translation works if the pack is installed; the keyboard opens either way.
- [ ] Simulator: Host with a secure text field (`-keyboard-test-host-secure`) → The system keyboard is used. (iOS enforces it; needs the host field)
