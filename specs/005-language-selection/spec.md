# Spec 005: Language Selection (Learning & Native Language)

**Status**: Implemented · Met (3 of 3 stories met).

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

### Story 1: The app keeps working when the phone's language changes (P1) · Met

- The learning and native language are stored as settings, independent of the system language.
  Defaults: Simplified Chinese → English.
- Translations are in the native language.
- The app's UI stays English whatever the system language.
- All processing stays on-device; choosing a language may only trigger the system's translation-data
  download.
- With the phone set to the learning language, the reference set gives the same passages,
  translation language and splits as with the phone set to English. A week with the system language
  set to Chinese has no language-related problem.

**Open:** the reference-set comparison is unmeasured (no reference set yet).

### Story 2: Choose my native language (P2) · Met

- The native language is chosen from translation's supported targets, minus the learning language.
- A native-language change applies to the next translation without restart and never alters saved
  entries. Switching between two installed native languages takes at most 3 taps and applies to the
  next capture.
- Each (learning, native) pair has its own list: list, search, collection and de-duplication use only
  the current pair's, and others are kept and return when chosen again. Every saved word records its
  pair and is unique per pair.
- Missing translation data for the current pair is offered for download from settings and setup,
  naming both languages.

### Story 3: See which language I'm learning (P3) · Met

- The learning language is chosen from the supported set (today only Simplified Chinese).
- UI text that names a language uses the current names.
- Recognition, translation, word splitting, lookup, reading, search and "is this a learnable word"
  come from the current learning language, so adding a language means adding one language
  implementation plus its data. No source outside a learning language's own implementation refers to
  that language's specific behaviour (its script, reading aid, dictionary or identifier). Core tests
  run the pipeline with a stand-in second learning language.

## Edge Cases

- Native translation data removed in system settings → treated as missing; never crashes.
- Native language no longer supported → fall back to English and tell the user once.
- Text in both languages on screen → only learning-language words are words; recognizing native
  text must not break learning-language recognition.
- A future second learning language → identically spelled words are separate entries.
- Definitions stay in the dictionary's language (English), labelled as such when the native
  language isn't English.

## Key Entities

- **Learning language**: id, display name, and how it recognizes text, splits words, looks up
  words and readings, and decides what is learnable.
- **Language pair**: learning + native language; identifies a To Learn list.

## Assumptions

- Definitions stay English (CC-CEDICT has no other gloss language).
- Settings move with the rest of the app's data if a keyboard needs shared storage.
- Text recognition may not support every native language; it is used only where supported, so
  mixed screens group correctly.
