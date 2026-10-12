# Spec 010: Word Practice (Flashcards)

**Status**: Draft, awaiting owner approval.
**Depends on**: 001-screenshot-translate-and-capture (the To Learn list and familiarity),
005-language-selection (one list per language pair).

The user practises the words in their To Learn list as short flashcard sessions. The app picks
which words are due using spaced repetition, asks each word as a card, and moves the word's
familiarity from the answers, so the list turns into learning with no setup. Cards use the
passages where the user actually met the word. The practice engine is shared: later routines (an
alarm, a feed, a conversation) run the same sessions, so some cards are checked by the app, not
self-graded.

**Decisions** (owner):
- Practice uses only the user's own To Learn words; there is no built-in course.
- The flashcard engine comes before the alarm clock; the alarm is its own spec and reuses this one.
- Practice answers move familiarity automatically; the user can still set it by hand.
- v1 card kinds: read (comprehension in the user's own passage), write the reading, choose the
  meaning.
- Practice preferences are chosen in first-run setup and can be changed in settings.

## User Stories

- **US1 (P1) Practise my due words in a short session**: FR-001–FR-006, FR-030, FR-031.
- **US2 (P1) Read the word where I met it and recall its meaning**: FR-010–FR-014.
- **US3 (P1) Write the word's reading**: FR-015–FR-017.
- **US4 (P1) Choose the word's meaning**: FR-018, FR-019.
- **US5 (P1) The app remembers how well I know each word**: FR-040–FR-045.
- **US6 (P2) Choose how I practise when I set up the app**: FR-050–FR-053.
- **US7 (P2) Other routines reuse practice**: FR-020, FR-021.
- **US8 (P3) See how practice is going**: FR-032, FR-060, FR-061.

## Edge Cases

- To Learn list empty, or every word fully familiar → practice says there is nothing to practise
  and how words are collected; no session starts.
- A word whose sightings are all typed (keyboard) → the read card uses the typed text as its
  passage.
- Fewer than four words in the list → choose-meaning fills choices from the dictionary.
- Two words share the same meaning → never offered as choices on the same card.
- A word with several readings (a polyphone) → reveals show every reading; any one is accepted
  when writing it.
- A learning language with no reading aid → write-the-reading is not offered for it.
- A word deleted, or its familiarity set by hand, during a session → the session skips it from
  then on; answers already given stay recorded.
- The user switches language pair → practice uses that pair's list only.
- No practice for weeks → overdue words are ordered most overdue first; nothing is lost or reset.

## Requirements

**Sessions**

| ID | Requirement |
|---|---|
| FR-001 | Practice is reached from the main screen in one tap and shows how many words are due. |
| FR-002 | A session asks up to the chosen number of cards: due words first (most overdue first), then new words. |
| FR-003 | At most the chosen number of new words enter practice per day; a word is new until its first answer. |
| FR-004 | New words enter most-seen first (sighting count), then oldest first sighting. |
| FR-005 | Words at familiarity 5 (Fully familiar) are never asked. |
| FR-006 | Each card's kind rotates through the enabled kinds; a word answered wrong is asked once more, as the same kind, before the session ends. |

**Cards**

| ID | Requirement |
|---|---|
| FR-010 | A read card shows a passage where the user met the word, with the word highlighted, and no reading aid or translation. |
| FR-011 | The passage shown is the newest sighting with a translation, or the newest if none has one, with its crop if it has one. |
| FR-012 | Revealing shows the word's reading, its definitions and the passage's translation. |
| FR-013 | After revealing, the user grades the card "Forgot" or "Knew". |
| FR-014 | A tap on a revealed card opens the word's detail from the To Learn list. |
| FR-015 | A write-the-reading card shows the word and asks the user to type its reading aid (pinyin for Chinese). |
| FR-016 | The answer is right if it matches any of the word's readings; tones may be typed as marks or digits, and case, spacing and the language's usual spelling variants (ü as v) are ignored. |
| FR-017 | After answering, the card shows the right reading, marks which syllables were wrong, and shows the definitions. |
| FR-018 | A choose-meaning card shows the word and four meanings, one right; a tap says at once whether it was right and shows the right one. |
| FR-019 | Wrong meanings come from other words in the same list, else from the dictionary, and are never identical to the right one. |
| FR-020 | Write-the-reading and choose-meaning are checked kinds: the app, not the user, decides if the answer was right. |
| FR-021 | A routine can run a session with its own length, card kinds and number of meanings to choose from (2 or 4), independent of the practice preferences, and learns whether each answer was right. |

**Session end**

| ID | Requirement |
|---|---|
| FR-030 | A session ends after its last card or when the user leaves; leaving needs no confirmation. |
| FR-031 | Every answer is saved as soon as it is given. |
| FR-032 | A summary after the session shows cards answered, how many right, and words whose familiarity changed. |

**Memory and familiarity**

| ID | Requirement |
|---|---|
| FR-040 | Each word keeps a memory state and a next-due time, set by a published spaced-repetition model targeting 90% recall. |
| FR-041 | A right answer pushes the next due time later; a wrong one shortens the interval. |
| FR-042 | Familiarity 1–4 follows the memory state: the longer the word is expected to be remembered, the higher the familiarity. |
| FR-043 | Setting familiarity by hand resets the word's schedule to match that level; setting 5 removes it from practice. |
| FR-044 | Each answer is recorded with its time, card kind and result. |
| FR-045 | Every card offers "I know this", which sets familiarity 5 without grading. |

**Preferences**

| ID | Requirement |
|---|---|
| FR-050 | First-run setup has a practice step; the same choices are in settings afterwards. |
| FR-051 | The user turns each card kind on or off; at least one stays on; all are on by default. |
| FR-052 | The user picks cards per session (10, 20 or 30; default 20) and new words per day (5, 10 or 20; default 10). |
| FR-053 | A changed preference applies from the next session. |

**Progress**

| ID | Requirement |
|---|---|
| FR-060 | The practice screen shows words due now, new words left today, and words practised today. |
| FR-061 | The To Learn list detail shows the word's next due time and its last five answers. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | From the main screen to the first card takes ≤ 2 taps. |
| SC-002 | The next card appears within 0.3 s of answering, on a list of 5,000 words. |
| SC-003 | A 20-card session takes a typical user ≤ 4 minutes. |
| SC-004 | No answered card is lost when the app is closed mid-session (yes/no). |
| SC-005 | Over 4 weeks of daily use, ≥ 80% of review answers are right. |
| SC-006 | Every typed reading that differs from a dictionary reading only by tone style, case, spacing or a spelling variant is accepted (yes/no, by test). |

## Assumptions

- v1 scope: English native, Simplified Chinese learning; definitions come from the dictionary
  already bundled; nothing new is downloaded.
- Practice data (memory state, answers) stays on-device with the To Learn list, is deleted with its
  entry, and needs a migration of the stored list. Practice sends nothing and needs no account.
- Target recall (90%) is fixed, not a preference.
- Streaks, goals, reminders, sound, and further card kinds (choose the word, cloze, listening,
  handwriting) are later specs or edits to this one.
