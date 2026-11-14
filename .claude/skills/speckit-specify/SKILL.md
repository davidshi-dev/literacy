---
name: "speckit-specify"
description: "Create or update the feature specification from a natural language feature description."
argument-hint: "Describe the feature you want to specify"
compatibility: "Requires spec-kit project structure with .specify/ directory"
metadata:
  author: "github-spec-kit"
  source: "templates/commands/specify.md"
user-invocable: true
disable-model-invocation: false
model: claude-opus-5-5
effort: high
---


## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

## Pre-Execution Checks

**Check for extension hooks (before specification)**:
- Check if `.specify/extensions.yml` exists in the project root.
- If it exists, read it and look for entries under the `hooks.before_specify` key
- If the YAML cannot be parsed or is invalid, do not skip silently: tell the user that `.specify/extensions.yml` could not be read (include the parser error) and that no hooks were checked, including any mandatory (`optional: false`) hooks registered there, then continue normally
- Filter out hooks where `enabled` is explicitly `false`. Treat hooks without an `enabled` field as enabled by default.
- For each remaining hook, do **not** attempt to interpret or evaluate hook `condition` expressions:
  - If the hook has no `condition` field, or it is null/empty, treat the hook as executable
  - If the hook defines a non-empty `condition`, skip the hook and leave condition evaluation to the HookExecutor implementation
- When constructing command invocations from hook command names, replace dots (`.`) with hyphens (`-`). For example, `speckit.git.commit` → `/speckit-git-commit`.
- For each executable hook, output the following based on its `optional` flag:
  - **Optional hook** (`optional: true`):
    ```
    ## Extension Hooks

    **Optional Pre-Hook**: {extension}
    Command: `/{command}`
    Description: {description}

    Prompt: {prompt}
    To execute: `/{command}`
    ```
  - **Mandatory hook** (`optional: false`):
    ```
    ## Extension Hooks

    **Automatic Pre-Hook**: {extension}
    Executing: `/{command}`
    EXECUTE_COMMAND: {command}

    Wait for the result of the hook command before proceeding to the Outline.
    ```
    After emitting the block above you MUST actually invoke the hook and wait for it to finish before continuing. Run it the same way you would run the command yourself in this agent/session (the invocation may differ from the literal `{command}` id shown above, e.g. a skills-mode agent runs it as `/skill:speckit-...` or `$speckit-...`). Emitting the block alone does not run the hook.
- If no hooks are registered or `.specify/extensions.yml` does not exist, skip silently

## Outline

The text the user typed after `/speckit-specify` in the triggering message **is** the feature description. Assume you always have it available in this conversation even if `$ARGUMENTS` appears literally below. Do not ask the user to repeat it unless they provided an empty command.

Given that feature description, do this:

0. **Fit check: prefer changing a spec over adding one.** Before creating a folder, list `specs/`
   and read the Status line and stories of every spec that could own the behaviour (same
   user-facing area, same pipeline stage, same screen or channel). A new spec is the last resort.
   Choose, in this order, and tell the owner which you chose and why in one line:
   1. **Edit an existing spec in place**: the behaviour belongs to a spec's area. Add or change its
      stories and behaviour lines (Project Spec Style: no history wording), and set the status of
      each story you touched back to Not met or Partly met, and the spec's Status line to Draft if it
      was Approved or Implemented.
   2. **Generalise an existing spec**: two specs would now say similar things (a second language, a
      second trigger, a second channel). Widen the existing wording and put the difference in one
      place, as the "Capture channels" rule does for 001. Never copy.
   3. **New spec**: only when the behaviour has its own user story and no existing spec can hold it
      without becoming unfocused or past ~150 lines. Say which specs you considered and why each
      didn't fit.
   Ask the owner (one question, options with the implication of each) only if two options both
   fit. When editing or generalising, skip steps 1-3 below (no new folder, no new number), keep
   the spec's folder, and continue from step 4.

1. **Generate a concise short name** (2-4 words) for the feature:
   - Analyze the feature description and extract the most meaningful keywords
   - Create a 2-4 word short name that captures the essence of the feature
   - Use action-noun format when possible (e.g., "add-user-auth", "fix-payment-bug")
   - Preserve technical terms and acronyms (OAuth2, API, JWT, etc.)
   - Keep it concise but descriptive enough to understand the feature at a glance
   - Examples:
     - "I want to add user authentication" → "user-auth"
     - "Implement OAuth2 integration for the API" → "oauth2-api-integration"
     - "Create a dashboard for analytics" → "analytics-dashboard"
     - "Fix payment processing timeout bug" → "fix-payment-timeout"

