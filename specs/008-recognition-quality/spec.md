# Spec 008: Recognition Quality

**Status**: Implemented · Partly met (0 of 5 stories met). Everything is built and merged; the
simulator and Mac checks are mostly not written, and some tuning targets are unmeasured. The
backtest taking its cases from the owner's server is approved, not built.
**Depends on**: screenshot capture (recognition, collection), keyboard typing and capture, error and
feature reports, telemetry and the capture card.

Logos, icons and illustrations whose shapes look like characters must not be translated or
collected. Passages that look like pictures are rejected and shown as faint outlines the user can
still tap. The system recognizer can't be trained, so every mistake the user reports while
reviewing words becomes a backtest case, and recognition changes are checked against all past
mistakes. Reading a whole screen in one pass can misread text that a closer look reads correctly,
so after the first render, uncertain passages are checked by reading them again from a crop of their
own box, and a passage whose second read is better is corrected in place. A paragraph the screen
wraps over several lines is one passage, not one per line, so it is translated as a whole and reads as
one piece.

**Decisions** (owner):
- Rejected passages stay tappable as faint outlines.
- Thresholds are balanced so that logos are rejected while recognition coverage stays at 90% or more.
- Vertical text is out of scope.
- Word reports cover all four mistake kinds, can be filed from a capture and from To Learn, and fix
  To Learn at once.
- Word reports and the backtest belong to this spec, not to a separate one.
- Only uncertain passages are re-read, not every passage.
- The re-read is a sanity check, not a recognition upgrade: it runs after the first render and never
  delays the first render, the card's first page or the start of translation.
- A passage whose re-read differs is corrected in place: its text, words, reading, translation and
  stored sighting all follow. A passage the owner has touched changes too, including one whose word
  sheet is open.
- The lines of a paragraph become one passage with one box over the whole paragraph, translated as
  one chunk. Line-by-line positions are not kept.
- A sighting from a paragraph holds one sentence, not the paragraph; the paragraph's crop is its
  image. Each sentence is translated for its sighting in the background.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Pictures are not treated as text (P1) · Partly met

A logo shows only as a faint outline; text beside it is still translated; tapping an outline
translates it.

- Each recognized passage carries the recognizer's confidence in its reading. A passage below the
  learning language's confidence threshold is rejected.
- A passage of 2 characters or fewer that is much larger than the screen's typical text and isolated
  from other text is rejected unless its confidence is high.
- A single-character passage that is isolated from other text, whatever its size or position, is
  rejected unless its confidence is high (a misread clock, battery or icon glyph); two-character
  passages keep the rule above. The confidence
  bar is recorded in `research.md` (R13).
- A rejected passage is not translated or collected and shows as a faint outline; tapping it
  translates and collects it for that capture only.
- In debug mode, rejected passages are labelled with reason and confidence, and the user can pull
  the same data. The capture event records per passage: confidence, size relative to the typical
  text, character count, kept or rejected and reason, never the passage text.
- On the card, rejected passages are not listed; the card says how many were hidden, and Open shows
  them as outlines in the overlay.
- Thresholds are tuned on device data, then recorded in `research.md`.
- Targets: on the logo reference screen, 0 passages come from the Taobao, Translate or Facebook
  icons; on the reference set recognition stays at 90% or more with at most 1 real passage rejected
  per screenshot; filtering adds under 50 ms to a capture; a pulled capture event shows every
  passage's confidence and decision.

