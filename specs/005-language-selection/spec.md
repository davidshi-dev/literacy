# Feature Specification: Language Selection (Learning & Native Language)

**Feature Branch**: `005-language-selection` · **Created**: 2026-09-28

**Status**: Implemented; device checklist open.

**Input**: "I will be changing my phone language to Chinese natively, and I want the option to
define my native language and define the language I want to learn. I want a real choice of
language to learn to expand it in the future, and the code should support multiple languages in
the future, but for now leave it on Chinese. Native language: selectable now."

Owner decisions (2026-09-28):

- The learning language is a real setting backed by a pluggable language layer; Simplified Chinese
  is the only one offered.
- The native language is selectable from what on-device translation supports.
- Neither language is inferred from the phone's system language.
- **Each language pair has its own To Learn list.** Switching native language shows that pair's
  list; the other is kept untouched and returns on switching back. Nothing is converted.

## User Scenarios & Testing

### US1 - The app keeps working when the phone is in Chinese (P1)

The owner switches the phone's system language to Chinese; literacy behaves exactly as before and
its own screens stay in English.

**Independent Test**: With native English and the phone in 简体中文, capture a Chinese page;
translations, pinyin, definitions and the list are all as before.

1. **Given** native English, phone in Chinese, **Then** passages translate into English.
2. **Then** the app's own labels are English (system controls may follow the phone).
3. **Given** a first launch on a phone already in Chinese, **Then** learning is Simplified Chinese
   and native is English.

### US2 - Choose my native language (P2)

In Settings, "My language" lists the languages translation supports; picking French (and
downloading its pack) makes translations French.

**Independent Test**: Switch to French, download, capture → French; switch back → English with no
new download.

1. **When** "My language" opens, **Then** it lists supported target languages by name, minus the
   learning language, with the current one marked, and says each language has its own list.
2. **Given** a pick without its pack, **Then** the system download is offered; until then the view
   shows the original with a "download in Settings" notice.
3. **Given** a change, **Then** the next capture uses it; saved entries are unchanged.
3a. **Given** a Chinese → English list, **When** switching to French, **Then** the (empty)
   Chinese → French list shows and collects; switching back restores the English list exactly.
4. **Then** definitions stay in the dictionary's language (English), labelled as such when native
   isn't English.

### US3 - See which language I'm learning (P3)

"I'm learning" shows Simplified Chinese as the only option; UI text names the chosen languages
("Show French", "Download Chinese (Simplified) → French").

**Independent Test**: With native French, the toggle reads "Show French" and setup names the pair.

1. **Then** "I'm learning" lists exactly Chinese (Simplified), selected.
2. **Then** translated view, setup and empty states name the chosen languages.

### Edge Cases

- Native pack removed in system settings → treated as missing; never crashes.
- Native language no longer supported → fall back to English and tell the owner once.
- Mixed native/learning text on screen → only learning-language words are words; recognizing
  native text must not break learning-language recognition.
- A future second learning language → identically spelled words are separate entries.

## Requirements

- **FR-001**: Store learning and native language as settings, independent of the system language.
- **FR-002**: Defaults: Simplified Chinese → English.
- **FR-003**: Native language is chosen from translation's supported targets, minus the learning
  language.
- **FR-004**: Learning language is chosen from the supported set (today only Simplified Chinese).
- **FR-005**: Recognition, translation, word splitting, lookup, reading search and "is this a
  learnable word" come from the current learning language, so adding a language means adding one
  language implementation plus its data, not changing the pipeline or screens.
- **FR-006**: Translations are in the native language.
- **FR-007**: A native-language change applies to the next translation without restart and never
  alters saved entries.
- **FR-007a**: Each (learning, native) pair has its own list; list, search, collection and
  de-duplication use only the current pair's; others are kept and return when chosen again.
- **FR-008**: A missing pack for the current pair is offered for download from Settings and setup,
  naming both languages.
- **FR-009**: UI text that names a language uses the current names.
- **FR-010**: The app's UI stays English whatever the system language (localization out of scope).
- **FR-011**: Every saved word records its pair and is unique per pair (schema shipped in 003).
- **FR-012**: All processing stays on-device; choosing a language may only trigger the system's
  pack download.

### Key Entities

- **Learning language**: id, display name, and how it recognizes text, splits words, looks up
  words and readings, and decides what is learnable. One exists: Simplified Chinese.
- **Language pair**: the chosen learning + native language; identifies a To Learn list. Words
  saved before this feature belong to Chinese (Simplified) → English.

## Success Criteria

- **SC-001**: The 001 reference set gives the same passages, translation language and splits with
  the phone in Chinese as in English.
- **SC-002**: Switching between two installed native languages takes ≤ 3 taps and applies to the
  next capture.
- **SC-003**: No source outside the Simplified Chinese implementation refers to Chinese-specific
  behaviour (Han, pinyin, CC-CEDICT, `zh-Hans`), verified by search.
- **SC-004**: Existing core tests pass unchanged in meaning, plus tests running the pipeline with a
  stand-in second learning language.
- **SC-005**: A week with the phone in Chinese has no language-related problem.

## Assumptions

- Definitions stay English (CC-CEDICT has no other gloss language).
- Settings move with the rest of the app's data when the keyboard (004) needs shared storage.
- Text recognition may not support every native language; it is used only where supported, so
  mixed screens group correctly.
- A share-sheet channel is deferred (006 US2).