2. **Branch creation** (optional, via hook):

   If a `before_specify` hook ran successfully in the Pre-Execution Checks above, it will have created/switched to a git branch and output JSON containing `BRANCH_NAME` and `FEATURE_NUM`. Note these values for reference, but the branch name does **not** dictate the spec directory name.

   If the user explicitly provided `GIT_BRANCH_NAME`, pass it through to the hook so the branch script uses the exact value as the branch name (bypassing all prefix/suffix generation).

3. **Create the spec feature directory**:

   Specs live under the default `specs/` directory unless the user explicitly provides `SPECIFY_FEATURE_DIRECTORY`.

   **Resolution order for `SPECIFY_FEATURE_DIRECTORY`**:
   1. If the user explicitly provided `SPECIFY_FEATURE_DIRECTORY` (e.g., via environment variable, argument, or configuration), use it as-is
   2. Otherwise, auto-generate it under `specs/`:
      - Check `.specify/init-options.json` for `feature_numbering` (preferred) or `branch_numbering` (deprecated, migration only — will be removed in a future release)
      - If `"timestamp"`: prefix is `YYYYMMDD-HHMMSS` (current timestamp)
      - If `"sequential"` or absent: prefix is `NNN` (next available 3-digit number after scanning existing directories in `specs/`)
      - Construct the directory name: `<prefix>-<short-name>` (e.g., `003-user-auth` or `20260319-143022-user-auth`)
      - Set `SPECIFY_FEATURE_DIRECTORY` to `specs/<directory-name>`
      - If `branch_numbering` was used (and `feature_numbering` was absent), emit a one-line warning: "⚠️ `branch_numbering` in init-options.json is deprecated. Rename to `feature_numbering`."

   **Create the directory and spec file**:
   - `mkdir -p SPECIFY_FEATURE_DIRECTORY`
   - Resolve the active `spec-template` through the Spec Kit preset/template resolution stack (equivalent to `specify preset resolve spec-template`)
   - Copy the resolved `spec-template` file to `SPECIFY_FEATURE_DIRECTORY/spec.md` as the starting point
   - Set `SPEC_FILE` to `SPECIFY_FEATURE_DIRECTORY/spec.md`
   - Persist the resolved path to `.specify/feature.json`:
     ```json
     {
       "feature_directory": "<resolved feature dir>"
     }
     ```
     Write the actual resolved directory path value (for example, `specs/003-user-auth`), not the literal string `SPECIFY_FEATURE_DIRECTORY`.
     This allows downstream commands (`/speckit-plan`, `/speckit-tasks`, etc.) to locate the feature directory without relying on git branch name conventions.

   **IMPORTANT**:
   - You must only create one feature per `/speckit-specify` invocation
   - The spec directory name and the git branch name are independent — they may be the same but that is the user's choice
   - The spec directory and file are always created by this command, never by the hook

4. Load the resolved active `spec-template` file to understand required sections.

5. **IF EXISTS**: Load `.specify/memory/constitution.md` for project principles and governance constraints.

6. Follow this execution flow:
    1. Parse user description from arguments
       If empty: ERROR "No feature description provided"
    2. Extract key concepts from description
       Identify: actors, actions, data, constraints
    3. For unclear aspects:
       - Make informed guesses based on context and industry standards
       - Only mark with [NEEDS CLARIFICATION: specific question] if:
         - The choice significantly impacts feature scope or user experience
         - Multiple reasonable interpretations exist with different implications
         - No reasonable default exists
       - **LIMIT: Maximum 3 [NEEDS CLARIFICATION] markers total**
       - Prioritize clarifications by impact: scope > security/privacy > user experience > technical details
    4. Fill the User Stories section
       If no clear user flow: ERROR "Cannot determine user scenarios"
    5. Write each story's behaviours
       One testable sentence per behaviour, in the story it belongs to
       Use reasonable defaults for unspecified details (document assumptions in Assumptions section)
    6. Write each story's targets
       Measurable, technology-agnostic outcomes (time, performance, volume, yes/no), inline in the
       story whose behaviour they measure, each verifiable without implementation details
    7. Identify Key Entities (if data involved)
    8. Return: SUCCESS (spec ready for planning)

7. Write the specification to SPEC_FILE using the template structure, replacing placeholders with concrete details derived from the feature description (arguments) while preserving section order and headings.