**Open:** built, including the isolated short passage rule (#3). Its confidence bar (1.0) is chosen
from Vision's three levels, not yet from the owner's per-passage telemetry (R13). The simulator and
Mac checks are not written. The reference-set targets are unmeasured (no reference set yet).

### Story 2: Report a wrong word while reviewing (P1) · Partly met

The user reports the kind of mistake and, where they can, the correction; To Learn is fixed at once.

- A Report word action is on the word sheet of a capture, on a word's sighting in To Learn, and on the
  sentence of a practice card or hint (011).
- The report shows the sentence's picture (when it has one) and the sentence's words as chips below it. The
  word it was opened from starts picked; the user can pick any other words of the same sentence.
- The user picks one kind for all picked words: not text, misread characters, wrong split, wrong reading or
  meaning; an optional note may be added to any kind. Misread characters requires the corrected characters;
  wrong split requires the corrected split.
- A report keeps: kind, the picked words, passage text and split as captured, the correction, the note, the
  passage's filter numbers when known, the language pair, and an image: the full screen from a
  capture, else the sighting's crop.
- Word reports are saved, listed and delivered like other reports, with kind "word". Nothing leaves
  the phone beyond that, and only through report delivery. No report carries a full screen unless
  it came from a capture.
- Not text removes that sighting from every word it produced, picked or not; words left without sightings are
  removed.
- Misread characters replaces the passage text with the correction and collects its words again.
- Wrong split applies the merge or split to To Learn.
- Wrong reading or meaning changes nothing in To Learn.
- Reporting a not-text word takes at most 3 taps from the word, and To Learn shows the fix without
  relaunching.

**Open:** built, including picking several words (#80) from the capture word sheet, a To Learn sighting and a practice card's or hint's own sentence (a library sentence has no Report). Simulator-checked: opening from To Learn (chips, Save disabled with none picked, Not text on two words) and from the capture word sheet (reading/meaning with a note), and the practice entry's chips and sentence swap; the sheet's picture is not seen on a practice card (the seeded sighting has no crop), a keyboard sighting's meaning-only report and the 100-word / 1000-character refusal are kit-tested only; the simulator checks for the misread and split kinds are not written.

### Story 3: Backtest against every past mistake (P1) · Partly met

The developer replays every reported mistake after a recognition change and sees each one that came
back.

- Every received word report becomes one backtest case: its image, input and expected answer: not a
  learnable passage (not text), the corrected text (misread), the corrected split (split), or open
  until the right reading or meaning is recorded.
- A report with several picked words is one case; its expected answer covers each picked word.
- A run replays each case against the current recognition, picture filter, word splitting and
  dictionary, and reports pass / fail / open per case, grouped by kind.
- A case that passed in a recorded run and then fails is a regression; any regression fails the run
  and names the case.
- Cases and their images stay in the developer's private, uncommitted data.
- A run first copies every word report the server has received and the developer's computer does
  not yet have, with its image, into that private data, then replays every case there; with the
  server unreachable it replays the cases already copied and says so.
- The server lists and serves received word reports and their images only to the owner's own key,
  never to an install key.
- Targets: 100% of received word reports with an expected answer become cases with no hand editing;
  a run over 500 cases finishes in under 5 minutes; adding the re-read causes 0 regressions; a word
  report filed on the phone is a case in the next run once sent, with no cable and no script
  (yes/no).

**Open:** the replay is built and names every picked word of a report (an old one-word report is still one case); the Mac run is not automated as a check. Copying cases from the
server is not built.

### Story 4: Uncertain text is checked from a closer look (P1) · Partly met

The first render is not delayed; a corrected passage changes in place and keeps its position.

- After the first render, each kept passage that has learning-language text and is not fully
  confident is read again from a crop of its box plus a 12 px margin (also used for the stored
  crop). Other passages (English-only or other-language passages, pictures) are never re-read,
  re-checked or changed; a passage mixing the learning language with another is re-read.
- A re-read never changes a passage's position, size or order.
- A passage takes the re-read text only if it has learning-language text, confidence at least the
  first read's and no more characters than the first text; otherwise the first text stays.
- When a passage takes the re-read text, the overlay and the card show the new text in place; its
  words, reading and translation are redone for that passage only, and a translation started or
  shown for the old text is discarded; the picture filter's decision is not revisited.
- Re-reads start after the first render and run at most 4 at a time alongside translation; the first
  render, the card's first page and the start of translation never wait for them. The capture event
  records how many passages were re-read and changed and the time spent, never their text.
- A passage that takes the re-read text updates its stored sighting as a misread-characters report
  does: text, reading and translation are replaced, sightings move to the new words, words left
  without sightings are removed, and a text already stored in the list removes the sighting instead.
  Collection that has not finished is left to finish first, then the update is applied.
- A remembered re-read correction is deleted when the last word or sighting from its passage is
  deleted, and corrections older than 90 days are dropped (built, unit-tested; #15).
- A re-read that differs changes the passage whether or not the owner has tapped it, opened its word
  sheet, merged, split, corrected or reported it. An open word sheet shows the new text and words at
  once. A manual merge, split or word correction on that passage is replaced by the words of the new
  text.
- Targets: the re-read adds 0 ms to the first render and to the start of translation, and its
  corrections are applied within 1 s of the first render on a typical screen (median over a day's
  captures); every passage a re-read changed shows the same text on screen, in an open word sheet
  and in its stored sighting; no passage differs in position or size from the first read; of misread
  cases that have a full screen, at least one more passes than without the re-read.

**Open:** the position and size guards and the take-the-better-text rule are built and met by unit
tests. The in-place correction, stored-sighting update and open-word-sheet behaviour are built, with
their simulator checks not written. The 1 s correction target is unmeasured: the old blocking
re-read took 0.56–0.6 s on the Mac simulator and 0.5–0.7 s on the phone, and has not been re-measured
with the cap of 4 and the 12 px margin.

### Story 5: A paragraph is one passage (P1) · Partly met

A wrapped paragraph shows as one box with one translation instead of a fragment per line.

- Consecutive recognized lines that look like one paragraph (similar text size, same left or right
  edge, gap between lines smaller than a line, and no line that ends a sentence and stops clearly
  short of its column's right edge before the next) are joined into one passage: text in reading
  order, a box covering all its lines. Other lines stay single-line passages.
- Lines are joined as the learning language writes continuous text: no added space for a language
  written without spaces, one space otherwise.
- A joined passage is the unit everywhere a passage is: one box in the overlay, one entry in the
  card, one translation of the whole text. Per-line boxes are not shown or kept.
- Joining happens before translation and collection, and after the picture filter: only kept lines
  are joined; a rejected line stays its own outline. Joining adds under 50 ms to a capture.
- A joined passage is collected as one sighting per sentence: the sighting holds only its sentence,
  with that sentence's words and reading, and the paragraph's crop as its image. A one-sentence
  paragraph takes the paragraph's translation; otherwise each sentence is translated in the
  background after the paragraph's translation is shown, and saved with its sighting when ready. A
  paragraph whose sentences all have a stored translation shows them joined as its translation and is
  not translated again; with only some stored, those sentences are not translated again. A re-read
  that changes a joined passage keeps the sightings of unchanged sentences and replaces the others.
- Targets: on the reference set every wrapped paragraph on screen shows as one box and one
  translation, with at most 1 wrong join (two unrelated texts joined, or one paragraph split) per
  screenshot; a paragraph of N sentences stores N sightings, each with its own translation once
  translated; collection and sentence translation add 0 ms to the first render and the paragraph's
  translation; capturing the same paragraph again makes 0 translation calls.

**Open:** built; its simulator checks are not written, and the reference-set join accuracy is
unmeasured.

## Edge Cases

- A real large one-character label (a heading, a price) → kept when confidence is high; size and
  isolation alone never reject.
- Every passage rejected → only outlines, with a note that nothing was translated; taps still work.
- A report applies to the sighting being viewed only, not the word's other sightings.
- A keyboard sighting has no image → only reading or meaning can be reported.
- Not text reported from To Learn has no full screen → its case can't check the filter and is marked
  "crop only".
- A correction with no learnable text → treated as not text.
- A report deleted before it is sent → the To Learn fix stays; no case is made.
- The same mistake reported twice → two cases, both counted.
- A re-read that reads nothing, has no learnable text or is less confident → the first text stays.
- A passage rejected as a picture → not re-read.
- An English-only passage → not re-read; a passage mixing the learning language with English is
  re-read like any other.
- The capture is closed before the re-read finishes → the re-read is cancelled and nothing changes.
- Side-by-side columns, a heading above body text, or lines of different sizes → not joined.
- Paragraphs with no gap or indent between them → each ends at a line that ends a sentence and stops
  short of the margin; a short line that ends mid-sentence, e.g. before a long word, does not end it.
- Separate items stacked tightly (a menu, a list of messages) may be joined; the thresholds are
  tuned against the paragraph accuracy target.
- A picture-rejected line next to a paragraph → stays its own outline, not joined.
- A paragraph's re-read reads the whole joined box; the passage never changes position or size.
- A paragraph of one sentence → one sighting, with the paragraph's translation.
- The owner taps a passage before its re-read finishes → the re-read still changes it if its text
  differs.

## Assumptions

- The system recognizer can't be trained, so filtering happens after recognition. A custom-trained
  picture classifier is out of scope unless the confidence and size rules can't meet the logo and
  coverage targets; the backtest cases would be its training data.
- Backtest cases become the reference set for the logo and recognition targets as they accumulate.
- The backtest is a developer tool, not shown in the app.
- A To Learn sighting keeps only a crop, never the full screen, so misreads reported from To Learn
  can't measure the re-read; reports from a capture can.
- The margin and the take-the-better-text rule are tuned on the backtest and recorded in
  `research.md`. The join thresholds are tuned on the reference set and recorded there too.
- A re-read's new text replaces the old one wherever it is stored; the old text is not kept.
- Sentence boundaries come from the learning language's own rules (a system sentence splitter).

## Platform Notes (iOS)

- The recognizer is Vision's text recognition; its per-observation confidence is the confidence
  value above.
- The backtest runs with the kit's command-line tests on the Mac; cases come from the Worker
  described by telemetry and are kept in the gitignored `backlog/inbox/`.
- Each re-read is one Vision text request on the cropped image, with the same languages and level
  as the first.
