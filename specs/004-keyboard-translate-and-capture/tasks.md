# Tasks 004: Keyboard Translate & Capture

Kit tasks are test-first: write the failing test named in the task, then the code. Paths are from
the repo root; `Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` =
`Packages/LiteracyKit/Tests/LiteracyKitTests`.

## Phase 1: Setup


## Phase 2: Foundational (blocks every story)

- [x] T003 [P] `KitTests/StoreMigrationTests.swift` (nothing to move; moves store + `-wal` + `-shm` + `.Vocabulary_SUPPORT`; counts differ keeps legacy; group already has a store) then `Kit/Vocabulary/StoreMigration.swift` (FR-020, SC-008)
- [x] T004 [P] `KitTests/LanguageSettingsStoreTests.swift`: values copied once from the old defaults into the group's; then `LanguageSettingsStore.migrate(from:to:)`
- [x] T005 Wire the App Group: `AppServices.makeStore()` opens the group store after `StoreMigration`; `LanguageSettings` uses the group's defaults; delete the Personal-Team fallback and `VocabularyStore.local` if nothing else calls it (grep)
- [x] T007 [P] `KitTests/TranslationTests.swift`: `TextTranslating` with a fake; then `Kit/Translation/TextTranslating.swift` and `AppleTranslator` conforming, reversed pair (source = native, target = learning)
- [x] T008 `KitTests/VocabularyStoreTests.swift`: a `.keyboard` occasion with text already in the list still adds a sighting; `NewOccasion.translation` stored; `familiarities(for:)`; then `VocabularyStore.collect` (skip duplicate text only for `.screenshot`), `NewOccasion.translation`, `familiarities(for:)` (FR-015, FR-016, FR-017)

## Phase 3: US1 (P1) Type in the native language, insert the learning language

- [x] T009 [US1] `KitTests/KeyboardSessionTests.swift`: composition and delete; space extends, return returns typed text (FR-009); word suggestions per keystroke (FR-006); phrase gets a translation after the pause and a late one never replaces newer suggestions; missing pack gives `.translationUnavailable`; no match gives `.noMatch`; `directionLabel` (FR-010); `definitions(of:)` (FR-008)
- [x] T010 [US1] `Kit/Keyboard/KeyboardSession.swift`, `Suggestion.swift` per `contracts/keyboard-session.md`
- [x] T011 [US1] Add target `LiteracyKeyboard` to `project.yml` (extension, `RequestsOpenAccess: true`, App Group entitlement, `Keyboard/` sources, embedded in `Literacy`); `xcodegen generate`; build signed
- [ ] T015 [US1] Device spike right after T011 builds: a bare keyboard with one button that translates a fixed phrase, for D1 and the memory half of D2; if D1 fails, stop and tell the owner before T012
- [x] T012 [US1] `Keyboard/KeyboardViewController.swift`: hosts the SwiftUI view, inserts `choose`/`commitTyped` text through `textDocumentProxy`, globe key via `handleInputModeList`, reads `hasFullAccess` (FR-001, FR-018)
- [x] T013 [US1] `Keyboard/KeyboardView.swift`: QWERTY, shift, delete repeating on hold, space, return, numbers/symbols layer, composition bar, suggestion strip with long-press (FR-003, FR-004, FR-008)
- [x] T014 [US1] Pair follows settings each time the keyboard appears (FR-005); extend `NoNetworkTests` to scan `Keyboard/` (FR-023)

## Phase 4: US2 (P2) Inserted words are collected into To Learn

- [x] T016 [US2] `KitTests/CollectorTests.swift`: keyboard occasion has the inserted text, reading, typed text as translation, no crop, one entry per learnable word, unlearnable words skipped; then `Collector.occasion(inserting:typed:language:at:)` (FR-015, FR-016)
- [x] T017 [US2] `KitTests/KeyboardSessionTests.swift`: `choose` collects; collector nil or throwing still returns the text and sets `.notSaving` once per session; familiarity shown on word suggestions; nothing else stored (FR-017, FR-018, FR-019, FR-024)
- [x] T018 [US2] Collect in `KeyboardSession.choose` through `KeyboardCollecting`; `VocabularyStore` conforms via a small adapter in `Kit/Keyboard/`
- [x] T019 [US2] Keyboard marks a newly collected word briefly (FR-017) in `Keyboard/KeyboardView.swift`
- [x] T020 [US2] `App/ToLearn/EntryDetailView.swift` and the To Learn list: keyboard examples show inserted text, reading, typed text, keyboard marker, date, no image; list refetches when the app becomes active (FR-021, FR-022)

## Phase 5: US4 (P4) Keyboard setup

- [x] T021 [US4] `App/Setup/SetupView.swift`: keyboard step (how to enable, why Full Access, nothing leaves the phone, link to Settings, complete when the keyboard is among the active input modes, reachable after setup) (FR-026)

- [x] T031 Owner decisions on suggestions: Apple's translation first, then up to five dictionary matches, all after the 1 s pause with one spinner; the meaning search, its frequencies and licence entry are kept (`CEDICTMeaningTests`, SC-002)

## Phase 5b: Keyboard feels right (device feedback)

