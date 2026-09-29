# Spec 005: Language Selection (Learning & Native Language)

**Status**: Implemented · not done: the Phone checks D3–D8 in `quickstart.md` are unrun, SC-001 and SC-005
unmeasured.

The user chooses the language they are learning and the language translations are shown in. The
app supports several learning languages behind one language layer, though only Simplified Chinese
is offered today. Neither language is inferred from the phone's system language.

**Decisions** (owner):
- The learning language is a setting backed by a pluggable language layer; Simplified Chinese is
  the only one offered.
- The native language is chosen from what on-device translation supports.
- **Each language pair has its own To Learn list.** Switching native language shows that pair's
  list; the other is kept untouched and returns on switching back. Nothing is converted.

## User Stories

- **US1 (P1) The app keeps working when the phone's language changes**: FR-001, FR-002, FR-006,
  FR-010.
- **US2 (P2) Choose my native language**: FR-003, FR-006–FR-008, FR-007a, FR-011.
- **US3 (P3) See which language I'm learning**: FR-004, FR-005, FR-009.

## Edge Cases

- Native translation data removed in system settings → treated as missing; never crashes.
- Native language no longer supported → fall back to English and tell the user once.
- Text in both languages on screen → only learning-language words are words; recognizing native
  text must not break learning-language recognition.
- A future second learning language → identically spelled words are separate entries.
- Definitions stay in the dictionary's language (English), labelled as such when the native
  language isn't English.

## Requirements

Status: **Met** = verified by a passed test, simulator check (Sim) or device check; **Built** = implemented, its
Phone check still open (`quickstart.md`).

| ID | Requirement | Status |
|---|---|---|
| FR-001 | Store learning and native language as settings, independent of the system language. | Met |
| FR-002 | Defaults: Simplified Chinese → English. | Met |
| FR-003 | The native language is chosen from translation's supported targets, minus the learning language. | Met; picker Built (D4) |
| FR-004 | The learning language is chosen from the supported set (today only Simplified Chinese). | Built (D4) |
| FR-005 | Recognition, translation, word splitting, lookup, reading, search and "is this a learnable word" come from the current learning language, so adding a language means adding one language implementation plus its data. | Met (stand-in language test) |
| FR-006 | Translations are in the native language. | Met |
| FR-007 | A native-language change applies to the next translation without restart and never alters saved entries. | Built (D5) |
| FR-007a | Each (learning, native) pair has its own list; list, search, collection and de-duplication use only the current pair's; others are kept and return when chosen again. | Met |
| FR-008 | Missing translation data for the current pair is offered for download from settings and setup, naming both languages. | Built (D4) |
| FR-009 | UI text that names a language uses the current names. | Built (D4) |
| FR-010 | The app's UI stays English whatever the system language. | Met (D2) |
| FR-011 | Every saved word records its pair and is unique per pair. | Met |
| FR-012 | All processing stays on-device; choosing a language may only trigger the system's translation-data download. | Built (D6) |

### Key Entities

- **Learning language**: id, display name, and how it recognizes text, splits words, looks up
  words and readings, and decides what is learnable.
- **Language pair**: learning + native language; identifies a To Learn list.

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | The reference set gives the same passages, translation language and splits with the phone set to the learning language as set to English. | Unmeasured: no reference set (D3 checks one screen) |
| SC-002 | Switching between two installed native languages takes ≤ 3 taps and applies to the next capture. | Open (D5) |
| SC-003 | No source outside a learning language's own implementation refers to that language's specific behaviour (its script, reading aid, dictionary or identifier), verified by searching the rest of the code for the implementation's terms. | Mostly met: the word-report title names a reading aid; the debug benchmark hard-codes the first language pair |
| SC-004 | Core tests run the pipeline with a stand-in second learning language. | Met |
| SC-005 | A week with the phone's system language set to Chinese has no language-related problem. | Open |

## Assumptions

- Definitions stay English (CC-CEDICT has no other gloss language).
- Settings move with the rest of the app's data if a keyboard needs shared storage.
- Text recognition may not support every native language; it is used only where supported, so
  mixed screens group correctly.
