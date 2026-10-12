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
- [ ] [Story 3] Write and run Story 3's Sim checks in `quickstart.md`.

## Phase 5: Story 4 (P3) Learning my choices

Goal: a candidate chosen once ranks first next time; the user can clear them.
Independent test: `RimeDecoderTests` for the ranking and clearing.

- [ ] [Story 4] `Tests/RimeEngineTests/LearningTests.swift`: choosing a rare candidate for its letters makes it first next time; the stored data holds only text and letters, and the field's text is never read (Stories 4, 6); `NoNetworkTests` also scans `Src/KeyboardTyping/` and `Src/RimeEngine/`. Then the user-data folder parameter on `RimeDecoder`, set to the App Group's `rime/user` by `KeyboardServices`.
- [ ] [Story 4] `Tests/RimeEngineTests/LearningTests.swift`: `clearLearnedChoices()` empties the folder and ranking returns to default; then the function and a "Clear learned choices" button in the keyboard step of `App/Setup/SetupView.swift` with a confirmation.
- [ ] [Story 4] Write and run Story 4's Sim check in `quickstart.md`.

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
- [ ] Write and run the touch and signpost Sim checks in `quickstart.md`; record results.

## Phase 7: Polish

- [ ] About screen: add the Tatoeba attribution (`docs/LICENSES.md`) and the librime notices to `App/Setup/AboutView.swift`.
- [x] Simulator flow checks: `UITests/KeyboardFlowsUITests.swift` (12 flows, passing) in the app's own test host, run by `tools/test.sh keyboard`; method in `docs/testing.md`. Still to do: snapshot tests of the keyboard view (needs the view moved into a package target).
- [ ] Dead code and overlap: grep for what the change orphaned or duplicated (old `KeyboardSession`, per-mode copies of the bar or key code, unused `Suggestion` fields, unused `Package.swift` resources) and delete it.
- [ ] `tools/spec_coverage.py`; `swift test`; `xcodegen generate` and build the app and the extension from the worktree; update the layout section of `CLAUDE.md` for the new targets.
- [ ] Adopt snapshot testing for the keyboard view and record references (`quickstart.md`).
- [ ] Write and run the remaining Sim and Unit checks in `quickstart.md`, including (the held-out check: held-out sentences, sentence timing against the system keyboard, no network); never mark one passed without running it.

## Phase 8: Suggestion quality

- [x] Fixture `phrases.tsv`: 100 conversational phrases (2-8 syllables, everyday chat, written by the assistant and held out from tuning; the owner may replace them with their own typing, `nizhezhou` → 你这周 among them) held out from tuning; the Story 1 quality test and the Story 1 test, written first and failing; record the starting numbers in `research.md` (R22 has the first three probes).
- [x] Story 1: `TypingSession` drops single characters for input of two or more syllables when a longer candidate exists (fake decoder test first).
- [ ] Story 1 (settings swept, phrases first 70% and top 3 84%, target 90%; what is left is the composer or a corpus, R22): raise `max_sentences` and choose and add a conversational grammar corpus (licence line in `docs/LICENSES.md` first); rebuild with `tools/build_rime_dict.py` and `tools/build_rime_grammar.py`; Story 1 must stay above its targets and extension memory is re-measured.
- [ ] Story 4: `CapturedPhrases` protocol in `KeyboardTyping`, a store-backed adapter in `KeyboardCommon` (words with readings and their sentences, capped, built off the main actor), placement among the top candidates; tests first with a fake.
- [ ] Write and run the conversational-phrase check (the phrase list through `RimeDecoder` and, in the host, the system keyboard's first choices); never mark it passed without running it.

## Phase 9: Keyboard feel

- [x] Story 2: `testTheKeyboardHeightsMatchTheSystemKeyboards` passes on iOS 26.5 and 27.0: the host is told the system keyboard's own sequence on a launch (iOS 27 reports 75 pt, then 324 pt, for any keyboard) and one height after. No keyboard-side fix is possible (R23). ⚑ Phone note open.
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
