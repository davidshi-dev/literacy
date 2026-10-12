# Spec 010: Word Practice (Flashcards)

**Status**: Draft, awaiting owner approval.
**Depends on**: 001-screenshot-translate-and-capture (the To Learn list and familiarity),
005-language-selection (one list per language pair).

The user practises the words in their To Learn list as short flashcard sessions. The app picks
which words are due using spaced repetition, asks each word as a card, and moves the word's
familiarity from the answers, so the list turns into learning with no setup. Cards show where the
user actually met the word. The practice engine is shared: later routines (an alarm that stops
only after cards are answered, a scrolling feed) run the same sessions, so cards can be answered
in a way the app can check, not only self-graded.

**Decisions** (owner):
- Practice uses only the user's own To Learn words; there is no built-in course.
- The flashcard engine comes before the alarm clock; the alarm is its own spec and reuses this one.

## User Stories

- **US1 (P1) Practise my due words in a short session**: FR-001–FR-006, FR-020, FR-021.
- **US2 (P1) Answer a card and have the app remember how well I know it**: FR-010–FR-012,
  FR-030–FR-034.
- **US3 (P1) See where I met the word**: FR-013–FR-015.
- **US4 (P2) Answer cards the app can check**: FR-016–FR-019.
- **US5 (P2) Stop practising a word I already know**: FR-033, FR-035.
- **US6 (P3) See how practice is going**: FR-022, FR-040, FR-041.

## Edge Cases

- To Learn list empty, or every word fully familiar → practice says there is nothing to practise
  and how words are collected; no session starts.
- Fewer than four words in the list → choose-meaning cards fill choices from the dictionary.
- Two words share the same meaning → never offered as choices on the same card.
- A word with several readings (a polyphone) → the card shows every reading, as the list detail
  does.
- A word deleted, or its familiarity set by hand, during a session → the session skips it from
  then on; answers already given stay recorded.
- Session left mid-way → answers given so far are kept; the next session continues from the
  schedule.
- The user switches language pair → practice uses that pair's list only.
- No practice for weeks → overdue words are ordered most overdue first; nothing is lost or reset.

## Requirements

**Sessions**

| ID | Requirement |
|---|---|
| FR-001 | Practice is reached from the main screen in one tap and shows how many words are due. |
| FR-002 | A session asks up to 20 cards: due words first (most overdue first), then new words. |
| FR-003 | At most 10 new words enter practice per day; a word is new until its first answer. |
| FR-004 | New words enter most-seen first (sighting count), then oldest first sighting. |
| FR-005 | Words at familiarity 5 (Fully familiar) are never asked. |
| FR-006 | A word answered wrong in a session is asked once more before the session ends. |

**Cards**

| ID | Requirement |
|---|---|
| FR-010 | A recognise card shows the word in the learning language; the reading aid is hidden until revealed. |
| FR-011 | Revealing shows the reading, the definitions and one sighting of the word. |
| FR-012 | After revealing, the user grades the card as "Forgot" or "Knew". |
| FR-013 | A tap on a revealed word's sighting opens the word's detail from the To Learn list. |
| FR-014 | The sighting shown is the newest one with a translation, or the newest if none has one: passage text, its translation, and its crop if it has one. |
| FR-015 | The word is highlighted within its passage. |
| FR-016 | A choose-meaning card shows the word and four meanings, one correct; the user taps one and is told at once if it was right, and shown the right one if not. |
| FR-017 | Wrong choices are meanings of other words in the same list, else from the dictionary, and never a meaning identical to the correct one. |
| FR-018 | Recognise and choose-meaning cards are produced and graded by the same engine, so any routine can ask for checked cards only. |
| FR-019 | A routine can run a session of a given length and card kind and learn whether each answer was right. |

**Session end**

| ID | Requirement |
|---|---|
| FR-020 | The session ends after its last card, or when the user leaves; leaving needs no confirmation. |
| FR-021 | Every answer is saved as soon as it is given. |
| FR-022 | A summary after the session shows cards answered, how many right, and words whose familiarity changed. |

**Memory and familiarity**

| ID | Requirement |
|---|---|
| FR-030 | Each word keeps a memory state and a next-due time, set by a published spaced-repetition model targeting 90% recall. |
| FR-031 | "Knew" or a right choice pushes the next due time later; "Forgot" or a wrong choice brings it back within the session and shortens the interval. |
| FR-032 | Familiarity 1-4 follows the memory state: the longer the word is expected to be remembered, the higher the familiarity. |
| FR-033 | Setting familiarity by hand resets the word's schedule to match that level; setting 5 removes it from practice. |
| FR-034 | Each answer is recorded with its time, card kind and result. |
| FR-035 | A card offers "I know this", which sets familiarity 5 without grading. |

**Progress**

| ID | Requirement |
|---|---|
| FR-040 | The practice screen shows words due now, new words left today, and words practised today. |
| FR-041 | The To Learn list detail shows the word's next due time and its last five answers. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | From the main screen to the first card takes ≤ 2 taps. |
| SC-002 | The next card appears within 0.3 s of answering, on a list of 5,000 words. |
| SC-003 | A 20-card recognise session takes a typical user ≤ 3 minutes. |
| SC-004 | No answered card is lost when the app is closed mid-session (yes/no). |
| SC-005 | Over 4 weeks of daily use, ≥ 80% of review answers are right (the schedule is neither too easy nor too hard). |
| SC-006 | A routine can run a checked-only session without the practice screen (yes/no, by test). |

## Assumptions

- v1 scope: English native, Simplified Chinese learning; definitions come from the dictionary
  already bundled; nothing new is downloaded.
- Practice data (memory state, answers) is stored on-device with the To Learn list, never leaves
  the device, and is deleted with its entry. The stored-list change needs a migration.
- Practice sends nothing; no account is needed.
- Session length 20, new-word limit 10 per day and 90% target recall are fixed in v1, not
  settings.
- Streaks, goals, reminders, sound, and further card kinds (choose the word, reading, cloze,
  listening, writing) are later specs or edits to this one.

