# Spec 011: Word Practice (Flashcards)

**Status**: Approved · Partly met (6 of 11 stories met; story 11 is a draft, not yet approved). The practice engine, the three recall card kinds, the
schedule, setup, settings and the word detail are built and checked by unit tests and simulator flows; the phone checks in
`quickstart.md` are open.
**Depends on**: screenshot capture (the To Learn list and familiarity), language selection (one list
per language pair), speak words (hearing a word).

The user practises the words in their To Learn list as short flashcard sessions. The app picks
which words are due using spaced repetition, asks each word as a card, and moves the word's
familiarity from the answers, so the list turns into learning with no setup. Cards use the sentences
where the user actually met the word, when they are good examples. Other routines (the alarm, the app gate) run the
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
- Writing a reading is checked by its letters only; the tones are not checked.
- A hint shows a random good sentence on every card kind, then its reading aid on a second tap; using it doesn't
  change grading.
- Once a word is at familiarity 2 it is also practised in sentences: writing, writing in the reading aid,
  translating and filling the gap. The phone's on-device language model comments on a sentence; the user grades it. Written sentences are
  not saved.
- Practice has a Feed mode that feels like doomscrolling: one item per screen, a vertical swipe to the next,
  endless. Today's session is unchanged (owner, 2026-12-13).

## User Stories

### Story 1: Practise my due words in a short session (P1) · Met

- Practice is a tab of the bottom bar (002) and shows how many words are due.
- A session asks up to the chosen number of cards: due words first, most overdue first, then new
  words.
- At most the chosen number of new words enter practice per day; the day rolls over at local
  midnight, and a word is new until its first answer.
- New words enter easiest word level first (word levels), then most-seen first, then by oldest first
  sighting.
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

**Open**: the word-level order's first-card time is unmeasured on the phone.

### Story 2: Read the word where I met it and recall its meaning (P1) · Partly met

- A read card shows one sentence holding the word, with the word highlighted and no reading aid or
  translation. Each sighting is cut to the sentence holding the word, with its crop only when the
  sentence is the whole sighting.
- A sentence is a good example when its words are on average as common as those of ordinary sentences
  of the learning language with as many words; the line is drawn from a bundled corpus of ordinary
  sentences, not tuned by hand.
- Successive read cards of a word rotate through its good sentences, best first.
- A word with no good sentence of its own uses a good sentence from the bundled corpus; with none
  there either, the card shows the word alone.
- Revealing shows the word's reading, its definitions, the sentence's translation and a control that
  speaks the word.
- After revealing, the user grades the card "Forgot" or "Knew".
- Tapping the revealed word opens its To Learn detail.
- In a practice session, a read card opens the microphone when it shows and the user says the highlighted
  word. What is heard is compared with the word's reading syllable by syllable, tones included; a
  homophone said with the right tones counts as right. A match reveals the card and grades it "Knew"; a
  mismatch reveals it with what was heard (pinyin with tones) beside the right reading, and the user grades
  it. Tapping Reveal instead counts as "Forgot". With the microphone or speech permission refused, the card
  says so and works by tap. The microphone closes on Talk's pause rule (013); recognition and the tone
  check run on the device and no audio is kept. Alarm and app gate read cards are unchanged (owner,
  2026-12-05). Not met: waits on the tone check (013 R2).
- Targets:
  - Answering a read card takes 2 taps (reveal, grade).
  - Choosing the sentence keeps the first card within Story 1's 0.5 s on a 5,000-word list (yes/no).

**Open**: the first-card time with a bundled sentence is unmeasured on the phone.

### Story 3: Write the word's reading (P1) · Met

- A write-the-reading card shows the word and asks the user to type its reading aid (pinyin for
  Chinese).
- The answer is right if its letters match any of the word's readings; tones are not checked (typed
  or left out, as marks or digits), and case, spacing and the language's usual spelling variants (ü
  typed as v) are ignored.
- A "Don't know" control shows the right reading and definitions and counts as a wrong answer.
- After answering, the card shows the right reading, marks the wrong syllables and shows the
  definitions.
- Targets:
  - Every typed reading that differs from a dictionary reading only by tones, case, spacing or a
    spelling variant is accepted (yes/no).

### Story 4: Choose the word's meaning (P1) · Met

- A choose-meaning card shows the word and four meanings, one right, with no reading aid; a tap says at
  once whether it was right and shows the right one and the word's reading (pinyin for Chinese).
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

### Story 6: Choose how I practise when I set up the app (P2) · Met

- First-run setup has a practice step; the same choices are in settings afterwards.
- Each card kind can be turned on or off; at least one stays on; all are on by default.
- Cards per session is 10, 20 or 30 (default 20); new words per day is 5, 10 or 20 (default 10).
- A changed preference applies from the next session.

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
- The practice screen shows words due now, new words left today and words practised today, in the one overview block with the week's summary line (020).
- A word's To Learn detail shows its next due time and its last five answers.
- A sentence from the user's own captures can be deleted from the card (001 Story 12).
- The card's sentence can be reported as a word report, picking its wrong words (008 Story 2).
- Any card has Feedback: a bug or feature report (006), the user picks which, with a typed note, holding the
  card's word, card kind and sentence.

