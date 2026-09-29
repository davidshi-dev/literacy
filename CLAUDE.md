# literacy

iOS app for learning to read a language (today Simplified Chinese). Captured text is translated
on-device and every word is collected into a "To Learn" list. The rules that win over everything
else are in `.specify/memory/constitution.md`. Read it before planning anything.

## Layout

- `specs/NNN-name/`: one folder per feature (Spec Kit): `spec.md`, `plan.md`, `tasks.md`,
  `research.md`, `data-model.md`, `contracts/`, `quickstart.md` (device checklist).
- `Packages/LiteracyKit/`: all domain logic (recognition pipeline, segmentation, dictionary,
  vocabulary, telemetry). No UI code. Tested from the command line.
- `App/`: SwiftUI app target and App Intents. Kept thin; it calls LiteracyKit (see below).
- `project.yml`: XcodeGen source of truth. `literacy.xcodeproj` is generated and gitignored.
- `tools/`: dictionary build (`build_dict.py`), device pulls (`pull_feedback.sh`,
  `pull_telemetry.sh`), `backlog.py`.
- `docs/vision.md`: long-term direction (gather, learn, monetise). Not a spec.
- `docs/backlog.md`: triaged bugs and ideas. `docs/LICENSES.md`: every bundled dataset and
  dependency.

## Build & test

```sh
cd Packages/LiteracyKit && swift test        # core tests, no device
xcodegen generate                              # from the repo root, after editing project.yml
xcodebuild -scheme Literacy -destination 'generic/platform=iOS' -derivedDataPath build build
```

- Work in a git worktree per spec, named after the spec folder (e.g. `.worktrees/004-keyboard-translate-and-capture`).
  Build there before changing anything.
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
5. A feature is done only when `swift test` passes **and** its quickstart device checklist has
   been run on the iPhone. Say which device checks are still open. Never claim they passed.

Behaviour changes go into a spec first, then the code. Don't let code drift from its spec.

### Writing specs

- **A spec says what and why, not how.** Describe what the user does and sees. Types, file paths,
  APIs and framework names belong in `plan.md`, `research.md` or `data-model.md`.
- **Keep specs platform-neutral.** Use generic terms such as "capture trigger", "system
  translation data", "sharing permission" or "the phone". When a platform mechanism must be named
  (Shortcuts, Action button, App Groups, Full Access, `devicectl`), put it in a
  `## Platform Notes (iOS)` section at the end of the spec. An Android port would then add its own
  `Platform Notes (Android)` section, not rewrite the spec.
- **Be concise.** Each requirement is one testable sentence. Don't restate other specs; reference
  them (`003 FR-004`). Every success criterion has a number or a yes/no check.
- **A spec must be enough to rebuild the feature** on another platform without reading the code.
  When a later spec amends it, update the Status line and the affected wording.
- **IDs are stable.** Never renumber or reuse FR/SC/story IDs; plans, tasks and commits refer to
  them. When a later spec changes behaviour, replace the old requirement with a one-line stub
  (`*Superseded by 003 FR-001.*`) and add an "Amended by" note to the old spec's Status line.
- Keep **Status** current: Draft → Approved → Implemented; device checklist open → Done.
- Record decisions the owner confirms in the spec, with their date.
- **One layout for every spec.** Title `# Spec NNN: Name`; a Status line (status, depends on,
  amends / amended by); 2-4 sentences of what and why; dated **Decisions**; `## User Stories`
  (one line of intent, then numbered Given/When/Then checks); `## Edge Cases`; `## Requirements`
  (FR-, grouped); `## Success Criteria` (SC-); `## Assumptions`; `## Platform Notes (iOS)`. No
  quoted requests, no "Independent Test" lines, no story-telling. Background, spike findings and
  measurements go in `research.md`.
- **Revisiting a spec.** Every FR and SC must be checked by a unit test, a device check in
  `quickstart.md` (which names the IDs it covers) or a task in `tasks.md`. Run
  `tools/spec_coverage.py` to list any that are not. When a spec changes, update the code with
  `/speckit-converge`; when the app changes, re-run the device checklist and either fix the code
  or amend the spec.

## How to work (Karpathy principles)

1. **Think before coding.** State your assumptions. If a request can be read two ways, ask; don't
   pick one silently. If a simpler approach exists, say so.
2. **Simplicity first.** Write the minimum code that meets the spec. No speculative features,
   configuration or abstractions. Constitution V (YAGNI) applies.
3. **Surgical changes.** Every changed line should trace back to the task. Don't reformat,
   refactor or "improve" nearby code. Match the existing style. Mention unrelated problems rather
   than fixing them.
4. **Goal-driven execution.** Turn each task into a check you can run (a failing test first, then
   make it pass) and keep going until it passes. Report results as they are: failing tests,
   skipped steps and unrun device checks included.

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
- **Extract when the second use arrives, not before.** This works with "Simplicity first": no
  abstractions for callers that don't exist. But once a second one exists, duplication isn't an
  option. Making the shared piece is part of that task, not an unrelated refactor.

## Conventions

- Use system frameworks over third-party code. Any dependency needs a written reason in the plan
  and a licence entry in `docs/LICENSES.md`.
- Keep language-specific behaviour (Han, pinyin, CC-CEDICT, `zh-Hans`) behind the learning-language
  layer in LiteracyKit, never in the pipeline or screens (005 SC-003).
- Privacy follows the constitution (principle I): full screenshots are never persisted and capture
  processing stays on-device. Bug reports and telemetry are planned to go to the owner's own
  server, so don't design against that. The spec for that server will amend principle I.
- The `tools/pull_*.sh` scripts are stopgaps until that server exists. Keep them working, but don't
  polish them.
