# Spec 022: Character Breakdown and Memory Hooks

**Status**: Approved (owner, 2026-11-21) · Not met (2 of 3 stories met)
**Depends on**: screenshot capture (word detail), word practice (card reveals and card kinds).

Each character is split into the parts it is built from, with what each part means or how it hints at the
sound, plus a short memory hook tying them together. For Chinese: 氵 (three dots on the left) means water,
so 河 "river" is water + 可 (kě, hinting at the sound hé). Knowing the parts makes new characters guessable
and old ones memorable.

**Decisions** (owner, 2026-11-21):
- Parts and their layout come from cjk-decomp (offered under six licences; we take Apache-2.0). Each part's
  role is derived from data already bundled, with no hand list. A part whose final matches the character's
  final, whatever the tone, hints at the sound. A part that is a Kangxi radical, or a simplified radical form, takes that radical's Unicode name ("KANGXI RADICAL ..." or "CJK RADICAL C-SIMPLIFIED ...") as its meaning (厂 CLIFF, 儿 LEGS, 足 FOOT, 艮 STOPPING; 页 LEAF, 贝 SHELL, 门 GATE, 车 CART, 讠 SPEECH, 钅 GOLD, 马 HORSE; owner, 2026-11-23); other parts take the meaning of the reading most words with the character use, not counting neutral-tone readings.
  A part with no meaning in the dictionary is shape only.
- A character made only of strokes, or with a bare stroke as a part, shows no breakdown. A radical form (⺮)
  stands for the character Unicode links it to and takes that character's meaning (owner, 2026-11-22). When
  that character has no meaning, the Kangxi radical with the same Unicode name stands in: ⺮ "CJK RADICAL
  BAMBOO" → 竹 "bamboo" (owner, 2026-11-22).
- Every character gets a line built from its parts. Apple's on-device model writes a hook as an extra, checked
  against the parts (owner, 2026-11-22).
- A breakdown shows in word detail, and on a practice card only after a wrong answer.
- Story 3 is built in the same round. Part cards are mixed into practice. The parts list opens from a
  breakdown.

## User Stories

### Story 1: See what a character is made of (P1) · Met

- A word's detail shows each of its characters with its parts, in their position: left, right, top, bottom or
  enclosing. A practice card shows the same breakdown after a wrong answer.
- Each part shows its meaning, or that it hints at the sound (with its reading), or that it is shape only.
- Tapping a part lists other To Learn words containing it.
- Targets:
  - Every character whose parts are all characters or radical forms has a breakdown (yes/no, over the first 5,000 words in
    practice order).
  - A breakdown shows within 0.2 s.

### Story 2: Get a memory hook for it (P1) · Met

- Each character with a breakdown shows a line built from its parts, linking them to its meaning and sound:
  "氵 water + 可 (kě, sound) → 河 hé, river".
- Under the line, a one- or two-sentence memory hook in the native language, when one is kept.
- A hook is written on-device the first time its character is viewed, then kept. The user can edit a hook or
  ask for a new one. In word detail, the hook opens on a tap (Show memory hook).
- A hook is checked against the parts' listed meanings: one that fails is discarded and written once more.
  If the second hook also fails, the model refuses, or the on-device model is unavailable, the hook field offers
  "Write your own".
- Targets:
  - A new hook appears within 3 s (in word detail, counted from the tap on Show memory hook) and is written off the main actor. The breakdown never waits for it.
  - The line shows with the breakdown, and in a 50-character test set no line names a part meaning that differs
    from the listed one (yes/no). A model hook that passes the check can still miss a sound part; the check's
    pass rate is measured, not a target.

### Story 3: Learn the common parts themselves (P2) · Not met

- An "All parts" link under any breakdown opens a list of the most common parts (about 100), with their
  meanings and example characters. Parts that the user's words contain are marked.
- Part cards (see a part, choose its meaning) are a practice card kind, mixed into practice sessions and
  scheduled like word cards. They are drawn from parts in the user's To Learn words that have a meaning.
  One part card follows every 4th word card, so a session of `n` words has at most `n / 4` part cards. Due parts
  come first (most overdue), then parts never asked. A card offers up to the session's meanings count of choices.

## Edge Cases

- No breakdown data, strokes only, or a bare stroke as a part → the character is shown alone, with a
  note that no breakdown is known.
- A part that has drifted from its old meaning → labelled as shape only.

## Assumptions

- v1 is Chinese only. Breakdowns sit behind the learning-language layer (another language could split words
  into roots and affixes).
- cjk-decomp is bundled at dictionary build time, pinned by checksum, and listed in `docs/LICENSES.md`.
- Nothing is sent.
