# Data Model 011: Word Practice

`SchemaV4`: V3 plus the fields below. Every new attribute is optional or has a default and the new
model is new, so V3 → V4 is a lightweight migration; existing entries start as new words. A migrated entry at familiarity 1–4 has `run` 0 and no
`stability`; its first answer seeds `run` from its familiarity (1: 0, 2: 2, 3: 3, 4: 5) before
applying the answer, so a word the owner set to 4 does not fall to 1 after one right answer.

## WordEntry (added fields)

| Field | Type | Meaning |
|---|---|---|
| `stability` | `Double?` | Days the word is expected to stay at 90% recall; nil = never answered. |
| `difficulty` | `Double?` | FSRS difficulty, 1–10. |
| `run` | `Int` | Consecutive right answers, default 0; sets familiarity 1–4 (research R2). |
| `dueAt` | `Date?` | Next due time; nil = new or fully familiar. Indexed. |
| `lastAnsweredAt` | `Date?` | Time of the latest answer. |
| `introducedAt` | `Date?` | Time of the first answer; counts new words per day. |
| `answers` | `[PracticeAnswer]` | Cascade delete with the entry. |

Indexes: `dueAt` (due queries) and `introducedAt` (new words today). New words are fetched by
`sightingCount` descending then `createdAt`, limited, never a full scan per card.

A practice day is the local calendar day of `introducedAt` (research R6).

`learningStatus` gains `.learning` (set by the first answer) beside `.new`. Familiarity stays the
stored 1–5 value, written by the scheduler (research R2) or by hand.

## PracticeAnswer (new)

| Field | Type | Meaning |
|---|---|---|
| `id` | `UUID` | Unique. |
| `entry` | `WordEntry` | The word answered. |
| `answeredAt` | `Date` | When. |
| `kindRaw` | `String` | `read`, `writeReading`, `chooseMeaning`. |
| `correct` | `Bool` | Right or wrong. |

## Practice preferences (shared defaults, not the store)

| Key | Default |
|---|---|
| `practice.kinds` | all three |
| `practice.sessionLength` | 20 |
| `practice.newPerDay` | 10 |

## State

new (`dueAt` nil, no answers) → learning (first answer sets `introducedAt`, `dueAt`) → each answer
moves `stability`, `run`, `dueAt` and familiarity 1–4 (a wrong answer sets `run` to 0; the repeat of
a wrong word changes none of them) → familiarity 5 by hand or "I know this" clears `dueAt`; setting
1–4 by hand sets `run`, `stability` and `dueAt` from that level (research R2). Undoing "I know this"
restores the previous values from the session's snapshot.

## Phase 13: SchemaV5 (read-card rotation)

V4 plus one field, lightweight migration (the field is defaulted; V4 is copied unchanged to `SchemaV4.swift` like
`SchemaV2.swift`).

| Field | Type | Meaning |
|---|---|---|
| `PracticeAnswer.isRepeat` | `Bool`, default `false` | The answer was a wrong word's repeat (`updatesMemory == false`). Read-card rotation counts the word's read answers where this is false (research R9). Rows from before V5 are `false`. |

Dictionary (build outputs, not the store): `cedict.sqlite` `meta.sentence_lines` (the pass lines, a JSON array of numbers: entry n - 1 is the line for sentences of n words, the last for longer ones) and the new
`sentences.sqlite` (`sentences(id INTEGER NOT NULL, text TEXT NOT NULL, score REAL NOT NULL)`: `id` is the Tatoeba id and is
shared by the sentences cut from one row; each text occurs once) with `n INTEGER PRIMARY KEY` (numbers them from 1) and
`sentence_words(word TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (word, n)) WITHOUT ROWID`: each Han word the kit's
segmenter cuts out of a sentence, so a lookup is one indexed query (round 2 of U5b: an `instr` scan matched thousands of
rows for a character inside longer words, 什 308 ms).

## Phase 15: SchemaV6 (own sentences, Story 10)

V5 plus one new model; lightweight migration (a model is added, nothing existing changes; V5 is copied unchanged to
`SchemaV5.swift`). Existing entries, sightings and answers carry over untouched and start with no sentences.

### OwnSentence (new)

| Field | Type | Meaning |
|---|---|---|
| `id` | `UUID` | Unique. |
| `entry` | `WordEntry?` | The word it was written for. Cascade delete with the entry (the inverse `WordEntry.ownSentences`, default `[]`). |
| `text` | `String` | What the user typed, as submitted. |
| `original` | `String?` | Translate cards: the sentence that was translated. |
| `kindRaw` | `String` | `writeSentence`, `writeSentenceReading` or `translate`. |
| `knew` | `Bool` | The user's grade. |
| `writtenAt` | `Date` | When it was graded. |

`PracticeAnswer.kindRaw` takes the four new raw values; no change. The model's comment is not stored. A kept sentence can be deleted from the word's detail (`deleteOwnSentence`); the word's answers stay. A sentence is an
example for read cards and hints when `knew`, `kind` is not `writeSentenceReading`, it contains the word and
`goodSentenceScore` passes (computed on read). Only graded sentences are kept.
