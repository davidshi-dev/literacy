# Spec 011: Word Practice (Flashcards)

**Status**: Approved · Partly met (4 of 8 stories met). The practice engine, the three card kinds, the
schedule, setup and settings are built and checked by unit tests and simulator flows; what is not yet checked is
under **Open** in Stories 2, 3, 6 and 8.
**Depends on**: screenshot capture (the To Learn list and familiarity), language selection (one list
per language pair), speak words (hearing a word).

The user practises the words in their To Learn list as short flashcard sessions. The app picks
which words are due using spaced repetition, asks each word as a card, and moves the word's
familiarity from the answers, so the list turns into learning with no setup. Cards use the passages
where the user actually met the word. Other routines (the alarm, the app gate, the watch) run the
same sessions, so some cards are checked by the app rather than self-graded.

**Decisions** (owner):
- Practice uses only the user's own To Learn words; there is no built-in course.
- This practice engine comes before the alarm and every other routine, which reuse it.
- Practice answers move familiarity automatically; the user can still set it by hand.
- Card kinds: read (recall the meaning in the user's own passage), write the reading, choose the
  meaning.
- Practice preferences are chosen in first-run setup and can be changed in settings.
- Familiarity follows the run of consecutive right answers, not the scheduler's memory estimate.
- The practice day rolls over at local midnight.
- "I know this" can be undone for the rest of the session.
- When nothing is due and the daily limit is used up, the user can learn more new words beyond it.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Practise my due words in a short session (P1) · Met

- Practice is one tap from the main screen and shows how many words are due.
- A session asks up to the chosen number of cards: due words first, most overdue first, then new
  words.
- At most the chosen number of new words enter practice per day; the day rolls over at local
  midnight, and a word is new until its first answer.
- New words enter most-seen first, then by oldest first sighting.
- Words at familiarity 5 (Fully familiar) are never asked.
- When nothing is due and today's new-word limit is used up, the practice screen says nothing is due
  and when the next word is, and offers "Learn more new words": a session of new words beyond the
  daily limit, answered and scheduled as usual.
- Card kinds rotate through the enabled kinds; a word answered wrong is asked once more, as the same
  kind, before the session ends.
- A session ends after its last card or when the user leaves, with no confirmation; every answer is
  saved as soon as it is given.
- Targets:
  - From the main screen to the first card takes ≤ 2 taps.
  - The first card appears within 0.5 s of starting and the next within 0.3 s of answering, on a
    list of 5,000 words; choosing cards runs off the main actor.
  - No answer is lost when the app is closed mid-session (yes/no).

### Story 2: Read the word where I met it and recall its meaning (P1) · Partly met

- A read card shows a passage where the user met the word, with the word highlighted and no reading
  aid or translation: the newest sighting with a translation, or the newest if none has one, with
  its crop if it has one.
- Revealing shows the word's reading, its definitions, the passage's translation and a control that
  speaks the word.
- After revealing, the user grades the card "Forgot" or "Knew".
- Tapping the revealed word opens its To Learn detail.
- Targets:
  - Answering a read card takes 2 taps (reveal, grade).
- **Open**: no flow yet opens the To Learn detail from the revealed word or asserts that no reading aid or
  translation shows before revealing.

### Story 3: Write the word's reading (P1) · Partly met

- A write-the-reading card shows the word and asks the user to type its reading aid (pinyin for
  Chinese).
- The answer is right if it matches any of the word's readings; tones may be typed as marks or
  digits, and case, spacing and the language's usual spelling variants (ü typed as v) are ignored.
- A "Don't know" control shows the right reading and definitions and counts as a wrong answer.
- After answering, the card shows the right reading, marks the wrong syllables and shows the
  definitions.
- Targets:
  - Every typed reading that differs from a dictionary reading only by tone style, case, spacing or
    a spelling variant is accepted (yes/no).
- **Open**: no flow yet asserts that the card marks the wrong syllables and shows the definitions after an answer.

### Story 4: Choose the word's meaning (P1) · Met

- A choose-meaning card shows the word and four meanings, one right; a tap says at once whether it
  was right and shows the right one.
- Wrong meanings come from other words in the same list, else from the dictionary, and are never
  identical to the right one.
- Targets:
  - Answering takes 1 tap.

### Story 5: The app remembers how well I know each word (P1) · Met

- Each word keeps a memory state and a next-due time, set by a published spaced-repetition model
  targeting 90% recall.
- A right answer pushes the next due time later; a wrong one shortens the interval.
- Familiarity 1–4 follows the word's run of consecutive right answers: 0–1 is 1, 2 is 2, 3–4 is 3,
  5 or more is 4.
- A wrong answer ends the run; it starts again from 0.
- Setting familiarity by hand resets the word's run and schedule to the start of that level (1: run
  of 0, 2: 2, 3: 3, 4: 5); setting 5 removes it from practice.
