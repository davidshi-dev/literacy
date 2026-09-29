# Spec 005: Language Selection (Learning & Native Language)

**Status**: Implemented; device checklist open. **Amends**: 001 (its "learning language" and
"native language" are the pair chosen here).

The user chooses the language they are learning and the language translations are shown in. The
app supports several learning languages behind one language layer, though only Simplified Chinese
is offered today. Neither language is inferred from the phone's system language.

**Decisions** (owner, 2026-09-28):
- The learning language is a setting backed by a pluggable language layer; Simplified Chinese is
  the only one offered.
- The native language is chosen from what on-device translation supports.
- **Each language pair has its own To Learn list.** Switching native language shows that pair's
  list; the other is kept untouched and returns on switching back. Nothing is converted.

## User Stories

### US1 - The app keeps working when the phone's language changes (P1)

1. **Given** native English and the phone's system language set to the learning language, **Then**
   passages translate into English.
2. **Then** the app's own labels stay English (system controls may follow the phone).
3. **Given** a first launch on a phone already set to the learning language, **Then** learning is
   Simplified Chinese and native is English.

### US2 - Choose my native language (P2)

1. **When** "My language" opens, **Then** it lists the supported target languages by name, minus
   the learning language, marks the current one, and says each language has its own list.
2. **Given** a pick without its translation data, **Then** the system download is offered; until
   then the view shows the original with a "download in Settings" notice.
3. **Given** a change, **Then** the next capture uses it; saved entries are unchanged.
4. **Given** a Chinese → English list, **When** switching to French, **Then** the (empty)
   Chinese → French list shows and collects; switching back restores the English list exactly.
5. **Then** definitions stay in the dictionary's language (English), labelled as such when native
   isn't English.

### US3 - See which language I'm learning (P3)

1. **Then** "I'm learning" lists exactly the offered learning languages (today Chinese
   (Simplified)), with the current one selected.
2. **Then** the translated view, setup and empty states name the chosen languages.

### Edge Cases

- Native translation data removed in system settings → treated as missing; never crashes.
- Native language no longer supported → fall back to English and tell the user once.
- Text in both languages on screen → only learning-language words are words; recognizing native
  text must not break learning-language recognition.
- A future second learning language → identically spelled words are separate entries.

## Requirements

- **FR-001**: Store learning and native language as settings, independent of the system language.
- **FR-002**: Defaults: Simplified Chinese → English.
- **FR-003**: Native language is chosen from translation's supported targets, minus the learning
  language.
- **FR-004**: Learning language is chosen from the supported set (today only Simplified Chinese).
- **FR-005**: Recognition, translation, word splitting, lookup, reading, search and "is this a
  learnable word" come from the current learning language, so adding a language means adding one
  language implementation plus its data, not changing the pipeline or screens.
- **FR-006**: Translations are in the native language.
- **FR-007**: A native-language change applies to the next translation without restart and never
  alters saved entries.
- **FR-007a**: Each (learning, native) pair has its own list; list, search, collection and
  de-duplication use only the current pair's; others are kept and return when chosen again.
- **FR-008**: Missing translation data for the current pair is offered for download from settings
  and setup, naming both languages.
- **FR-009**: UI text that names a language uses the current names.
- **FR-010**: The app's UI stays English whatever the system language (localization out of scope).
- **FR-011**: Every saved word records its pair and is unique per pair.
- **FR-012**: All processing stays on-device; choosing a language may only trigger the system's
  translation-data download.

### Key Entities

- **Learning language**: id, display name, and how it recognizes text, splits words, looks up
  words and readings, and decides what is learnable.
- **Language pair**: learning + native language; identifies a To Learn list. Words saved before
  this spec belong to Chinese (Simplified) → English.

## Success Criteria

- **SC-001**: The 001 reference set gives the same passages, translation language and splits with
  the phone's system language set to the learning language as to English.
- **SC-002**: Switching between two installed native languages takes ≤ 3 taps and applies to the
  next capture.
- **SC-003**: No source outside the Simplified Chinese implementation refers to Chinese-specific
  behaviour (Han, pinyin, CC-CEDICT, `zh-Hans`), verified by search.
- **SC-004**: Existing core tests pass unchanged in meaning, plus tests running the pipeline with a
  stand-in second learning language.
- **SC-005**: A week with the phone's system language set to Chinese has no language-related
  problem.

## Assumptions

- Definitions stay English (CC-CEDICT has no other gloss language).
- Settings move with the rest of the app's data when the keyboard (004) needs shared storage.
- Text recognition may not support every native language; it is used only where supported, so
  mixed screens group correctly.
- A share-sheet channel is deferred (002 US2).
