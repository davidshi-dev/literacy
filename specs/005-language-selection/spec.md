# Spec 005: Language Selection (Learning & Native Language)

**Status**: Implemented · Partly met (0 of 3 stories met). Language-handling code and unit tests are
done; the simulator checks for the picker, switching and missing data are not written, and two
targets are unmeasured.

The user chooses the language they are learning and the language translations are shown in. The
app supports several learning languages behind one language layer, though only Simplified Chinese
is offered today. Neither language is inferred from the phone's system language.

**Decisions** (owner):
- The learning language is a setting backed by a pluggable language layer; Simplified Chinese is
  the only one offered.
- The native language is chosen from what on-device translation supports.
- **Each language pair has its own To Learn list.** Switching native language shows that pair's
  list; the other is kept untouched and returns on switching back. Nothing is converted.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: The app keeps working when the phone's language changes (P1) · Partly met

- The learning and native language are stored as settings, independent of the system language.
  Defaults: Simplified Chinese → English.
- Translations are in the native language.
- The app's UI stays English whatever the system language.
- All processing stays on-device; choosing a language may only trigger the system's translation-data
  download.
- With the phone set to the learning language, the reference set gives the same passages,
  translation language and splits as with the phone set to English. A week with the system language
  set to Chinese has no language-related problem.

**Open:** settings, defaults, translations and the English UI are met. The on-device rule is held by
unit tests: no capture path opens a connection (only the telemetry and report transport does), and a
capture with a translator stand-in translates and collects. No source reads the phone's locale or uses an
API that follows it, except showing a number or date in the phone's own format, and 100 captures with the
learning language injected give the same result. The simulator flow is not written. The reference-set comparison is unmeasured (no
reference set; one screen is checked) and the week of use is open.

### Story 2: Choose my native language (P2) · Partly met

- The native language is chosen from translation's supported targets, minus the learning language.
- A native-language change applies to the next translation without restart and never alters saved
  entries. Switching between two installed native languages takes at most 3 taps and applies to the
  next capture.
- Each (learning, native) pair has its own list: list, search, collection and de-duplication use only
  the current pair's, and others are kept and return when chosen again. Every saved word records its
  pair and is unique per pair.
- Missing translation data for the current pair is offered for download from settings and setup,
  naming both languages.

**Open:** the pair-separate lists and per-pair uniqueness are met. The picker, the change without
restart, the 3-tap switch and the missing-data offer are built; their simulator checks are not
written.

### Story 3: See which language I'm learning (P3) · Partly met

- The learning language is chosen from the supported set (today only Simplified Chinese).
- UI text that names a language uses the current names.
- Recognition, translation, word splitting, lookup, reading, search and "is this a learnable word"
  come from the current learning language, so adding a language means adding one language
  implementation plus its data. No source outside a learning language's own implementation refers to
  that language's specific behaviour (its script, reading aid, dictionary or identifier). Core tests
  run the pipeline with a stand-in second learning language.

**Open:** the language layer, the no-leak rule and the stand-in language test are met. The language
picker and current names are built; their simulator check is not written.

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