- Every card offers "I know this", which sets familiarity 5 without grading; it is not counted as
  an answer in the session summary, but the word counts as practised today and as changed.
- Undo is offered right after "I know this", until the session ends, and restores the word's
  previous familiarity and schedule.
- Each answer is recorded with its time, card kind and result.
- The repeat of a word answered wrong is recorded but doesn't change its run or next due time.
- Targets:
  - A simulated month of answers right 80% of the time keeps due words per day under 3× the
    new-word limit (yes/no).
  - Undoing "I know this" takes 1 tap.

### Story 6: Choose how I practise when I set up the app (P2) · Partly met

- First-run setup has a practice step; the same choices are in settings afterwards.
- Each card kind can be turned on or off; at least one stays on; all are on by default.
- Cards per session is 10, 20 or 30 (default 20); new words per day is 5, 10 or 20 (default 10).
- A changed preference applies from the next session.
- **Open**: no flow yet walks the practice step in first-run setup.

### Story 7: Other routines reuse practice (P2) · Met

- Write-the-reading and choose-meaning are checked kinds: the app, not the user, decides whether the
  answer was right.
- A routine can run a session with its own length, card kinds, number of meanings to choose from
  (2 or 4) and word order (most due first, or best known first), independent of the practice
  preferences, and learns whether each answer was right.
- When the To Learn list has fewer words than a routine's session needs, the session is filled with
  the dictionary's most common words; answers to those are not recorded.

### Story 8: See how practice is going (P3) · Partly met

- A summary after each session shows cards answered, how many were right, and words whose
  familiarity changed.
- The practice screen shows words due now, new words left today and words practised today.
- A word's To Learn detail shows its next due time and its last five answers.
- **Open**: no flow yet checks the summary after a session or the detail's next due time and last five answers.

## Edge Cases

- To Learn list empty, or every word fully familiar → practice says there is nothing to practise
  and how words are collected; no session starts.
- A word whose sightings are all typed → the read card uses the inserted text as its passage.
- A word whose passage is no longer available → the read card shows the word alone, with no
  passage, and works the same way.
- Fewer than four words in the list → choose-meaning fills choices from the dictionary.
- A word with several readings → reveals show every reading; any one is accepted when writing it.
- A learning language with no reading aid → write-the-reading is not offered.
- A word deleted, or its familiarity set by hand, during a session → the session skips it from then
  on; answers already given stay recorded.
- No practice for weeks → overdue words come most overdue first; nothing is lost or reset.

## Key Entities

- **Memory state**: per To Learn entry: how well the word is expected to be remembered, its
  difficulty, its run of consecutive right answers, and its next due time.
- **Answer**: one card answered: entry, time, card kind, right or wrong.
- **Practice preferences**: enabled card kinds, cards per session, new words per day.

## Assumptions

- v1 scope: English native, Simplified Chinese learning; definitions come from the bundled
  dictionary; nothing is downloaded.
- Practice data stays on-device with the To Learn list, is deleted with its entry, and needs a
  migration of the stored list. Practice sends nothing and needs no account.
- Target recall (90%) is fixed, not a preference.
- Streaks, goals and rewards come with the battle pass (`docs/vision.md`), not here.
