# Research 010: Word Practice

Brainstorm and competitor survey behind `spec.md`. Nothing here is a requirement.

## The problem

Phase 1 fills the To Learn list with every word the user meets, with zero effort. A list is not
learning. Phase 2 (`docs/vision.md`) needs one engine that turns the list into practice, which
several routines can then call: an alarm, a feed, a competition. Every one of those needs the
same three things, so they are built once here:

1. **What to show next** (scheduling): which word is due, which new word comes in.
2. **How a word is asked** (card): the prompt and the ways to answer it.
3. **What an answer does** (memory): update the word's state and its familiarity.

The alarm clock is the first routine and gets its own spec once this one is approved.

## Competitors

| App | What it does for vocabulary | Take | Leave |
|---|---|---|---|
| Duolingo | Fixed course; Birdbrain (half-life regression) predicts what you've forgotten and mixes it back in; mistakes reviewed at lesson end; streaks, XP, leagues, hearts. | Short sessions; mixed question types; reviewing mistakes at the end; streak as a gentle habit hook. | Fixed curriculum (our words are the user's own); hearts that block practice; paid streak freezes (punishes busy weeks, cf. vision). |
| Anki | General flashcards; FSRS scheduler models each card's difficulty, stability and retrievability and targets a desired retention (default 90%). | A modern open scheduler (FSRS) instead of inventing one; one knob (target retention). | Four-button grading and deck setup are too much friction for a zero-effort app. |
| Pleco | Chinese dictionary with flashcards; add words while reading; know/don't-know scoring by default. | Chinese-aware cards (character, reading, meaning as separate faces); two-button grading as the default. | Manual card creation (we collect automatically). |
| LingQ / Migaku | Mark every word in what you read as new, learning or known; make cards from words met in real content, with the sentence. | Show the user's **own sentence** on the card; known/learning/new status driving what's highlighted. | Browser-extension workflow; subscriptions. |
| Clozemaster | Fill-the-gap in real sentences, multiple choice or typed. | Cloze from the user's own sightings is a natural later card type. | Sentences from a shared corpus. |
| Skritter | Handwriting characters with stroke checking. | Possible later "write it" card for Han. | Out of scope for reading-first v1. |
| Alarmy | Alarm stops only after a mission (math, photo, barcode, shake, steps, typing); "wake up check" re-rings later. | The mission pattern; re-ring if not done; difficulty setting. | Missions unrelated to learning. |
| Rize, I Can't Wake Up!, Language Alarm | Alarm dismissed by matching words to translations (Rize, 8 languages) or word-pair matching. | Proves the idea exists; matching is the fastest checkable answer when half awake. | Their word lists are generic, not the user's own. |

What nobody does: practice built entirely from words **the user actually met**, shown with the
passage and crop where they met them, and slotted into routines (waking up) instead of a study
session. That is this app's angle.

## Brainstorm

### Card types (what is asked)

| Card | Prompt → answer | Checkable without honesty? | v1? |
|---|---|---|---|
| Read | own passage, word highlighted → recall meaning (self-graded reveal) | No | Yes |
| Choose meaning | word → pick 1 of 4 meanings | Yes | Yes (alarm needs it) |
| Choose word | meaning → pick 1 of 4 words | Yes | Later |
| Write the reading | word → type its reading (pinyin, tones as marks or digits) | Yes | Yes |
| Cloze | own passage with the word blanked → pick the word | Yes | Later |
| Listen | spoken word → pick the word | Yes | Later |
| Write | meaning → handwrite the word | Partly | Later |

Key insight for the alarm: a self-graded card can be dismissed by lying, so anything that must
gate an action (stop the alarm, win a competition round) needs a **checked** answer. Both kinds
live in the engine from the start; v1 ships one self-graded and two checked kinds.

### Scheduling

- Use FSRS-style spaced repetition: each word keeps a memory state; each answer sets the next due
  time. Don't invent an algorithm.
- Due words first, then new words, up to a daily new-word limit so the list (which grows by
  dozens per capture) never floods the queue.
- New words come in **most-seen first**: the words met most often are the most useful and the
  ones the user will meet again tomorrow.
- A word seen again in a capture is a free exposure. Later idea: a new sighting nudges the word's
  due date earlier ("you just met this, review it").

### Familiarity

Practice answers move the 1-5 familiarity from 001 (owner decision); a hand-set value resets the
word's schedule. Rejected: a separate hidden memory score next to a manual familiarity, because
the two would disagree. "Fully familiar" (5) words are not practised.

### Sessions and habit

- A session is short: about 20 cards, or until nothing is due. A summary at the end (right,
  wrong, words that moved familiarity).
- Mistakes come back once more at the end of the session (Duolingo).
- Streaks, goals, reminders, XP: later, and never punishing (vision: the core is never locked).

### Routines that reuse the engine (each its own draft spec)

1. **Alarm clock** (`011-alarm-practice`): stop only after N checked cards right. Half-awake:
   big targets, no typing beyond the reading. Platform question: can a third-party alarm (iOS 26
   AlarmKit) gate its stop button, or must it re-ring like Alarmy's wake-up check?
2. **Conversation** (`012-conversation-practice`): spoken tutor using due words, tone feedback.
3. **Watching** (`013-watching-capture`): media-server shows with reading-aid subtitles.
4. **Feed** (`014-practice-feed`): endless cards and the user's own passages.
5. **Competition**: needs server-provided words (constitution I) and legal review; not drafted.
