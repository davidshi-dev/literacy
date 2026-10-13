# Data Model 011: Word Practice

`SchemaV4`: V3 plus the fields below. Every new attribute is optional or has a default and the new
model is new, so V3 → V4 is a lightweight migration; existing entries start as new words.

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