- [x] T027 [US1] `KitTests/KeyboardSessionTests.swift`: a newer keystroke discards a stale translation and translation waits for the pause (SC-004, SC-010); then `KeyboardSession.refresh`
- [x] T028 [US1] `Keyboard/KeyboardView.swift`: split the suggestion bar from the key grid so a keystroke redraws only the bar; keys fire on touch-down; a spinner instead of "Translating…" (FR-006)
- [x] T029 [US1] `KitTests/KeyboardSettingsStoreTests.swift` (haptics default on, persists) then `KeyboardSettingsStore` in the group defaults (FR-027)
- [x] T030 [US1] Haptic tap and click sound on every key and suggestion tap in `Keyboard/`; a haptics toggle in `App/Setup/SetupView.swift`'s keyboard step (FR-027)

- [x] T032 [US1] Restyle `Keyboard/KeyboardView.swift` to match the system keyboard (FR-028): key colours and shadow for light and dark, 5 pt corners, 6 pt key gaps and 11 pt row gaps, the second row inset, preview bubble on letters, pressed colours, the suggestion bar with the typed text first and dividers
- [ ] T033 Run device check D15 against the system keyboard

## Phase 6: Polish

- [x] T022 Dead code: grep for what the change orphaned (`VocabularyStore.local`, the fallback comment in `AppServices`, unused parameters) and delete it
- [x] T023 `tools/spec_coverage.py`; `swift test`; build the app and the extension from the worktree
- [x] T024 Update `docs/backlog.md` (share-sheet entry no longer blocked) and `docs/vision.md` if they mention the block
- [x] T026 Constitution principle I amended (4.3.0, owner-approved): a keyboard sighting keeps the typed text and the inserted text
- [x] T027 [US1] `KeyboardLayout` (pages, rows, `#+=`/`123`/`ABC` switching) in LiteracyKit with tests; `KeyboardView` renders it (FR-003)
- [x] T034 [US1] Replace the bar's sideways scroll with an arrow that opens a list of all suggestions over the keys (FR-029)
- [ ] T025 Run the device checks D0–D13 in `quickstart.md` on the phone (open until run)

## Phase 7: Typing feel (FR-030–FR-038, SC-011–SC-014)

Measure first, then fix in this order; the hit-testing is pure logic and goes in LiteracyKit, test first.

- [x] T035 SC-012, SC-014: add `os_signpost` intervals in `Keyboard/` for touch down to redraw, `viewWillAppear` to first touchable keys, and pause to first suggestion; record the baseline in `research.md` before changing anything (the phone numbers come from D21).
- [x] T036 FR-030, FR-031, FR-032, SC-013: `KitTests/KeyHitTesterTests.swift`, then `Kit/Keyboard/KeyHitTester.swift`: from the key frames and a point, the nearest key with the gaps and screen-edge margins assigned to it; touches tracked by id with press, move (slide to a neighbour), lift and cancel; two overlapping touches stay independent and enter in landing order.
- [x] T037 FR-031, FR-032, FR-033: replace the per-key `DragGesture`s in `Keyboard/KeyboardView.swift` with one UIKit touch surface over the grid that reports touches to `KeyHitTester`; SwiftUI only draws the keys. Pressed state and bubble live in their own small observable read only by the key and `KeyPopup`, so a press rebuilds neither the grid nor the bar (remove `pressed` from `KeyboardView`'s state).
- [x] T038 FR-034: `KitTests` for shift state (single, caps lock, auto-shift from the field's capitalization setting), then the state in the kit and the key's look in `KeyboardView`.
- [x] T039 FR-035: delete repeat that accelerates, in the kit (timing as a pure function, tested), driven from the touch surface.
- [ ] T040 FR-036: `KeyboardViewController` builds the hosting controller once in `viewDidLoad` and only swaps the session on `viewWillAppear`; `KeyboardServices` loads the language, store and translator off the main thread and keeps one `AppleTranslator` per pair, calling `warmUp()` in the background.
- [x] T041 FR-037: `KeyboardSession.choose` returns the text at once; collection runs after it, and the "+N new" note and the FR-018 notice follow. Test in `KeyboardSessionTests` that the text is returned before a slow collector finishes.
- [x] T042 FR-038: the lookup and the splitting stop at the next key (check `Task.isCancelled`, no detached tasks that ignore cancellation); test that a stale lookup is cancelled and never publishes.
- [ ] T043 SC-013: a UI test that types 100 keys in a burst, and with two overlapping touches, into the composition on the simulator.
- [ ] T044 ⚑ Run device checks D20–D21 in `quickstart.md`; record results. Never mark one passed without running it.

## Dependencies

T035 → T036 → T037 → T038, T039. T040–T042 are independent of T036. T043 needs T037. T044 needs all. T003, T004 → T005. T007, T008 → T009 → T010 → T012–T014. T008 → T016 →
T017 → T018. T011 needs T005. T015 needs T011. T020 needs T018. T021 needs T011.

## Parallel

T003, T004, T007 touch different files. T021 can run beside Phase 4.

## Strategy

MVP is Phase 1–3 (the keyboard suggests and inserts), then Phase 4 (collection). Do T015 as soon as
T011 builds, because D1 decides whether sentence translation survives.
