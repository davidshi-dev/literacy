# Testing

Every behaviour is checked without the phone. `swift test` and the affected `tools/test.sh` classes passing is what "done" means for a change; `tools/test.sh all` runs weekly on main.
Checks that need the phone are advisory (see the end); they never gate a feature.

## Commands

Simulator builds never carry the install key or the live server URL (`Config/App.xcconfig` blanks them for `iphonesimulator`), and `tools/test.sh` refuses to run any flow if the built app or an extension still does. The flows talk to `UITestServer`.

```sh
tools/test.sh            # = all: unit and server beside the simulator classes
tools/test.sh unit       # LiteracyKit's tests, then the latency-budget tests alone; ~60 s; a failing run ends with each failing test marked known or new
tools/test.sh keyboard   # the keyboard's flows in the app's test host
tools/test.sh sim        # capture, list, speech, language flows, then the stored-image and telemetry scans
tools/test.sh server     # the Worker's tests (007-telemetry-logging): vitest in Miniflare, no network, ~11 s
tools/test.sh keyboard KeyboardFlowsUITests/testBurst   # one test, or one class
tools/test.sh sim "ClassA ClassB/testX"                  # several: ONE quoted argument (more arguments exit 2, nothing runs); each class is its own group with its own 600 s limit, on its own leased simulator while leases are free, else one after another (the 30-minute script limit still holds); a class named only by tests keeps those tests together
```

Measured on the owner's Mac (10 cores), serial: unit about 60 s, server about 11 s, `CaptureFlowsUITests` about 257 s and `CaptureWordFlowsUITests` about 311 s (two classes so neither nears the 600 s group deadline). `CaptureBehaviourFlowsUITests` about 161 s and `CaptureReportFlowsUITests` about 335 s, `PracticeFlowsUITests` about 241 s and `PracticeSentenceFlowsUITests` about 245 s: the same split for the same reason (each pair was 481-519 s as one class). The base simulator takes about 70 s once per fingerprint; a clone 3 s. The queue spreads the classes over
the three simulators, with unit and server beside them. `tools/test_sim_tooling.py` (run by `tools/test.sh unit`) holds the
queue, lease, clone, drift, pruning, shutdown and cache logic against a stub `xcrun` and `xcodebuild`; no simulator.

A UI test that passed is not run again on the same code. `tools/test.sh sim`/`keyboard` records each passed test under a hash of
`App/`, `Keyboard/`, `Share/`, `Packages/`, `UITests/`, `project.yml`, `Config/` (not `Server.xcconfig`, which only some checkouts have) and `tools/test.sh` (the working tree, so uncommitted edits
count; docs, specs and `.claude` do not) in `/tmp/literacy-test-cache/<hash>/`, shared by every worktree and deleted after a week.
A later run names the tests it skips (`-skip-testing`); failed tests are never recorded, so they always run again. When every requested
test is recorded, nothing is built and no simulator is leased. A group with stored-image and telemetry scans (capture, viewing)
records its tests only when it ran in full and the scans passed, and skips nothing unless all of it is recorded; picking its tests by
name runs no scans and records nothing, and says so. Other groups record per test.
`TEST_FORCE=1 tools/test.sh sim ...` ignores the records.

## Simulators

Every simulator run uses three pool simulators, "literacy sim 1" to "literacy sim 3", and nothing else (`SIM_NAME` changes the
base name). They are clones of one base simulator, "literacy sim base", which `tools/test.sh` prepares once per fingerprint: the
plists and entitlements of the app, keyboard and share extension, the iOS runtime, the setup steps in `make_base` and
`UITests/SimSetupUITests`. Preparing it (about 70 s) installs the app, sets English, then adds the keyboard and gives it Full
Access by driving the real Settings app (General, Keyboard, Keyboards; `SimSetupUITests`, run only by the script). A clone shows
the keyboard with Full Access on from its first boot, and `xcodebuild` installing a newer build over it keeps both.
Any other simulator called "literacy sim" or "literacy sim N" with N above three (older runs made seven, and a plain-named one
for the keyboard) is deleted unless a live lease holds it. A pool simulator is never prepared in place: when its stamp (`/tmp/literacy-sim-state`) differs from the fingerprint, or it is
missing, it is deleted and cloned again (about 3 s, 1.3 GB each); only the run that holds its lease does that.

