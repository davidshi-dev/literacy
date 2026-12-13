# Research 011: Word Practice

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
| Write the reading | word → type its reading (pinyin; tones are not checked) | Yes | Yes |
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

Practice answers move the 1-5 familiarity of the To Learn list (owner decision); a hand-set value resets the
word's schedule. Rejected: a separate hidden memory score next to a manual familiarity, because
the two would disagree. "Fully familiar" (5) words are not practised.

### Sessions and habit

- A session is short: about 20 cards, or until nothing is due. A summary at the end (right,
  wrong, words that moved familiarity).
- Mistakes come back once more at the end of the session (Duolingo).
- Streaks, goals, reminders, XP: later, and never punishing (vision: the core is never locked).

### Routines that reuse the engine

Each has its own draft spec; `docs/vision.md` lists them in build order: alarm (012), app gate
(016), daily word (017), watch (019), re-reading (021), character breakdown (022), progress (020),
audio (018), conversation (013), feed (011 story 11), subtitled watching (014). The daily word and the
character breakdown add to cards without running sessions.

## Planning decisions

### R1 Scheduler: FSRS, written in the kit

- **Decision**: implement the published FSRS model (FSRS-6 formulas: difficulty, stability,
  retrievability; two grades used, "again" for wrong and "good" for right) in LiteracyKit, with the
  published default parameters and desired retention 0.9. No per-user parameter fitting in v1.
- **Rationale**: the formulas are short (about 100 lines), public and benchmarked; a dependency
  would add a package for a few functions (constitution II).
- **Alternatives**: SM-2 (more reviews for the same recall); Duolingo's half-life regression (needs
  trained weights); fitting FSRS parameters per user (needs months of answers first).

### R2 Familiarity from the run of right answers

- **Decision**: each word keeps a run of consecutive right answers beside its FSRS state; familiarity
  1–4 is a band of the run (0–1 → 1, 2 → 2, 3–4 → 3, ≥ 5 → 4) and a wrong answer resets it to 0.
  FSRS still sets the next due time. Setting a level by hand sets the run to the band's start
  (0, 2, 3, 5), stability to that band's midpoint (0.5, 4, 14, 30 days) and the next due time from
  it; 5 clears the schedule. The repeat of a word answered wrong is saved as an answer but leaves the
  run, the FSRS state and the due time as the first answer set them.
- **Rationale**: a count of right answers is something the user can see and predict (owner decision
  in the spec); FSRS stability stays for what it does well, spacing.
- **Alternatives**: bands of stability (hidden number, hard to predict, rejected by the owner).

### R6 Day boundary and extra new words

- **Decision**: "today" is the calendar day in the device's current calendar and time zone, from
  its local midnight; the session reads time and calendar from the `Clock` it is given. New words
  today = entries whose `introducedAt` is on today. "Learn more new words" is a session whose new-word
  limit is the session length instead of what is left of the daily limit; those words still get
  `introducedAt` today, so "new words left today" stays 0.
- **Rationale**: one rule the tests can fix with a fake clock; no new store field.

### R7 Undo of "I know this"

- **Decision**: before setting familiarity 5 the session keeps the word's previous memory state
  (stability, difficulty, run, due time, familiarity, learning status) in memory; undo writes it
  back and puts the card back in the queue. It lasts until the session ends, one snapshot per word.
- **Rationale**: nothing new is persisted; undo needs no confirmation step (constitution VI).

### R3 Reading answers

- **Decision**: the language checks a typed reading (`LearningLanguage.checkReading`). For Chinese,
  both sides become per-syllable letters: tone marks and digits 1–5 are accepted and ignored (owner
  decision: tones are not checked), `v` and `u:` mean `ü`, case and spaces are dropped. Right means
  every syllable's letters match one of the word's readings; the result also lists which syllables
  were wrong, for the card.
- **Rationale**: keeps pinyin rules behind the language layer (005-language-selection, story 3).

### R4 Choosing cards off the main actor

- **Decision**: the store worker answers "next due" and "next new" with indexed, limited fetches
  (`dueAt` index; new words sorted by sighting count then first sighting), and the session asks for
  the next card while the user answers the current one.
- **Rationale**: a 5,000-word list must not be scanned per card (target: next card in 0.3 s).

### R5 Common words

- **Decision**: `LearningLanguage.commonWords(limit:excluding:)` reads the dictionary's frequency
  column (jieba counts, already bundled). Practice uses it for wrong meanings and for routines that
  need more words than the list has; the daily word reuses it.

### R8 Good-example rule (research 2026-10-31, owner choices applied)

- **Decision**: cut to the sentence, score by word commonness, draw the pass line per word count from an ordinary
  corpus. Measured first (jieba-style segmentation; a hand-written technical sample, n = 23, against Tatoeba
  simplified, n = 49,312): the median word frequency rank of a sentence is 290 for ordinary sentences and 7.7k for
  the technical sample. The first figure, "16 of 23 flagged at the ordinary 95th percentile", came from a line
  matched to each sentence's length; a single corpus-wide line flags 9 of 23. HSK-level share and rare-word share
  separate them about as well. "Not in CC-CEDICT" is useless as a signal. Length confounds a score, so the score is
  per sentence, after the cut, and each line is for sentences with as many words.
