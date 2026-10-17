# Data model 004: Keyboard (Type & Capture)

The To Learn schema (`SchemaV2`) does not change. What is new is how a keyboard sighting fills it.

## Keyboard sighting (an `Occasion`)

| Field | Value |
|---|---|
| `origin` | `.keyboard` |
| `text` | the inserted text (a word, phrase or sentence), Story 3 |
| `reading` | `language.sentenceReading` of the inserted text |
| `translation` | the text the user typed in the native language, Story 3 |
| `cropJPEG` | nil |
| `capturedAt` | insertion time |
| `entries` | one per dictionary word in `text` that the language finds learnable, Story 3 |

Unlike a screenshot passage, an occasion whose text is already in the list is still recorded, so a
repeat insertion adds a sighting (`VocabularyStore.collect` skips duplicate text only for
`.screenshot`). Deleting an entry follows the existing orphan rule.

## Dictionary database (`cedict.sqlite`)

- `entries` gains `frequency INTEGER NOT NULL DEFAULT 0` and `sense_count INTEGER NOT NULL DEFAULT 0`.
- `sense_fts`: one FTS5 row per lowercase sense, `(sense, entry_id UNINDEXED)`,
  `tokenize='porter unicode61'`, `columnsize=0`. Exact, prefix and stemmed whole-word matches all
  query it.
- `meta` records the frequency source and release.

## Shared settings

The group's `UserDefaults` suite (`group.com.davidshi.literacy`) holds `language.learning`,
`language.native` and `language.fellBack`, the keys `LanguageSettingsStore` already uses. On the
first launch with the group, the old values are copied over once.

## Store migration

`StoreMigration.run(legacy:, group:)`: if the group has no store file and the legacy folder has one,
move the store, `-wal`, `-shm` and `.Vocabulary_SUPPORT`; open the result and compare entry and
occasion counts with the legacy store before deleting the legacy files. States: `notNeeded`,
`moved(entries:, occasions:)`, `kept` (counts differ, legacy files left in place).

## Learned choices (typing mode)

Not part of the To Learn schema. librime's user dictionary, kept in the App Group folder
`rime/user`, one row per chosen phrase: the letters typed, the text chosen, a commit count and the
last-used tick. Written only when a typing candidate is chosen (Story 4); never contains the field's
text (Story 4). "Clear learned choices" empties the folder and leaves a stamp in the shared defaults (`keyboard.learnedChoicesCleared`), which a running keyboard compares each time it appears.

## Typing data (read only)

`literacy_pinyin` schema and its compiled tables (`.table.bin`, `.prism.bin`, `.reverse.bin`), built
from CC-CEDICT readings and jieba frequencies by `tools/build_rime_dict.py`; shipped in the `RimeEngine`
resources and opened read-only.
