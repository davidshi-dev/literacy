# Data Model 022: Character Breakdown

## characters (bundled dictionary table, read-only)

| Column | Meaning |
|---|---|
| `character` | One character; absent when it has no breakdown (strokes only, or a part that isn't a character). |
| `layout` | left-right, top-bottom, enclosing (cjk-decomp's top-level layout). |
| `parts` | Ordered parts, each with its role (meaning, sound, shape) and its gloss or reading. |

## parts (bundled dictionary table, read-only)

| Column | Meaning |
|---|---|
| `part` | One part. |
| `meaning` | Its gloss, or none (shape only). |
| `rank` | By how many of the first 5,000 words in practice order contain it. |
| `examples` | A few characters containing it, most common first. |

## CharacterHook (new, in the To Learn store; additive migration)

| Field | Meaning |
|---|---|
| `character`, `languageRaw`, `nativeRaw` | Unique together. |
| `text` | The hook. |
| `edited` | The user wrote or changed it; never rewritten unless the user asks for a new one. |

## PartProgress (new, in the To Learn store; additive migration)

| Field | Meaning |
|---|---|
| `part`, `languageRaw`, `nativeRaw` | Unique together. |
| memory state | The same fields word cards use for scheduling. |