8. **Specification Quality Validation**: Review the spec against these before reporting. Fix
   failures (max 3 passes); do not write a checklist file.
   - No implementation details; focused on user value; every mandatory section present.
   - No `[NEEDS CLARIFICATION]` left; behaviours testable and unambiguous; targets measurable and
     technology-agnostic; edge cases and scope stated.
   - Every story has a status; no FR-/SC- IDs or check codes in the prose; no duplicated behaviour,
     no history wording, within the length budget.

   If `[NEEDS CLARIFICATION]` markers remain (max 3, ranked scope > privacy > UX > technical),
   ask them together as short options (A/B/C/custom) with the implication of each, wait for the
   answers, replace the markers, and re-check.

## Mandatory Post-Execution Hooks

**You MUST complete this section before reporting completion to the user.**

Check if `.specify/extensions.yml` exists in the project root.
- If it does not exist, or no hooks are registered under `hooks.after_specify`, skip to the Completion Report.
- If it exists, read it and look for entries under the `hooks.after_specify` key.
- If the YAML cannot be parsed or is invalid, do not skip silently: tell the user that `.specify/extensions.yml` could not be read (include the parser error) and that no hooks were checked, including any mandatory (`optional: false`) hooks registered there, then continue to the Completion Report.
- Filter out hooks where `enabled` is explicitly `false`. Treat hooks without an `enabled` field as enabled by default.
- For each remaining hook, do **not** attempt to interpret or evaluate hook `condition` expressions:
  - If the hook has no `condition` field, or it is null/empty, treat the hook as executable
  - If the hook defines a non-empty `condition`, skip the hook and leave condition evaluation to the HookExecutor implementation
- When constructing command invocations from hook command names, replace dots (`.`) with hyphens (`-`). For example, `speckit.git.commit` → `/speckit-git-commit`.
- For each executable hook, output the following based on its `optional` flag:
  - **Mandatory hook** (`optional: false`) — **You MUST emit `EXECUTE_COMMAND:` for each mandatory hook**:
    ```
    ## Extension Hooks

    **Automatic Hook**: {extension}
    Executing: `/{command}`
    EXECUTE_COMMAND: {command}
    ```
    After emitting the block above you MUST actually invoke the hook and wait for it to finish before continuing. Run it the same way you would run the command yourself in this agent/session (the invocation may differ from the literal `{command}` id shown above, e.g. a skills-mode agent runs it as `/skill:speckit-...` or `$speckit-...`). Emitting the block alone does not run the hook.
  - **Optional hook** (`optional: true`):
    ```
    ## Extension Hooks

    **Optional Hook**: {extension}
    Command: `/{command}`
    Description: {description}

    Prompt: {prompt}
    To execute: `/{command}`
    ```

## Completion Report

Report completion to the user with:
- `SPECIFY_FEATURE_DIRECTORY` — the feature directory path
- `SPEC_FILE` — the spec file path
- Validation result
- Readiness for the next phase (`/speckit-clarify` or `/speckit-plan`)

**NOTE:** Branch creation is handled by the `before_specify` hook (git extension). Spec directory and file creation are always handled by this core command.

## Project Spec Style (literacy)

These rules apply to every spec in this repo, whenever it is written or edited, and win over the
spec template's wording and over the generic guidance below.

- **Fewer, broader specs.** One spec per user-facing area, not per change. A tweak, fix or
  improvement to something a spec already covers is an edit to that spec. A new spec needs a
  reason no existing spec can hold it (see step 0). Two specs that overlap are merged or
  generalised, and rewritten as if for the first time.
- **What and why, not how.** Describe what the user does and sees. Types, file paths, APIs and
  framework names belong in `plan.md`, `research.md` or `data-model.md`.
- **Platform-neutral.** Use generic terms such as "capture trigger", "system translation data",
  "sharing permission" or "the phone". A platform mechanism (Shortcuts, Action button, App Groups,
  Full Access, `devicectl`) goes in `## Platform Notes (iOS)` at the end; an Android port adds its
  own notes section and rewrites nothing.
- **Language-agnostic.** Say "learning language", "native language", "reading aid" (pinyin for
  Chinese, phonetics or another aid elsewhere) and "word". Chinese and English appear only as
  examples and in the stated v1 scope (English native, Simplified Chinese learning).
