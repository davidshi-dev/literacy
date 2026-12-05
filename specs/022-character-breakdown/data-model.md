# Data Model 022: Character Breakdown

## characters (bundled dictionary table, read-only)

One row per character that appears in a dictionary word and has a breakdown (`WITHOUT ROWID`, key `character`).

| Column | Meaning |
|---|---|
| `character` | One character; absent when it has no breakdown (a bare stroke or a part that isn't a character among its parts, or not in cjk-decomp). A radical form part keeps its shape in `part` and adds `equivalent`, the character Unicode links it to (⺮ → 竹); role, gloss and reading come from the equivalent. |
| `layout` | `left-right`, `top-bottom`, `enclosing` (cjk-decomp's across, down, surround and within), or `other` (its repeats and locks). |
| `parts` | JSON array in order: `{"part", "role"}` plus `"reading"` (the part's reading with the character's final) for `sound`, `"gloss"` for `meaning`; `shape` has neither. |

## parts (bundled dictionary table, read-only)

One row per part of a `characters` row that occurs in the first 5,000 words in practice order.

| Column | Meaning |
|---|---|
| `part` | One part; a radical form and its equivalent character are one part (keyed by the equivalent). |
| `meaning` | Its gloss, or NULL (shape only). |
| `rank` | 1, 2, ...: by how many of the first 5,000 words in practice order contain a character with it (a word counts once; ties by code point). |
| `examples` | Up to 5 characters containing it, as one string, in practice order of the first word containing each. |

## CharacterHook (new, in the To Learn store; additive migration)

| Field | Meaning |
|---|---|
| `character`, `languageRaw`, `nativeRaw` | Unique together. |
| `text` | The hook. |
| `edited` | The user wrote or changed it; never rewritten unless the user asks for a new one. |

## PartProgress (removed in SchemaV10, 2026-12-05: part cards are cut; the migration drops the rows)

| Field | Meaning |
|---|---|
| `part`, `languageRaw`, `nativeRaw` | Unique together. |
| memory state | The same fields word cards use for scheduling. |