A pool simulator is leased machine-wide (every worktree shares `/tmp/literacy-sim-locks`; one directory per simulator
holding the owner's pid; a dead owner's lease is taken over), so there are never more than three in use. A run waits up to
20 minutes for a free one, and a simulator is shut down when its lease is released. Several agents can therefore run
`tools/test.sh` at once without exhausting memory.
Workers start only while the kernel says memory is fine: `sysctl kern.memorystatus_vm_pressure_level` is 1 (normal), 2
(warn) or 4 (critical). Free memory is no guide, because macOS holds it near 30% by compressing. The first worker always
starts. Each further one starts only while the level is normal, and only once the last has its first test running (so the
level shows that simulator's boot). When the level is not normal, the newest worker takes no more classes and its
simulator shuts down when its class ends; once the level is normal again a later class may start a new worker. The run
has no memory number of its own. It prints how many simulators ran and why, for example `simulators: 2 of 3: pressure
reached warn at 13:06:21, simulator 3 not started, simulator 2 retired`. `tools/test_sim_tooling.py` proves it with a
stubbed `sysctl` and `simctl`. Under sustained warn, simulators retire newest first, down to the first one, and an unreadable level counts as normal.
`sim` and `keyboard` refuse to start (exit 1, one line naming the holder's pid and command) while another `tools/test.sh`
holds a lease, so only one such run uses the simulators at a time; `SIM_SHARE=1` overrides it. `unit`, and the no-argument and
`all` runs, are not refused.

The UI classes are a queue: one job per class, longest first (the class's last full run, else 25 s a test), taken by one worker
per leased simulator. The scale group runs alone after the queue. Each test still launches the app once. In `all`, unit and
server run beside the classes from the moment the build is done (the latency-budget pass waits until they are done).

A group's result is read from `xcodebuild`'s own end-of-run summary (`** TEST EXECUTE SUCCEEDED **`, no `Failing tests:`), not the suite line, which after a relaunch following a timeout or crash says "passed" for the relaunch alone. `xcodebuild` runs with `-collect-test-diagnostics never` (its failure diagnostics stage the simulator's crash reports and leave it silent for over 30 s, which got it stopped before the bundle was written). It is stopped 2 s after that summary, which comes after the result bundle is written, so a failing run keeps its failure screenshots. If no summary comes, it is stopped 30 s after the suite line and the run fails with a note in its log.

## Layers, fastest first

| Layer | Catches | Runs |
|---|---|---|
| Unit (`Packages/LiteracyKit`, Swift Testing) | Domain logic, the pipeline with fakes, the keyboard's controller and engine, store and migration, speech and translation state machines, time and size budgets | `tools/test.sh unit` |
| Capture flows (`UITests/CaptureFlowsUITests`) | The real app screens end to end: a drawn Chinese screen is recognized by Vision, translated by the UI-test translator, collected and listed; About and the Licences screen opening, each audited (the credits and licence names are a kit unit test, `SimplifiedChineseTests`); a missing pack; a failing engine; a very long translation at the largest text size (the normal and grown box layouts are `PassageOverlayLayoutTests`); the accessibility audits at the largest text size (capture and To Learn). The stored-image and telemetry scans run after this class | `tools/test.sh sim` |
| Word flows (`UITests/CaptureWordFlowsUITests`) | The word flows split from the class above: the word sheet (merge, split), familiarity from a row, the Learned list (fully familiar words, opened from To Learn, searched, opened, lowered back), the level filter and search field wiring (sort, filter and match results are `VocabularyQueryTests`), a word's detail, level and deletion, and speaking words and sentences with and without a voice | `tools/test.sh sim` |
| Character breakdown (`UITests/CharacterBreakdownFlowsUITests`) | 022 Story 1: a wrong practice answer shows the word's breakdown, the word sheet shows breakdowns and "No breakdown known", a repeated character shows twice, the card is audited at the largest size (in the same test as the wrong answer); Story 2: the line, then the hook (passing, failed check; refusal and unavailable model in the kit tests), new hook, edit, a blank edit not saved, VoiceOver labels, all at the largest size and audited; word detail: Characters above Seen, the word menu does not move, the hook opens on "Show memory hook" | `tools/test.sh sim` |
| Behaviour flows (`UITests/CaptureBehaviourFlowsUITests`) | What a capture does and what the owner sees when something goes wrong or is held back: the intent, a changed re-read, merge and split while collecting, a sighting shows its sentence, reading and translation, and hides its crop, origin and date, setup's pack step, a failing engine, an unreadable list, reading order, triage | `tools/test.sh sim` |
| Report flows (`UITests/CaptureReportFlowsUITests`) | The report flows split from the class above: a word report from the detail and from the capture's word sheet (one or several words), the report sheet's accessibility audit | `tools/test.sh sim` |
| Delete flows (`UITests/CaptureDeleteFlowsUITests`) | The delete flows split from the same class: swipe to delete and a filtered row that stays, deleting a sentence or a passage, 5 deletes in a row | `tools/test.sh sim` |
| Card flows (`UITests/CaptureCardFlowsUITests`) | The overlay opened from the card's "Open in literacy" (stood in for by `-uitest-card-open`) has no close button; other overlays keep theirs; after the source app was in front it opens To Learn (collected word listed once), while another overlay survives the same round trip | `tools/test.sh sim` |
| Practice flows (`UITests/PracticeFlowsUITests`) | Practice on a seeded list: two taps to the first card, read, write and choose cards, a read card's sentence and its translation, I know this with undo, Don't know, the settings' last card kind (the rule is in the kit tests) and the four sentence kinds, a wrong reading shows the right one (in the summary test), the accessibility audit at the largest text size, speech on a card, the To Learn start-level picker setting the next card (024) | `tools/test.sh sim` |
| Practice sentence flows (`UITests/PracticeSentenceFlowsUITests`) | The practice flows split from the class above: the Hint control on each card kind (shown once on write and choose, swapped on read, disabled with its reason), a read card's sentence deleted or reported, a hint's sentence hidden, the sentence cards (write, reading aid, translate, no model), fill the gap right and wrong | `tools/test.sh sim` |
| Conversation flows (`UITests/ConversationFlowsUITests`) | A scripted talk from the Talk button in Practice: the tutor's text hidden until Show text, typing with the microphone open, Slower, a spoken reply, a spoken command shown as done and its undo (013) | `tools/test.sh sim` |
| Progress flows (`UITests/ProgressFlowsUITests`) | The overview block at the top of Practice (this week's new words, moved up, percent right, or none), opening the progress screen, its numbers matching `-uitest-seed-progress` (a year of dated sightings and this week's answers), no-practice edge case, the accessibility audit at the largest text size (020) | `tools/test.sh sim` |
| App gate flows (`UITests/GateFlowsUITests`) | Setup's permission (asked, refused and asked again), the chosen apps with their next cards, the allowed time and the lockout; the blocking screen on its stand-in (five wrong answers locking it with the time they end, a wrong answer not counted, Yes and No in 1 tap, 5 right answers lifting the block, the next open needing 10, the time ending blocking again, a failed lift saying so and the retry opening the app); the progress screen showing the gates passed and cards answered today and this week; the accessibility audit at the largest text size | `tools/test.sh sim` |
| Alarm flows (`UITests/AlarmFlowsUITests`) | Setting an alarm and its next ring time, a refused permission's notice, the list locking a pending alarm with the reason; the cards showing on a ring, on a plain opening with a challenge unmet (launch and back to the front) and on Stop with its extra card, the Hint on an alarm card and a hinted right answer counting; the accessibility audit at the largest text size | `tools/test.sh sim` |
| Word of the hour flows (`UITests/WordOfTheHourFlowsUITests`) | A seeded schedule's due words are in the list the first time it opens (collection before the list); the widget's link opens the word's detail with its example sentence and a speak control; setup has the waking-hours and words-per-month rows and the last-hour menu offers no hour before the first; the widget gallery draws the lock-screen and home layouts at default and the largest text size, passing the accessibility audit, the lock layout as a square word with the reading and meaning beside it (word and meaning when there is no reading) | `tools/test.sh sim` |
| Scale flows (`UITests/CaptureScaleFlowsUITests`) | Timings against the stand-in translator (a 70-passage capture collected within 1 s of the view); run alone, after the other groups | `tools/test.sh sim` |
| Stall check (`tools/test.sh`, `stall_check`) | The longest main-thread stall while a 70-passage capture runs, on the app launched without XCUITest ("Stall check" below) | `tools/test.sh sim` (after the scale group); `tools/test.sh sim stall` alone |
| Language flows (`UITests/LanguagesUITests`) | A phone set to Chinese, picking the native language | `tools/test.sh sim` |
| Keyboard flows (`UITests/KeyboardFlowsUITests`, `KeyboardTouchUITests`) | What the user does on the keyboard, in a real keyboard extension process: typing, choosing, long press, the list, hold space, search, appearing again, a 100-key burst, two fingers at once | `tools/test.sh keyboard` |
| Phone probes (`UITests/KeyboardHeightProbeUITests`) | Only what the phone does and the simulator doesn't: the iOS 26 space above the keyboard (spec 004 R29). Skipped on the simulator; screenshots in the result bundle | `tools/device_probe.sh` (with the owner's yes to install; the app ignores the data-resetting launch flags off a simulator) |

The backtest (`BacktestTests.runsEveryPulledReport`, unit; 008 Stories 1 and 3) first copies the server's missing word reports into `backlog/inbox/` (`ReportDownloadTests`, with a `URLProtocol` stub server in the test target).

## What the phone gave us, and what stands in for it

A device check exists because some OS service doesn't run in tests. Each one is put behind a protocol the code
already depends on, and the app's DEBUG builds can swap in a stand-in (`App/Testing/UITestProfile.swift`, chosen by
launch arguments). Screens, pipeline and collection run exactly as on the phone; only the OS service is replaced.

| The phone provides | Stand-in | Launch argument | Tested in |
|---|---|---|---|
| Apple Translation and its language packs (not available on the simulator) | `FakeTranslator`: `installed`, `missing` (pack not downloaded), `failing` | `-uitest-translator <mode>` | capture flows; unit tests use the `PassageTranslating` fakes |
| The list of translatable languages | `FakeCatalog` | `-uitest-catalog on` | language flows |
| Speech and its voices | `FakeSynthesizer`: voice `present` or `absent`; it records each request (text, language, time), counts voice lookups and knows whether it is speaking in `SpeechRecorder`, which the flows read through the `-uitest-probes` view (`speech-requests`, `speech-asked-at`, `voice-lookups`, `speech-active`) | `-uitest-voice <present\|absent>` | capture flows; practice flows; `SpeakerTests` |
| The camera (`AVCaptureSession`) | `FixtureCamera` hands over the photo at a path (any EXIF orientation) and records the zoom and focus point of each; the preview is blank. `-uitest-camera-access denied` is a refused permission | `-uitest-camera <path>` | viewing flows |
| The system alarm service (AlarmKit: permission, ringing through silent mode) | `FakeAlarmScheduler`: schedules nothing; `on` allowed, `refused` a refused permission, `failing` refuses the first alarm it is asked to set, `ring` also presses Answer on a seeded alarm at launch (its challenge pending), `pending` adds one whose challenge is already pending and opens the app plainly, `stop` runs the Stop intent on one at launch (the alert tap then opens the cards), `missed` is `pending` with a held ring that sounded unseen (5 cards added), `unregistered` silently drops the first alarm it is asked to set (a warning row with its fix), `permission-off` reports alarms and notifications not allowed while setting them; a follow-up due within 15 s (a test ring) rings by itself, and `FakeAlarmNotifier` sends no notification; every `-uitest-` launch first clears the alarms, the pending challenge and the ring history in the app group's defaults, so a flow that left a challenge unmet doesn't open it over the next | `-uitest-alarm <on\|refused\|failing\|unregistered\|permission-off\|ring\|pending\|stop\|missed>` | alarm flows |
| The system's local notifications (the daily talk reminder: permission, delivery, tap) | `FakeNudgeScheduler`: schedules nothing; `on` allowed, `refused` a refused permission, `tap` also acts as if the reminder was tapped at launch (Talk opens) | `-uitest-nudge <on\|refused\|tap>` | conversation flows |
| The phone's Screen Time permission (Family Controls; not on the simulator) | `FakeGateAuthorization`: `on` already allowed, `ask` not asked yet and the ask is allowed, `refused` the first ask is refused (notice, then Ask again is allowed), `unlock-failing` allowed with a blocker whose first lift fails. Every `-uitest-gate` launch clears the gate's apps, counts, tallies and allowed time, and a gate flow never refills the fixed deck | `-uitest-gate <on\|ask\|refused\|unlock-failing>` | app gate flows (016, `GateFlowsUITests`) |
| The system's app picker and blocking (ManagedSettings, DeviceActivity) | `RecordingGateBlocker`: "Choose apps" gates two fixed apps (`Test app one`, `Test app two`) and shields them; it records each lift (`app:minutes`, element `gate-lifts`) and shields nothing for real | `-uitest-gate` (`unlock-failing`: the first lift throws, so the unlock fails and the retry works) | app gate flows |
| The blocking screen and its allowed time ending | `GateTestShield` (setup, "Test shield: <app>"): draws `GateShieldContent`, Yes and No taps go to `Gate.tap`; "Allowed time ends" (`gate-time-ends`) is the monitor's call (`GateBlocking.timeUp`: the kit closes the app, then it is shielded). The deck is 30 fixed cards (word `词i`, right meaning `meaning i`; even cards show it, odd ones show `other i`) | `-uitest-gate` | app gate flows |
| The Open Camera Shortcut | `OpenCameraIntent.perform` runs at launch (after 4 s with the probes) and from a button `open-camera-intent` | `-uitest-intent open-camera` | viewing flows |
| A screenshot capture started from a tap, for timing | button `present-capture` shows the image at a path | `-uitest-present <path>` | viewing flows |
| The share sheet of Photos, Files or Notes | the app opens the system share sheet on a file or text so the real share extension runs; the stand-ins reach the extension through the app group's defaults. `host-store-file` reports whether the group store exists | `-uitest-share-host`, `-uitest-share-kind`, `-uitest-share-path`, `-uitest-store hidden\|restore` | viewing flows |
| A screenshot from the Action button | the image a flow draws, passed as `LITERACY_DEBUG_CAPTURE`; the intent itself is called in code | environment variable | capture flows |
| First run | forgets that setup completed (every other flow starts with setup done) | `-uitest-fresh-setup` | capture flows |
| A picture-like outline, which a clean drawn screen never produces | `FirstPassageRejected`: the first recognized passage is rejected as picture-like | `-uitest-pictures first` | behaviour flows |
| An engine that works, then errors | `FakeTranslator` fails once it has been asked for n passages | `-uitest-fail-after <n>` | behaviour flows |
| A slow engine | `FakeTranslator` takes n ms per passage instead of 30 | `-uitest-translation-delay <n>` | behaviour flows |
| A translation too long even at the floor size | `FakeTranslator` appends a much longer sentence, so a box grows, shrinks to 11 pt and truncates | `-uitest-very-long-translation` | `CaptureFlowsUITests` |
| The scene reports no status bar (a trigger cold-launches the app) | the scene saves no status-bar height; a capture uses the one an earlier launch saved | `-uitest-no-scene-status-bar` | `CaptureFlowsUITests` |
| The second read, which on a drawn screen rarely changes anything | `ChangingRereadRecognizer`: the first kept passage's text reversed | `-uitest-reread changes` | behaviour flows |
| The Shortcut running the intent | the debug capture is handed to `TranslateScreenshotIntent.perform` | `-uitest-intent translate-screen` | behaviour flows |
| Collection timing | `CollectionGate`: skipped, or held back | `-uitest-no-collect`, `-uitest-collect-delay <ms>` | behaviour and scale flows |
| A practice session's card kinds | the kinds practice asks, and all three at every other UI-test launch (the choice lives in the app's defaults and would leak between flows) | `-uitest-practice-kinds <kind,kind>` | practice flows (`test13`-`test16`); the alarm flows only rely on the reset, their card kinds are fixed in `AlarmChallenge.configuration` |
| The phone's on-device language model writing a character's memory hook (022) | `UITestTextGenerator`: `passing` (names each part with a listed meaning, so the check passes), `failcheck` (names none: both tries fail), `refused`, `unavailable`; `-uitest-hook-delay <ms>` delays the answer (past 3 s the hook times out) | `-uitest-hook <mode>`, `-uitest-hook-delay <ms>` | character breakdown flows (`test06`-`test09`, `test11`); kit tests use `HookWriterTests.Fake` |
| The phone's on-device language model (Apple Intelligence: not on the simulator) | `UITestSentenceCommenter`: `available` answers at once, `slow` after `-uitest-comment-delay <ms>` (1500), `unavailable-<deviceNotEligible\|notEnabled\|notReady\|languageUnsupported>`, `failing`; a sentence holding the word is judged right. `-uitest-seed-level 2` with `-uitest-seed-sentence YES` seeds 天气 at familiarity 2 with one translated good sentence. With `-uitest-probes` the one-point `comment-ms` carries the milliseconds from submitting to the comment | `-uitest-commenter <mode>`, `-uitest-comment-delay <ms>`, `-uitest-seed-level <n>` | practice flows (`test19`-`test22`); kit tests use `FakeSentenceCommenter` |
| The conversation tutor's model and the microphone (not on the simulator) | `FakeTutorModel` (opening, reply, show text, slower, replies) and `FakeSpeechListener` (`spoken`: 我很好 then "show text"; `typed`: silence; `refused`: silence, the microphone permission refused). The tutor's lines are not spoken and no permission is asked (the stand-in synthesizer takes 20 s) | `-uitest-talk spoken\|typed\|refused` | conversation flows; kit tests use the same fakes |
| A large list | the list seeded with n words, each with one reading ("cè shì", meaning "test meaning N") and one sighting | `-uitest-seed <n>` | scale and practice flows |
| A read card's sentence: the seeded "passage N" are not good sentences | the list replaced by one word (天气) met in a two-sentence sighting whose first sentence is a good example and has no stored translation; its translation comes from `FakeTextTranslator` (`EN: <text>`, following `-uitest-translator`) | `-uitest-seed-sentence YES`, `-uitest-translator installed`; `PAIR` adds a second word (公园) to the same sighting | practice flows (`test06`); word report picking (`test18`, `test19`) |
| A placed widget (the simulator cannot place one) | the schedule file holds three due, uncollected words (天气 with an example sentence, 朋友, 学习) and the list holds nothing else; every `-uitest-` launch starts with no schedule. `-uitest-word-open YES` hands the app the first word's widget link, as a tap on the widget does. `-uitest-word-widget YES` shows `WordWidgetGallery`: the widgets' own views (`WordWidgetView`, compiled into the app in DEBUG) at 160 x 72 and 329 x 155 | `-uitest-word-seed YES`, `-uitest-word-open YES`, `-uitest-word-widget YES` | word of the hour flows |
| A list that can't be opened | the first opening fails, Retry succeeds; the file is never touched | `-uitest-store unreadable` | behaviour flows |
| Setup's language-pack check | `UITestProfile.packCheck` follows `-uitest-translator` | `-uitest-translator <mode>` | behaviour flows |
| Numbers a flow reads (main-thread stall, passages asked of the engine, what speech was asked for; the capture's timings as exact ms) | one-point elements `stall-meter`, `stall-reset`, `sighting-origins` (each stored sighting's text and origin, since the detail hides the origin), `engine-passages`, `speech-requests`, `speech-asked-at`, `voice-lookups`, `speech-active`; `timings`. The stall meter also logs (subsystem `com.davidshi.literacy`, category `stall`): `stall N ms` for each stall over 50 ms, `stall meter reset, was N ms` when it restarts, and the capture's `figures …` | `-uitest-probes` | scale flows; the stall check |
| A phone set to Chinese | the app's own locale | `-AppleLanguages (zh-Hans)` | language flows |
| Another app's text field | the app's keyboard test host | `-keyboard-test-host` | keyboard flows |
| Time and size ("within 0.5 s", "no full screenshot", "no Han text in telemetry") | fake clocks and slow fakes in unit tests; a scan of the app's container after the capture flows | | unit; `tools/test.sh sim` |

**Adding a service** (say, the camera): add a protocol in LiteracyKit if there isn't one, make the system
implementation a thin adapter, add a stand-in in `UITestProfile`, and write the flow against the stand-in. The
thin adapter is the only code no automated check reaches.

## Where a new check goes

1. Logic with no screen: a Swift Testing test in LiteracyKit, fakes through the initializer.
2. A screen or a flow: a capture or language flow, with stand-ins from `UITestProfile`.
3. Typing, touch or the keyboard process: a keyboard flow.
4. A time budget: a unit test with a fake clock or a deliberately slow fake, asserting the work happens off the main
   actor, is bounded and streams; best-of-three for any wall-clock number so a busy machine doesn't fail it. A flow
   measures what the app adds against the stand-ins' fixed time ("Timing budgets" below); the phone's own numbers
   are advisory, and telemetry still carries them there.
5. Looks (Dynamic Type, hit regions, labels): `performAccessibilityAudit` on the screen at
   `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`.
6. Interruptions, permissions, appearance, location: `xcrun simctl privacy | ui appearance | location | push`, or
   post the notification in a unit test (an audio interruption is a `Notification`).

A check that has never failed proves little: break the behaviour once and see it fail.

## How the keyboard and capture flows work

- **The keyboard's host is the app itself** (`App/Testing/KeyboardTestHost.swift`, DEBUG, `-keyboard-test-host`):
  one text field that asks for this keyboard by its input mode, a Reset button, the field's text, and a button that
  counts the `keyboardSession` events the keyboard wrote to the group's telemetry (007 Story 7). Safari isn't
  used: its start page, focus changes and relaunches failed the first tests for reasons unrelated to the keyboard.
- **One launch per run.** `KeyboardHostTestCase` starts the app once and every test begins by pressing Reset, which
  replaces the field with a new one (the keyboard sees another document, as in the system). A test that needs a
  new process calls `relaunch()`. Waits are on conditions (an element, a frame that stopped moving), not sleeps.
- **Elements have identifiers** (`typed-line`, `meaning`, `host-field`) and keys are found by label; tests tap by
  coordinate, as a thumb would, after the keyboard finishes sliding up.
- **The capture flows share one install but each passes run alone**: a test seeds (`-uitest-seed`) or captures what
  it needs, and asserts about its own words. Every launch starts with an empty list and telemetry (next point). Stored translations are shown without the engine, so a
  test of a missing pack or a failing engine uses text no earlier test stored.
- **Every UI-test launch resets the app** (`UITestProfile.resetAll`, first in `AppServices.shared`, before anything reads
  state; any `-uitest-` argument or `-keyboard-test-host`, simulator only): the list, telemetry, reports and stand-in
  server files, and all of the app's and the App Group's defaults are cleared, so a test never depends on what ran before
  it and the simulator is not recycled. The reset moves the store, telemetry and reports into `Documents/UITestArchive/<launch number>` in place of deleting them, so the scans after a capture class (`scan_images`, `scan_container`) still read every test's files; `tools/test.sh` empties the archive when a class starts. `rime/user` stays with `tools/test.sh`. A launch that must find what the one
  before left (a relaunch, or a share after the list was filled) passes `-uitest-keep`, which skips the reset.
- **A passage that is one dictionary word shows its gloss, not the translator's text.** Tests for translated
  text use phrases that aren't dictionary words.
- **A failing flow leaves evidence** in `/tmp/literacy-keyboard-shots`: `FAILED-<test>.png` and `.txt` (every element
  on screen). Read the screenshot first.

## Known limits

- **Several worktrees can run `tools/test.sh` at once** on the three leased simulators ("Simulators" above), so two runs
  never share one. The scale group's timings are read with nothing else running in *this* run, not across worktrees:
  rerun it alone if a budget fails while another run was going.
- **The checks run on iOS 27 only**, on clones of one base simulator that has the keyboard enabled with Full Access
  ("Simulators" above). With a Chinese system language iOS adds Apple's own zh-Hans keyboard and ours is no longer
  offered, so the system language stays English. iOS 27 offers the extension to the host only once
  `AppleKeyboardsExpanded` is set, which the base setup does.
- **Sound.** A run is silent on the Mac. The simulator has no mute: its audio goes to the Mac's output and `simctl` has no
  volume setting. Speech is `FakeSynthesizer` and alarms are `FakeAlarmScheduler` in every flow that can start one
  (`-uitest-voice`, `-uitest-alarm`); the app plays no other sound. The one real sound is the keyboard's click
  (`playInputClick`, which follows Settings > Sounds > Keyboard Clicks), so the base setup turns that off
  (`com.apple.preferences.sounds` `keyboard-audio`) and the clones inherit it.
- **The To Learn list's text is clipped at the largest text size.** Found by the accessibility audit; the test
  expects the failure (not strict: it depends on which words the list holds); remove it when fixed.
- **The Tatoeba corpus is pinned** (`tools/corpus.lock`: sha256 and line count of the export the shipped keyboard files, pass
  lines and sentence bank were built from; Tatoeba serves only its latest export, so a fresh download is never the same).
  The weekly full run (`tools/test.sh`, `all`) is the guard of the corpus build: it checks `tools/.cache/corpora/cmn.tsv`
  against the lock (`python3 tools/rime_corpus.py`) and fails when the file is missing or differs, or when OpenCC cannot be
  installed, and `FitTests` and `ConverterTests` in `tools/test_rime_corpus.py` error. `tools/test.sh unit` (workers, reviewers,
  gates) turns only the two ABSENT cases into a skip (every worktree: `tools/.cache` is never linked; OpenCC is pip-installed
  into `tools/.cache/py`, which fails offline): those tests are skipped, the exit status is unaffected, and the summary says
  "corpus fit and OpenCC tests SKIPPED" with the reason (corpus missing, or OpenCC unavailable), so a unit report is not a pass
  of them. A present but different corpus fails every mode, even when OpenCC is also absent. To put the pinned export in place, copy (never link) `cmn.tsv` from a
  checkout that has it into `tools/.cache/corpora/` and run `python3 tools/rime_corpus.py` (it prints "corpus ready").
  `tools/test_corpus_gate.py` holds these rules (unit run, full run; missing, present, stale corpus; OpenCC) against `unit_main` with a stub `swift`.
  To change the corpus deliberately: replace `tools/.cache/corpora/cmn.tsv`, run `python3 tools/rime_corpus.py --write-lock`, then
  `build_rime_grammar.py`, `build_dict.py --sentence-line`, `build_sentences.py` and `build_rime_dict.py` (in that order), check
  `tools/test.sh unit`, and commit the lock and every rebuilt file together.
- A wall-clock budget in a unit test can still fail on a machine that is busy with other work: rerun alone first.
- Unit tests that assert a wall-clock budget (they use `bestTime`) have a name starting `latency`. `tools/test.sh unit`
  skips them in the parallel run and runs them in a second pass with `--no-parallel` (`swift test --no-parallel
  --filter /latency`), because under parallel load a 6 ms lookup took 34-50 ms. The pass fails if it matches no test.
  Name a new budget test `latency…`; budgets stay as written.

## Known failures on main

What fails on main today, so a worker or reviewer notes it instead of diagnosing it. Remove a line when its fix merges. `tools/test.sh unit` marks a failing test "known" when a bullet here names it as `Suite.test` (matched on the test name), so keep that form.

- `BacktestTests.runsEveryPulledReport`, only where `backlog/inbox/` has reports or `LITERACY_API_URL` and `LITERACY_OWNER_KEY` are set (unit; 008 Stories 1 and 3).
- Any UI flow hanging in XCTest's idle wait until the group deadline (#34).
- `tools/test.sh sim stall` (#155) at a machine load average above about 60 (122 ms at load 93 on this branch): the stall meter times, in wall-clock, from the background timer's question to the main thread's answer, so a main thread the OS has not scheduled counts as a stall (133-136 ms against the 200 ms limit at load 117-173, on main too). The wall time cannot tell that from the app's own work, and CPU time would miss real blocking, so the check is trusted only on a machine with a load average under about 30.
- In a whole keyboard-group run: `KeyboardTouchUITests/testBurst` losing keys in its first cycle, or a later keyboard flow finding Apple's zh-Hans keyboard instead of ours. Both pass alone (#144).

## Timing budgets

A spec's latency budget is checked on the simulator against what the app adds: the stand-in translator and
synthesizer take a fixed time (30 ms per passage; 20 s of speech), a flow measures from the trigger to the screen
state, and the stand-in's time is left out. The simulator runs on the Mac's CPU, so the number is not the phone's:
the budget bounds the app's own work (off the main actor, bounded, streamed), which is what a regression changes.
Relative budgets ("within 0.1 s of a build without collection", "no slower than the overlay") hold on any machine.
Apple's engine speed and the phone's chip are not ours to test and are only advisory phone notes.

## Stall check

XCUITest's accessibility work adds 60-200 ms to a main-thread stall, so a flow cannot hold the 200 ms budget of
001 Story 4 for a 70-passage capture (specs/001 `research.md` R6). `tools/test.sh` measures it on the app launched
directly instead. After the scale group (or alone: `tools/test.sh sim stall`) it leases a pool simulator and:

1. draws the 70-passage screen of `CaptureScaleFlowsUITests/test04` (`CaptureFixture.seventy`) with
   `UITests/StallFixtureUITests`, which only writes the image to `build/stall-fixture.png`;
2. installs the built app (its launch resets the data) and streams the app's `stall` log to `build/stall-log.txt`;
3. launches the app with `xcrun simctl launch` (no XCUITest) with the translator and arguments of `test04`
   (`-uitest-probes`) and `LITERACY_DEBUG_CAPTURE` set to the image. The capture opens four
   seconds after launch and the meter restarts as it does;
4. reads the log: the longest `stall N ms` after the restart is the capture's number, and a `figures` line with `collect=`
   proves it was shown and collected and ends the run, so it waits for that line (60 s at most) and not for a fixed
   time. It fails above 200 ms and when the log lacks the restart or the collection (a run that measured nothing must
   not pass). Every wait is bounded (polls for 60 s, the stream 100 s).

Direct-launch readings on 2026-11-08 (debug build, simulator): capture 56-79 ms over 20 runs on a quiet machine (the earlier 63-125 ms
readings were taken while another stall run loaded it; the check now holds every pool simulator while it runs, so no other run
has a simulator going).

A pass is kept in the passed-test cache under the code's hash, like a flow (`TEST_FORCE=1` runs it again). A launch that logs nothing means the app on the simulator is not the built one (the fixture run installs none, so the step
installs it). The result is in `build/stall-result.txt`.

## Stand-ins still to build

Each is a DEBUG-only launch argument (or a protocol seam with a
recording fake in unit tests) chosen by `UITestProfile`, like the ones in the table above.

| Stand-in | Used by |
|---|---|
| `-uitest-fullaccess on\|off`, `-keyboard-test-host-secure` (a secure field in the host) | 004 (Full Access step; secure field) |
| The keyboard's translator (`TextTranslating`) chosen by the same `-uitest-translator` | 004 (translation in the keyboard) |
| A haptic seam (`HapticFeedback`) with a recording fake | 004 (haptics) |
| `-uitest-reread delay`: the re-read returns late | 001, 008 and 009 (re-read changes) |
| `-uitest-card`, `-uitest-card-expiry <s>`: start the card with the drawn screen; shorten its expiry | 009 (every card flow) |

## Advisory phone notes

Some things only a person with the phone can judge: how typing feels, whether a haptic is pleasant, whether a
translation reads well, real-world recognition accuracy, speed on the phone's chip, memory in the keyboard process
against iOS's limit. Nothing in a quickstart requires them: each has a Unit or Sim check for the part the
app owns (a haptic is requested, a budget holds, a ceiling is not exceeded). What the owner saw on the phone is
kept in the spec's `quickstart.md` or in `research.md`, is never reported as a result of the check, and a bug found there
becomes a flow or a unit test that fails first.

017 (word of the hour), phone only: placing the lock-screen and home-screen widgets and seeing them draw at 160 x 72; the new
word within 5 minutes of the hour and the next control within 1 s; the widget extension's memory (linking LiteracyKit
took the extension from 0.30 MiB to 5.3 MiB on device, 10.5 MiB for both simulator slices; the limit is far above).

## Frameworks considered

| | Verdict |
|---|---|
| XCUITest + `simctl` | Used. Drives the real app and the real keyboard process. |
| `performAccessibilityAudit` (XCTest, iOS 17+) | Used for Dynamic Type, hit regions and element descriptions. |
| Swift Testing | Used for LiteracyKit. |
| [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing) (MIT) | Not yet. Would catch layout regressions (dead space, clipped text, corner fit) in a second; needs the keyboard's SwiftUI view moved out of the extension into a package target and references recorded on a pinned simulator. The next step if layout regressions keep slipping through. |
| `XCTHitchMetric`, `XCTMemoryMetric`, `XCTClockMetric` | Not yet. Useful for relative budgets (a scroll doesn't hitch more than last release); numbers from a Mac are not a phone's. |
| [KeyboardExtAX](https://github.com/Nikitosina/KeyboardExtAX) | Not needed while the host sees the keyboard's elements. |
| Maestro (YAML flows) | Not adopted: no advantage over XCUITest for a keyboard extension and a second tool to keep. |