- **Concise.** Say each thing once. Each behaviour is one testable sentence. No quoted
  requests, no story-telling, no "Independent Test" lines, no rationale in the spec (that is
  `research.md`). Every target has a number or a yes/no check, written inline in the story it
  measures under a "Targets" bullet. Budget: a spec is about 150 lines or fewer; if it grows past
  that, split the feature or cut.
- **One unit: the user story.** A spec is a list of user stories. Each story is a title with its
  priority and status, an optional line of intent, and the behaviours that make it true, written as
  plain sentences. There are no separate requirement or success-criterion lists, no IDs to
  cross-reference, and no Given/When/Then. A story is **Met**, **Partly met** or **Not met**, and
  nothing finer. Met means a passed unit test or simulator flow covers every behaviour listed; **Open** says
  only what is not yet true, checked or measured (never a list of what passes, and no numbers: those are
  `research.md`'s). A story that is built and in use is Met (owner): coverage-only checks for
  it are not listed or tracked. Its Open paragraph, if any, names only targets still unmeasured or red and what is
  phone-only. Partly met means something is not built, a target is red, or a privacy check is missing.
- **No duplication.** Say each behaviour once, in the story it belongs to. Edge cases list only what
  no story already says. Don't repeat a behaviour in a target, an assumption or a platform note.
- **Rebuildable.** The spec is enough to rebuild the feature on another platform without reading
  the code.
- **Written as if for the first time.** Describe current behaviour only. No history: no "amended
  by", "revised", "formerly", "replaces the earlier…", "merged from…", no superseded stubs, no
  migration or ID-map notes. When a decision changes a behaviour, edit it in place; delete
  removed behaviours, targets and stories outright. When specs merge, rewrite the
  result from scratch as one spec.
- **No dates.** Specs carry no dates: not in Decisions, Status, results or measurements. Git has
  them.
- **No cross-references.** Never cite a requirement, criterion or check by number: there are none.
  A spec names another spec only when it truly depends on its behaviour, never to restate, explain
  or credit it, and names it in plain words ("screenshot capture", "the capture card") in the Status
  line or the story; where a folder name is needed (companion files, code comments), write the
  folder's full name, `001-screenshot-translate-and-capture`, never "spec 001", so a rename or
  renumber is one find-and-replace. Prefer moving the shared rule into one spec and having the
  others not mention it at all. The prose is for a human reader: it never uses check codes (D5, R3) or
  task numbers (T014) either; a story's **Open** line says in words which check is missing.
- **Update what cites it.** When a spec changes, fix what names it: other specs' Status lines,
  `plan.md`, `tasks.md`, `quickstart.md`, code comments and tests, in the same change. A story is
  cited as "Story N" in the same spec's companion files (`tasks.md`, `quickstart.md`); when stories
  are added, removed or reordered, fix those, and fill a gap by adding a story at the end rather than
  renumbering.
- **Layout.** Title `# Spec NNN: Name`; a Status line (spec status, how many stories are met,
  depends on); 2-4 sentences of what and why; **Decisions** (owner decisions only, undated, no
  change history); `## User Stories` (`### Story N: Title (P1) · Met | Partly met | Not met`, then
  the behaviour bullets, a "Targets" bullet with nested numbers, and an **Open** paragraph);
  `## Edge Cases`; `## Key Entities` when data is involved; `## Assumptions`;
  `## Platform Notes (iOS)`. Background, spike findings and measurements go in `research.md`.
- **Capture channels.** Each way of collecting words (reading, viewing, listening, writing) is its
  own spec, named `NNN-<channel>-capture` (001 and 004 are `…-translate-and-capture`). The rules
  every channel follows (collect every word, sightings, familiarity, correction, the To Learn list)
  live once, in `001-screenshot-translate-and-capture`. A channel spec says only what it captures
  and what its sighting stores, and names that spec once, in its Status line.
- **Status.** Keep the Status line current: Draft → Approved → Implemented, with "N of M stories
  met". Every story carries one of three statuses: **Met** (a passed unit test or simulator flow
  covers every behaviour and target in it), **Partly met** (some behaviours or targets are
  verified; the rest are built but unchecked, or unmeasured, or not built) or **Not met** (nothing
  verified). The **Open** paragraph says in plain words what stops a story being Met: what is not
  built, what is built but has no passing check yet, and any measured number that misses its target
  or is not measured. A story is never Met on the owner's phone check alone. The owner approves the
  spec before any code is written; record confirmed decisions under Decisions.
