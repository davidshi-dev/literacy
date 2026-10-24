# literacy

iOS app for learning to read a language (today Simplified Chinese). Captured text is translated
on-device and every word is collected into a "To Learn" list. The rules that win over everything
else are in `.specify/memory/constitution.md`. Read it before planning anything.

## Layout

- `specs/NNN-name/`: one folder per feature (Spec Kit): `spec.md`, `plan.md`, `tasks.md`,
  `research.md`, `data-model.md`, `contracts/`, `quickstart.md` (only the phone-only checks, advisory).
- `Packages/LiteracyKit/`: all domain logic (recognition pipeline, segmentation, dictionary,
  vocabulary, telemetry). No UI code. Tested from the command line.
- `App/`: SwiftUI app target and App Intents. Kept thin; it calls LiteracyKit (see below).
- `project.yml`: XcodeGen source of truth. `literacy.xcodeproj` is generated and gitignored.
- `tools/`: `test.sh` (every automated check), dictionary build (`build_dict.py`), device pulls
  (`pull_feedback.sh`, `pull_telemetry.sh`), on-device UI test runs (`device_probe.sh`).
- `.claude/agents/`: the `orchestrator` (run with `claude --agent orchestrator`, then `/loop tick`), which takes
  work from specs and GitHub issues; `spec-worker`; `spec-reviewer`; and `quality-reviewer` (weekly security and
  code-quality review, findings filed as `review` issues). Orchestrator state is `.orchestrator/board.md`
  (gitignored) and the pinned "Orchestrator digest" issue.
- `docs/vision.md`: long-term direction (gather, learn, monetise). Not a spec.
- Bugs and ideas are GitHub issues. `docs/LICENSES.md`: every bundled dataset and
  dependency.

## Build & test

```sh
cd Packages/LiteracyKit && swift test        # core tests, no device
xcodegen generate                              # from the repo root, after editing project.yml
xcodebuild -scheme Literacy -destination 'generic/platform=iOS' -derivedDataPath build build
tools/test.sh                                 # unit + every simulator flow (docs/testing.md); also: unit | keyboard | sim
```

- Work in a git worktree per spec, named after the spec folder (e.g. `.worktrees/004-keyboard-translate-and-capture`).
  Its first test run builds it; link whatever that shows missing.
- The on-device store holds the owner's real data, so a schema change needs a migration. No
  backup is needed before installing.
- Never commit `backlog/inbox/` or `Tests/.../Fixtures/reference/`. They can contain private
  screens.

## Spec-driven development

Follow the Spec Kit flow with the `speckit-*` skills. Don't skip steps:

1. `/speckit-specify`, then `/speckit-clarify` if anything is ambiguous. **The owner approves the
   spec before any code is written.**
2. `/speckit-plan`. The plan includes a Constitution Check.
3. `/speckit-tasks`, then `/speckit-analyze` to check spec, plan and tasks agree.
4. `/speckit-implement`. Write LiteracyKit code test-first. Tick tasks off in `tasks.md` as you
   go.
5. A feature is done when its unit tests and the simulator flows it affects pass through `tools/test.sh`, with
   every behaviour covered by one of them (`docs/testing.md`; the merge gate runs the affected classes, the whole
   suite runs weekly on main). Nothing needs the phone. What the simulator
   lacks (Apple Translation, voices, the Action button) is stood in for behind its protocol
   (`App/Testing/UITestProfile.swift`); a new behaviour that needs a new stand-in adds it. Phone notes in
   a quickstart are advisory: report them as open, never as passed unless the owner ran them.

Behaviour changes go into a spec first, then the code. Don't let code drift from its spec.

### Writing specs

The spec-writing rules live in the `speckit-specify` skill ("Project Spec Style"). Follow them
whenever you write or edit a spec, whether or not you run the skill. `speckit-clarify` and
`speckit-analyze` enforce the same rules, and `tools/spec_coverage.py` lists stories no
check covers and any story still unmet.

## How to work (Karpathy principles)

1. **Think before coding.** State your assumptions. If a request can be read two ways, ask; don't
   pick one silently. If a simpler approach exists, say so.
2. **Simplicity first.** Write the minimum code that meets the spec. No speculative features,
   configuration or abstractions. Constitution V (YAGNI) applies. **Never hardcode a fix**: no hand
   list of words, readings, weights or screens and no constant tuned for one case. Fix the cause at its
   source (the data, its build, the model, the rule); if that is too big, ask.
3. **Surgical changes.** Every changed line should trace back to the task. Don't reformat,
   refactor or "improve" nearby code. Match the existing style. Mention unrelated problems rather
   than fixing them. The exception is dead code and duplicated behaviour: delete or merge those
   whenever you find them (see below).
4. **Goal-driven execution.** Turn each task into a check you can run (a failing test first, then
   make it pass) and keep going until it passes. Report results as they are: failing tests,
   skipped steps and open checks included.

## Bounded runs

Nothing waits forever and nothing runs for more than 30 minutes. This binds every script, test, launch
argument and command you write or start.

- Every loop, poll and wait has a timeout and fails with a message when it passes. No `while true`, no
  unbounded `sleep` loops, no `wait` on a process nothing will stop.
- Every script has an overall deadline (`tools/test.sh` stops itself at 30 minutes; each simulator group at
  10). macOS has no `timeout`: use the `bounded` helper (`tools/bounded.sh`).
