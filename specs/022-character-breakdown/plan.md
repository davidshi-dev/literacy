# Plan 022: Character Breakdown and Memory Hooks

## Approach

- `LearningLanguage.breakdown(of:)` returns a word's characters, each with its layout and parts (role,
  meaning or reading); Simplified Chinese reads the dictionary's new `characters` table (research R1).
  Other languages return nil and the screens show nothing.
- `HookWriter` in LiteracyKit: returns a stored hook or writes one with `TextGenerating`, checks it
  (R2) and stores it; the user's edit replaces it and is never regenerated.
- `PartIndex`: the 100 most common parts with meanings and example characters, and which To Learn
  words contain a part (one store-worker query per tap).
- Word practice gains a fourth card kind, part → choose its meaning, built by its `CardBuilder`.
- App: `App/Characters/CharacterBreakdownView` (in the word detail and every card reveal),
  `HookView` (edit), `PartsListView`.

## Constitution Check

- I On-device: data bundled, hooks written on the phone and stored with the list. Pass.
- II Apple frameworks: Foundation Models; the dataset needs its licence entry. Pass once R1's licence
  is confirmed.
- III Shared core: breakdown behind the language layer; hooks and parts in the kit. Pass.
- IV Test-first, no phone: `BreakdownTests` (coverage on a test list, 0.2 s), `HookWriterTests` with a
  fake generator (rejects a contradicting hook, keeps edits), part card tests; a simulator flow with
  `-uitest-generator hook`. Pass.
- V YAGNI: no stroke order or handwriting. Pass.

## Layout

- `tools/build_dict.py`: `characters` table; `Packages/LiteracyKit/Sources/LiteracyKit/Dictionary/Breakdown.swift`.
- `Packages/LiteracyKit/Sources/LiteracyKit/Characters/`: `HookWriter`, `PartIndex`.
- `Vocabulary/VocabModels.swift`: `CharacterHook` in the next schema version.
- `App/Characters/`: `CharacterBreakdownView`, `HookView`, `PartsListView`.
- `docs/LICENSES.md`: the dataset.