- **Folder.** One set of files per spec: `spec.md`, and only as needed `plan.md`, `research.md`,
  `data-model.md`, `quickstart.md` (only what needs the phone; see below), `tasks.md`. No
  `checklists/` folder, no `contracts/` that copy signatures the code already holds (put
  responsibilities in `plan.md`), no prefixed second set of files. `plan.md` is an approach, a
  Constitution Check and a layout, without empty template fields, and never restates the spec.
  `research.md` keeps decisions still in force and measurements, not the story of how they were
  found. `data-model.md` describes the current model only. Once every task is done, `tasks.md`
  keeps only the open ones.
- **Checks run without the phone.** Checks are unit tests (`swift test`), simulator flows
  (`tools/test.sh`; Apple Translation, voices and the trigger are stood in for by
  `App/Testing/UITestProfile.swift`, see `docs/testing.md`) or tools run on the Mac. A check not yet
  written is a task in `tasks.md`, never a row in `quickstart.md`. `quickstart.md` lists only what
  needs a person with the phone, in plain words, each marked open or seen earlier; never a check
  code. A check that seems to need the phone gets a stand-in
  behind its protocol instead. What only a person can judge (typing feel, haptics, translation
  quality, speed on the chip) goes under "Phone notes": advisory, never a condition of done.
- **Revisiting.** Every story must be checked by a unit test, a task in `tasks.md` or a phone
  note in `quickstart.md` ("Story 2"), unless it is Met. `tools/spec_coverage.py`
  lists any unmet story with no task or phone note, any story whose status is missing, and any leftover
  FR-/SC- ID. When a spec changes, update the code with `/speckit-converge`; when the app changes,
  re-run `tools/test.sh` and either fix the code or change the spec.

## Quick Guidelines

- Focus on **WHAT** users need and **WHY**.
- Avoid HOW to implement (no tech stack, APIs, code structure).
- Written for business stakeholders, not developers.
- DO NOT create any checklists that are embedded in the spec. That will be a separate command.

### Section Requirements

- **Mandatory sections**: Must be completed for every feature
- **Optional sections**: Include only when relevant to the feature
- When a section doesn't apply, remove it entirely (don't leave as "N/A")

### For AI Generation

When creating this spec from a user prompt:

1. **Make informed guesses**: Use context, industry standards, and common patterns to fill gaps
2. **Document assumptions**: Record reasonable defaults in the Assumptions section
3. **Limit clarifications**: Maximum 3 [NEEDS CLARIFICATION] markers - use only for critical decisions that:
   - Significantly impact feature scope or user experience
   - Have multiple reasonable interpretations with different implications
   - Lack any reasonable default
4. **Prioritize clarifications**: scope > security/privacy > user experience > technical details
5. **Think like a tester**: Every vague requirement should fail the "testable and unambiguous" checklist item
6. **Common areas needing clarification** (only if no reasonable default exists):
   - Feature scope and boundaries (include/exclude specific use cases)
   - User types and permissions (if multiple conflicting interpretations possible)
   - Security/compliance requirements (when legally/financially significant)

**Examples of reasonable defaults** (don't ask about these):

- Data retention: Industry-standard practices for the domain
- Performance targets: Standard web/mobile app expectations unless specified
- Error handling: User-friendly messages with appropriate fallbacks
- Authentication method: Standard session-based or OAuth2 for web apps
- Integration patterns: Use project-appropriate patterns (REST/GraphQL for web services, function calls for libraries, CLI args for tools, etc.)

### Target Guidelines

Targets (the numbers inside a story) must be:

1. **Measurable**: Include specific metrics (time, percentage, count, rate)
2. **Technology-agnostic**: No mention of frameworks, languages, databases, or tools
3. **User-focused**: Describe outcomes from user/business perspective, not system internals
4. **Verifiable**: Can be tested/validated without knowing implementation details

**Good examples**:

- "Users can complete checkout in under 3 minutes"
- "System supports 10,000 concurrent users"
- "95% of searches return results in under 1 second"
- "Task completion rate improves by 40%"

**Bad examples** (implementation-focused):

- "API response time is under 200ms" (too technical, use "Users see results instantly")
- "Database can handle 1000 TPS" (implementation detail, use user-facing metric)
- "React components render efficiently" (framework-specific)
- "Redis cache hit rate above 80%" (technology-specific)

## Done When

- [ ] Specification written to `SPEC_FILE` and reviewed against the validation list (every story has a status)
- [ ] Extension hooks dispatched or skipped according to the rules in Mandatory Post-Execution Hooks above
- [ ] Completion reported to user with feature directory, spec file path, and validation result
