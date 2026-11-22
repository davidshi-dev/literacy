# Plan 022: Character Breakdown and Memory Hooks

## Approach

- **Data (research R1).** `tools/build_dict.py` adds a `characters` table to the bundled dictionary from cjk-decomp,
  pinned by commit and sha256 in a lock file beside the other pins. For each character the build:
  - keeps the top-level layout and its direct parts;
  - stores no breakdown for a character with a bare stroke or a part that isn't a character (a five-digit
    cjk-decomp node);
  - gives each part a role, with no hand list: **sound** when the part's final matches the character's final (any
    reading, any tone); else **meaning**, the part's CC-CEDICT gloss (of the reading most dictionary words use at its position, a tie keeping the first entry; #129), following "variant of X" and "Kangxi
    radical N (X)" entries to X; else **shape**;
  - adds a `parts` table: each part's meaning and the characters containing it, ranked by how many of the first
    5,000 words in practice order contain it (Story 3's "most common").
- **Kit.** `LearningLanguage.breakdown(of:)` returns a word's characters with layout and parts. Simplified Chinese reads
  the `characters` table; other languages return nil and the screens show nothing. `PartIndex` lists the To Learn words
  containing a part with one store-worker query.
- **Hooks (R2).** A `TextGenerating` protocol with a FoundationModels adapter (`SystemTextGenerator`, in the kit like the sentence commenter's) and a stand-in in
  `App/Testing/UITestProfile.swift`. `HookWriter` returns a stored hook, or writes one off the main actor, cleans it
  (markdown removed), checks it, and writes once more if the check fails. A second failure, a refusal or an unavailable
  model gives "Write your own". An edited hook is never rewritten unless the user asks for a new one.
  The check needs every part with a listed meaning named by its character with one of its meanings (a hook naming a part
  only by position fails). Glosses are English only, so the check holds for an English native language; other languages wait for translated glosses.
- **Part cards (Story 3).** A new card kind, `choosePartMeaning`, scheduled with its own memory state per part
  (`PartProgress`), mixed into practice sessions by the existing session builder; distractors are other parts' meanings.
- **App.** `App/WordSheet/CharacterBreakdownView` in To Learn's `EntryDetailView` (word detail), the capture `WordSheetView` and on practice cards after a wrong answer;
  `HookView` (edit, new hook); `PartsListView` from "All parts".

## Constitution Check

- I On-device: data bundled, hooks written on the phone and stored with the list. Pass.
- II Apple frameworks: FoundationModels. One dataset (cjk-decomp, Apache-2.0, research R1) with its entry in
  `docs/LICENSES.md`. Pass.
- III Shared core: the breakdown sits behind the language layer; hooks, parts and cards live in the kit. Pass.
- IV Test-first, no phone: build tests for roles and exclusions on fixture lines; `BreakdownTests` (every all-character
  character in the first 5,000 words has a breakdown; 0.2 s); `HookWriterTests` with a fake generator (rejects a
  contradicting hook, retries once, refusal → write your own, edits kept); part card tests; a migration test from the
  previous schema; simulator flows with the generator stand-in. Pass.
- V YAGNI: no stroke order, handwriting or nested breakdowns. Pass.

## Layout

- `tools/build_dict.py`, `tools/cjkdecomp.lock`, `tools/tests/` (build tests).
- `Packages/LiteracyKit/Sources/LiteracyKit/Dictionary/Breakdown.swift`; `Languages/` (the language hook-up).
- `Packages/LiteracyKit/Sources/LiteracyKit/Characters/`: `HookWriter`, `TextGenerating`, `PartIndex`.
- `Vocabulary/VocabModels.swift`: `CharacterHook`, `PartProgress` in the next schema version, after 020's `SchemaV6`.
- `Practice/`: the part card kind.
- `App/Characters/`: `CharacterBreakdownView`, `HookView`, `PartsListView`; `App/Testing/UITestProfile.swift`.
- `docs/LICENSES.md`: cjk-decomp.