### Story 9: Ask for an example sentence (P2) · Partly met

- Write-the-reading and choose-meaning cards offer a "Hint" control; it shows one good sentence
  holding the word, with the word highlighted and no reading aid or translation. Tapping Hint again adds the
  reading aid over every word of that sentence except the highlighted one; after that the control is used up.
- On a read card, "Hint" replaces the shown sentence with a different good sentence.
- The sentence is picked at random from all the word's good sentences (Story 2's rule): its own and
  the bundled corpus's together.
- With no good sentence to show, the control is disabled and says there is no example sentence for
  this word.
- Using a hint, the reading aid after the second tap too, doesn't change grading: the answer is recorded and scheduled as usual (Story 5).
- Routines that run practice sessions (Story 7, the alarm) offer the hint on their cards too.
- A hint's sentence from the user's own captures can be deleted from it (001 Story 12).
- On a practice or alarm card, a hint's or a reading card's sentence can be hidden: it is never shown again on a card or as a hint on
  this phone, and nothing is sent. The gate's blocking screen has no hide.
- Targets:
  - Showing a hint takes 1 tap.
  - The hint appears within Story 1's 0.3 s; picking it runs off the main actor.

### Story 10: Use the word in a sentence (P2) · Partly met

- Words at familiarity 2 or higher also get sentence cards; they join the rotation of enabled card kinds.
- Four sentence card kinds:
  - Write a sentence: the card shows the word; the user writes a sentence of their own using it.
  - Translate: the card shows the native-language translation of one of the word's good sentences (Story 2); the
    user writes it in the learning language.
  - Write in the reading aid: the card shows the word; the user types a sentence of their own using it in the
    reading aid alone (pinyin for Chinese), tones optional.
  - Fill the gap: the card shows the sentence's translation in the user's language above it, and the sentence with
    the word blanked out; the user types the word. A fill-the-gap card is built only for a sentence whose
    translation exists when the card is built (as translate cards are).
- Fill the gap is a checked kind: right when the typed text is the word, ignoring spacing. It offers no hint.
  Its sentence carries the same controls as a hint's: delete or hide (001 Story 12) and Report word (008 Story 2).
- After a write, reading-aid or translate card is submitted, it shows the user's sentence, a comment from the phone's
  on-device language model (whether the sentence is right, and one line on its main problem) and, on a translate
  card, the original sentence. The user grades it "Forgot" or "Knew"; the comment is advice and is not recorded as
  the grade.
- Grading never waits for the comment; until it arrives the card says it is checking. When the phone has no
  language model for the learning language, the card says so and the user grades without a comment.
- Write, reading-aid and translate cards are self-graded, so routines (Story 7) don't offer them; fill the gap is offered
  like the other checked kinds.
- A sentence the user writes or translates is not saved: once graded it is gone and only the grade is recorded. It
  is never listed with the word and never used as an example on a card or hint.
- The four sentence kinds are on by default, including on an install that already chose its card kinds.
- Targets:
  - Grading is offered as soon as a sentence is submitted, whether or not the comment has arrived (yes/no).
  - The comment's time from submitting is read by a UI-flow probe (`comment-ms`); the model runs off the main actor. Its
    budget is set once measured on the phone.
  - Nothing the user types leaves the phone (yes/no).

**Open:** the first-card, next-card and comment times are sent as usage events (`practiceFirstCard`, `practiceNextCards`, `practiceComment`, 007 Story 7), but their numbers are unmeasured on the phone;
the model's wording for Chinese and whether it reads tone-free pinyin are phone checks.

### Story 11: Scroll an endless feed of my words (P3) · Not met

- Draft: clarified with the owner, not yet approved; nothing is built until it is.
- Feed is chosen from Practice and shows one item per screen; a vertical swipe moves to the next.
- Items are cards of the enabled kinds, mixed with passages: one of the user's sightings with its crop,
  reading and translation, to read without answering.
- Due words come first, then new words, then words practised longest ago, so the feed never ends.
- An answered card counts as practice; swiping past an unanswered card skips it without grading.
- A double-tap on a passage, or its visible "Seen" button (for VoiceOver), marks its words as seen today
  without grading.
- The feed shows time spent and words practised today. An optional daily feed limit (off by default) shows a
  stop screen that can be dismissed.
- Targets:
  - The next item appears within 0.2 s of a swipe; the next 5 items are prepared ahead, off the main actor.
  - At least 1 in 3 items is a card that counts as practice (yes/no over 100 items).

## Edge Cases

- To Learn list empty, or every word fully familiar → practice says there is nothing to practise
  and how words are collected; no session starts.
- A word whose sightings are all typed → the read card uses the inserted text as its passage.
- A word whose passage is no longer available → the read card shows the word alone, with no
  passage, and works the same way.
- Fewer than four words in the list → choose-meaning fills choices from the dictionary.
- A word with several readings → reveals show every reading; any one is accepted when writing it.
- A learning language with no reading aid → write-the-reading and write-in-the-reading-aid are not offered.
- A word deleted, or its familiarity set by hand, during a session → the session skips it from then
  on; answers already given stay recorded.
- No practice for weeks → overdue words come most overdue first; nothing is lost or reset.
- Feed with an empty To Learn list → it explains how words are collected.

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