- **Owner decision 2026-10-31, from a second measurement** (the kit segmenter, unknown words 0, no backing off to a
  compound's characters): **score = mean of log(frequency + 1) over the sentence's words**; **line = 5th
  percentile of the corpus scores per word count**, a count having its own line only while the corpus has at least
  100 sentences of it (22 words on today's corpus), and longer sentences use the last line. The median of a
  sentence is dominated by function words (的, 了, 在), which is why it passed technical text; the mean log does not
  have that weakness. Result: 14 of 23 technical lines refused, all 100 keyboard sentences and the everyday phrases
  pass. A Python copy of the scorer or a hand-set cut stays rejected.
- **Why the build computes it**: the lines are a statistic of the corpus and the scorer, so it moves with both and
  nothing is typed in. The scorer is the kit's (the app's segmenter is Apple's tokenizer, which Python cannot
  reproduce), so the build runs a package executable that prints the lines; `build_dict.py` writes them to `meta`.
- **Rejected**: a hand-set rare-word count or frequency cut; a Python re-implementation of the scorer (two
  implementations drift).

### R9 Rotation

- **Decision**: index = the word's read answers that are not repeats, modulo its good sentences (best first).
  Derived from stored answers, so no cursor. A repeat is indistinguishable from an answer in the V4 store (a wrong
  answer's repeat is saved as an ordinary read answer), and counting it would stall a two-sentence rotation, so
  `PracticeAnswer` gains `isRepeat` in SchemaV5 (lightweight: a defaulted field; old rows count as answers).
- **Rejected**: a stored cursor on the entry (a field that every other change must keep in step); counting all read
  answers (stalls after a wrong answer).

### R10 Bundled Tatoeba fallback

- **Source**: `tools/.cache/corpora/cmn.tsv` (89,190 lines; 49,312 simplified-only), already a build input (CC BY 2.0
  FR) in `docs/LICENSES.md` for the grammar model, with attribution in About.
- **Coverage**: of HSK words found in Tatoeba: level 1 100%, falling to 89% at level 5, 84% at level 6, 63% at
  levels 7-9. Words absent there get the word alone.
- **Size**: the whole `cmn` file is 4.1 MB. The bank is 4.37 MiB as one table (id, text, score; 11.35 MiB with the word index below): 82,788 sentences from
  86,165 corpus rows (89,190 lines, test sentences left out), because 40,000 of the lines are traditional and, once
  converted, pass the line like the rest (this note first said 1.5 MB, counting only the 49,312 simplified-only lines).
  A separate `sentences.sqlite`, so the keyboard's dictionary stays small.
- **Build**: traditional lines are converted by OpenCC `t2s` (phrase-aware; a per-character table had left 什麽, 於 and
  non-standard forms in 2,272, 480 and 837 rows). Repeated texts are kept once, and a row of several sentences
  (1,390, up to 500 characters) is cut with the kit's own `sentences(in:)` inside the `sentence-line` tool and each
  sentence is scored alone, so the pieces of a row share its Tatoeba id (`id` is not unique) and the longest bank
  sentence is 175 characters. The pass line is drawn from the same converted, cut sentences, so the bank is judged by
  the line of its own kind of text. Residue of `t2s` (owner, 2026-10-31: drop the doubtful ones): 著 written for the particle 着 (about 800 rows),
  牠 (49) and 於. `rime_corpus.sentence_rows` drops a line OpenCC changed when the kit's segmenter (`sentence-line words`)
  cuts a CC-CEDICT traditional form with a different simplified form out of it (1,362 lines: 著 834, 么 369, 妳 79,
  牠 49, 於 3, a few rarer); a line Tatoeba already had in simplified is kept as it is (131 bank sentences still hold 著). `tw2s` fixes 著 but turns the sentence-final particle 么 into 幺 in 47 rows, so it is not used.
- **Lookup**: one indexed query on `sentence_words(word, n)` joined to the sentences, best score first, limited. The
  build segments each bank sentence once with the kit's segmenter (`sentence-line words`) and indexes its Han words, so
  a substring such as 大 in 大家 is not the word and nothing is segmented at lookup time. The first version scanned with
  `instr` and segmented every match, which cost 308 ms for 什 (inside 什么, 2,671 rows) and 235 ms for 欢; the index
  costs 7 MiB (11.35 MiB the bank, 560,000 word entries over 19,981 words) and the slowest lookup over the bank's 200
  most indexed words and 什 is 3 ms.
- **Attribution**: Tatoeba credit is a blanket line in About plus the licence entry; the table keeps each Tatoeba
  id so a per-sentence link can be added without a rebuild.
- **Translation**: not bundled (the owner's native language is a setting); translated on device like passages.