- Every UI test has its own time allowance, well under the 5-minute cap `tools/test.sh` sets. A flow that needs
  more is split, or its repeated steps are made cheaper (don't query the screen between steps you don't assert).
- Run anything that may take more than a couple of minutes in the background with a bound, and say what it is
  waiting for. Don't re-run a slow suite to learn one thing: read the log or the failure artifacts first.
- Test-only code in the app (`App/Testing/`) obeys the same rule: its waits are bounded.

## Phone-only bugs

When only the phone shows a bug, reproduce it by script before changing code, and never ask the owner to collect
logs, screenshots or settings: `tools/device_probe.sh` builds, installs (with the owner's yes), runs an on-device UI
test that drives the repro, keeps its screenshots and pulls the App Group log. The owner only connects and unlocks.
- A diagnostic build logs a build tag; read a run only when its log shows that tag.
- Before blaming iOS, reproduce it with a bare extension that has none of our code.
- One hypothesis per run, and the run must reach the case it tests (check the log), or it says nothing.

## Performance and UX come first

Speed and feel are requirements, not polish. The capture is triggered from the Action button and
the owner is waiting on a screen they want to keep reading. Apply this to every feature.

- **Time to first useful pixel.** Show what is known as soon as it is known (recognized text before
  translations, the first page before the rest), then fill in. Never gate the first render on work
  that only later steps need.
- **The main actor is for UI.** No SwiftData fetch loops, image encoding, segmentation, dictionary
  lookups or file scans on it. Batch store queries (one query per capture, not one per word) and
  do heavy work off the main actor.
- **A `@ModelActor` runs a job on the thread that enqueues it.** Awaiting it from the main actor runs its fetches on
  the main thread. Call it through a detached task (`VocabularyStore.offMain`) and test that no job ran on main.
- **Bound the work.** Limit concurrency (Vision requests, crops), coalesce redraws, and don't
  resend whole arrays per update. Anything that grows with the list (occasions, crops, telemetry
  files) needs an index, a cap or a cleanup, and must not slow the capture path.
- **Never lose what the owner already sees.** An error after passages are shown adds a banner; it
  doesn't replace the screen. A partial result is shown as partial, not silently left blank.
- **Every feature states a latency budget** in its spec (a target in the story it belongs to). A unit test holds the
  shape of it (off the main actor, bounded, streamed) and the debug timings line shows the number on the
  phone. Say so when the number is unmeasured on the phone.
- **UX checks before done:** readable at default and large Dynamic Type (the flows run the
  accessibility audit), VoiceOver labels on every control, each destructive action can be undone or
  confirmed, a disabled control says why, and the list stays useful as it grows (triage actions,
  counts that match what is shown).
- **Measure, don't guess.** Keep an expensive step (like a second recognition pass) only while
  telemetry shows it earns its time; record what it cost and what it changed.

## Modular, reusable code

- **One implementation per behaviour.** When a second caller needs something that already exists
  (a second way to show a capture, a second trigger, a second language), reuse or extract it.
  Never copy it. Example: the full-screen overlay and the card over the source app both drive
  `CaptureSession`. Neither runs the pipeline, collection or telemetry itself.
- **Logic lives in LiteracyKit behind a small public API. Screens and intents are adapters.** They
  create a kit object, start it, and render its state. If an `App/` type is more than wiring and
  layout, move the logic into the kit and test it there.
- **Each type has one job**, and gets its collaborators (store, pipeline, telemetry writer) through
  its initializer, not by reaching for singletons. That keeps it testable with the fakes in
  `Tests/LiteracyKitTests`. Singletons such as `AppServices.shared` are only for the app's wiring.
- **Delete dead code immediately, and be aggressive about it.** Code, tests, fixtures, resources,
  settings, scripts and docs with no live caller are removed in the same change that orphans them,
  or the moment you notice them. Don't keep something "in case", for a migration that has run, for
  a channel or language nobody has built, or behind a flag nobody sets; git history is the
  archive. Before finishing any change, grep for what it left unused (a type, a parameter, a
  test, a fixture, a `Package.swift` resource, a script) and delete it. When a spec drops a
  requirement, delete the code and tests that served it.
- **Merge similar implementations.** Two types, functions, screens or tests that do nearly the same
  thing become one, with the difference as a parameter or a small protocol. Look for this whenever
  you add code that resembles existing code, and whenever you touch code that looks like a copy.
  Merging is part of the task, not an unrelated refactor.
- **Extract when the second use arrives, not before.** This works with "Simplicity first": no
  abstractions for callers that don't exist. But once a second one exists, duplication isn't an
  option. Making the shared piece is part of that task, not an unrelated refactor.

## Conventions

- Use system frameworks over third-party code. Any dependency needs a written reason in the plan
  and a licence entry in `docs/LICENSES.md`.
- Keep language-specific behaviour (Han, pinyin, CC-CEDICT, `zh-Hans`) behind the learning-language
  layer in LiteracyKit, never in the pipeline or screens (005-language-selection, story 3).
- Privacy follows the constitution (principle I): full screenshots are never persisted and capture
  processing stays on-device. Bug reports and telemetry are planned to go to the owner's own
  server and are filed as issues in the private repo (006-error-and-feature-reports, 007-telemetry-logging).
- The `tools/pull_*.sh` scripts are stopgaps until that server exists. Keep them working, but don't
  polish them.
