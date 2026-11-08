# Spec 001: Screenshot Translate & Capture

**Status**: Approved · Partly met (8 of 12 stories met). **Depends on**: language selection.

The user screenshots an app or screen in the language they are learning. literacy shows it back
with each passage translated in place into their native language, and adds every word on it to a
"To Learn" list, each with the sentence and a crop of where it was met. The screenshot is discarded.

This spec also owns the rules every capture channel follows: collection, sightings, familiarity,
correction and the To Learn list.

**Decisions** (owner): v1 is English native, Simplified Chinese learning only; every word from
every channel is collected automatically, none chosen by hand; every sighting keeps passage text
and its crop; familiarity is set by hand and moved by practice answers.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed. Anything not yet true or not yet
checked is under **Open** in that story.

## User Stories

### Story 1: Read any screen in your native language with one press (P1) · Partly met

- A screenshot from the capture trigger opens straight to its translated view.
- Learning-language text is recognized as passages with on-screen positions, and each passage is
  translated into the native language and drawn over its position.
- The user can toggle between translated and original.
- Recognition, translation, word splitting and lookup work offline after setup.
- When no learning-language text is recognized, a "language not detected" prompt shows instead of a
  translated view.
- The recognized passages show as soon as recognition and the picture filter finish; nothing else
  gates that first render (translation, re-reading, the language-pack check, the stored-translation
  lookup, engine warm-up, crops, collection). Translations then stream in, each updating only its own
  passage, with box geometry computed once per capture and a burst of updates redrawn at most every
  100 ms.
- A passage whose text already has a translation stored in the list shows that translation without
  being translated again. The lookup runs off the UI thread and reads only each sighting's text and
  translation.
- A passage that is a single dictionary word shows its dictionary definition instead of going to the
  translation engine.
- The engine starts getting ready when the capture is received, in parallel with recognition, and is
  warmed once per language pair per session: a capture repeats neither the warm-up nor a language-pack
  check whose last result was "installed". Passages that need the engine are translated in reading
  order, top to bottom.
- Dictionary lookups and word splitting do no repeated work: a given text is looked up once per capture.
- When a passage's text changes after it is shown (by a re-read), the overlay shows the new text,
  words, reading and translation for that passage only, in the same box.
- Targets:
  - On a screen of 20 passages or fewer where at least 60% are already translated or single words,
    every passage is translated and shown less than 3 s after the screenshot is received.
  - On any screen of 20 passages or fewer, the first translation shows in under 1.5 s and all in
    under 8 s.
  - On such a screen the recognized passages show in under 1.5 s, and within 100 ms of recognition and
    the picture filter finishing.
  - From the second capture of a session, the engine step ends within 100 ms of the screenshot being
    received.
  - At least 90% of visible passages are recognized on a 20-screenshot reference set.

**Open:**
- Met by simulator flow: the passages show within 1.5 s and within 100 ms of recognition, a second capture finds
  the engine warm (0 ms against 100 ms), the first translation comes in under 1.5 s and all in under 8 s on a
  20-passage screen, a re-read's change shows in the same box, and the Translate Screen intent opens the view.
- Met by simulator flow: a repeat of a screen asks the engine for nothing, even for passages the second read
  corrected (the correction is remembered, so the repeat's first read finds the corrected text's translation), and
  is translated within 1 s of the view (under 0.3 s in most runs). A mostly-known screen asks only for its new
  passages and those the second read corrected.
- Unit-tested only: the 100 ms redraw coalescing and the once-per-capture lookup rule.
- Unmeasured: at least 90% of passages recognized; no reference set exists yet (the owner supplies 20 screenshots).

### Story 2: Every word from any capture is collected (P1) · Met

- When a capture yields passages, every learnable dictionary word in every passage is added without
  any action by the user.
- Collection neither waits for translation nor delays the view.
- A new word becomes an entry with its readings, definitions, familiarity 1, learning status "new"
  and one sighting.
- A known word gains one sighting per new passage; its familiarity is unchanged.
- A word is stored at most once per list, with no limit on its sightings.
- A sighting stores the passage text, its crop (if any), origin and date, and the passage's reading
  (one group per word as segmented, other text as is; none for a language without a reading aid),
  updated on merge or split. It stores the passage's translation once available; that is optional. The
  translation still finishes for a capture closed early, within 30 s, without keeping the screenshot.
- The view shows, unobtrusively, for 8 s after collection finishes, how many words were collected and
  how many are new; a tap in that time opens the new words.
- A passage whose text is already stored in the list is not collected again: no new sighting, no new
  crop, and it counts toward neither the collected nor the new words. Correcting a passage's text to
  one already stored removes that sighting instead.
- Collection looks up existing words and stored passages in one query per capture (not one per
  passage or word), adds a sighting without loading the word's other sightings, and runs off the UI
  thread. Finding a stored passage by its text stays fast as the list grows, and the data change that
  allows it keeps every existing entry and sighting.
- Crops are made at most 4 at a time.
- One stored list is shared by every capture channel and the learning phase.
- Targets:
  - 100% of a screen's dictionary words are collected with zero taps.
  - A word seen N times shows exactly N sightings.
  - With 10,000 sightings stored, the stored-translation lookup for 70 passages takes at most 50 ms
    and collecting that screen finishes within 1 s of the view appearing.
  - The view appears within 0.1 s of the time it takes without collection, on the same screen.
  - Collection for 20 passages or fewer finishes within 2 s of the view appearing.
  - A week of real use collects at least 30 words with no blocking failure and stores under 200 MB of
    sightings.

**Open:**
- Met by flow or test: the view within 0.1 s of its time without collection, collection within 2 s of the view,
  70 passages collected within 1 s of the view with 10,000 words stored, the stored-translation lookup under 50 ms
  with 10,000 sightings, and 100 captures collecting at least 30 words in under 200 MB with no failure.
- Met by test and flow: an upgrade over an earlier version's store keeps every entry and sighting (a unit test over
  a store written in the previous schema, and a simulator flow that puts such a store where the old app kept its
  own, opens the app, and reads the list before and after a relaunch).

### Story 3: See a passage's words and correct a wrong split (P2) · Partly met

- Tapping a passage shows it, its translation, and its words with reading aids and bundled-dictionary
  definitions.
- The word sheet has no selection, Save or Add-all controls; rows show "new" or "seen N times".
- The user can merge adjacent words, or split a word into its smallest units, and lookups refresh.
- A merge or split moves that passage's sightings to the resulting words; an entry left with no
  sightings is removed.
- Merge and split show disabled, with the reason, while collection is still running.
- At least 85% of reference-set words are split correctly without correction.

**Open:** merge and split showing disabled with the reason while collection is held back is met by a simulator
flow. The 85% split target is unmeasured: no reference set yet.

### Story 4: Browse and search the To Learn list (P3) · Partly met

- Opening the app without a screenshot shows the list, in the default sort (Story 6).
- Search finds words by the word, its reading aid (tone marks optional where the language has them)
  and its definition.
- The title shows the number of entries, and when a filter or search is active also how many match
  ("12 of 340").
- Typing in search does not refetch the whole list per keystroke: results appear once typing pauses.
- A sighting's reading is computed once and kept; no screen derives it again on redraw.
- A word's detail lists its sightings newest first: passage, reading, translation (if any), crop (if
  any), origin, date.
- With 10,000 entries, search results appear within 300 ms of typing pausing, and there is no UI
  stall over 100 ms while a 70-passage capture runs or a 10,000-word list is searched or scrolled. A stall is measured
  on the app launched without the UI-test harness, whose accessibility work adds its own stalls (research.md R6).

**Open:**
- Met by flow: a sighting's passage, reading, translation, crop, origin and date; scrolling 10,000 words with no
  stall over 100 ms.
- Held by the stall check (`tools/test.sh`, docs/testing.md "Stall check"), on the app launched without XCUITest
  (`research.md` R6): searching 10,000 words stalls the main thread under 50 ms and shows results 194-225 ms after
  the typing pause. A 70-passage capture stalled it 56-79 ms over 20 runs on a quiet machine in the simulator's debug build.
  The earlier 63-125 ms readings were taken while another stall run was loading the machine; the check now holds every
  simulator while it runs. A lighter first frame was tried and found nothing to change (a deferred toolbar read 51-59 ms,
  5-10 ms lower, which is not clear of the noise). Unmeasured on the phone.
- Search: the store worker keeps each word's text and readings after the first search, so a later search loads only
  the matched rows (`research.md`, To Learn list performance). The first search after launch still loads every row
  once. The 300 ms search result is unmeasured on the phone; in the simulator the stall check holds it and the
  main-thread stall (100 ms), not `test04`, whose harness adds 0.4-0.7 s to both.

### Story 5: Rate familiarity (P3) · Met

- Each entry has familiarity 1 Unfamiliar · 2 Recognize · 3 Know · 4 Confident · 5 Fully familiar;
  new entries start at 1.
- Familiarity is set from the list row and from the detail, in at most 2 taps from the list.
- The list can be filtered by familiarity.
- Familiarity changes only when the user sets it or a practice answer moves it.

**Open:** none. Setting it by hand is met here; practice answers moving it are met in word practice
(011).

### Story 6: See how often words turn up and remove a word (P4) · Met

- Rows show the sighting count.
- The list sorts by "Most seen" (sighting count, ties newest first; the default) or "Newest" (first sighting).
- A word can be deleted with its sightings from its detail, after confirmation.
- Deleting an entry, and any fix that removes or rewrites a sighting, is safe whatever instant the
  screen closes, and uses no fixed delay. 50 deletes in a row, each leaving the detail at once, cause
  no crashes.

**Open:** met by simulator flows: the list opens sorted by Most seen with Newest still a choice, 50 deletes in a row leave the detail at once and nothing crashes, and a word
report filed from the detail leaves the sheet and the detail at once with a delete possible right after.

### Story 7: Clear new words from the list quickly (P2) · Met

- A list row swipes to set "Know" and to delete; the delete asks for the same confirmation as in the
  detail.
- Tapping a capture's summary opens the list showing only that capture's new words, with a "Mark all
  Know" action that offers Undo. Every new word of a capture is marked Know in at most 2 taps from its
  summary.
- A row whose familiarity change no longer matches the active filter stays until the filter or sort
  changes or the list is left.

**Open:** met by simulator flows: the summary, Mark all Know, Undo, the "N of M" title, the swipe to Know, the
swipe to delete with its confirmation (dismissing it keeps the word), and a row staying under a filter.

### Story 8: First-run setup (P4) · Met

- Setup covers the capture trigger and translation data, with completion state, and is reachable
  later from settings.
- The dictionary's attribution is shown as its licence requires.

### Story 9: A failure never takes away what is on screen (P2) · Met

- An error after passages are shown keeps them on screen and adds an error banner with a retry; it
  never replaces the view.
- When only some passages were translated, or accepting a tapped picture outline fails, the view
  says so ("12 of 15 translated", "couldn't add that one") and offers a retry.
- When the To Learn list can't be opened at launch, the app shows a recovery screen with Retry and
  Report, and never deletes, resets or recreates the list.

**Open:** met by simulator flows: the banner with its count and Retry, the "couldn't add that one" message with a
retry when a rejected outline fails to translate, and the recovery screen with Retry (which opens the list).

### Story 10: Readable and usable with large text and a screen reader (P2) · Met

- Overlay text is at least 11 pt at the default text size, grows with the phone's text-size setting,
  marks a truncated passage as truncated, and the full text stays one tap away.
- A translation longer than its box first grows the box into free space below it, never over another
  passage or below the visible screen (safe areas and the summary chip excluded), then shrinks the text down to the 11 pt floor, and only then truncates.
- Boxes are laid out once, leaving room for the summary chip from the start, so no box changes size when the
  chip appears or hides. The chip (summary or collection error) is one line at every text size, truncated if
  needed; a screen reader reads its whole text.
- A screen reader visits each overlay passage once, in reading order (top to bottom, left to right),
  reading its translation (its original when toggled) and opening its word sheet; a picture outline
  is announced as one.

**Open:** met: one element per passage in reading order (simulator flow), the accessibility audit at the largest text
size with no clipped text other than a passage that reads "Shortened" (simulator flow), every passage on screen at that size, the 11 pt floor, the room below a box and the grow, shrink, then
truncate order (unit tests: no overlap, never off screen, bounded cost), and a long translation growing its box clear of
the passage below, with the audit green at the largest size (simulator flow `test15b`), and boxes ending above the summary
chip, whose one-line height grows with the text size, and no box changing when the chip appears or hides (simulator flow
`test15c`). The collection-error chip is the same view as the summary chip, so it follows the same rule and room; no
flow forces a collection error, so its text alone is unchecked there.
"Visible screen" is the first screen of the picture: a passage lower on a picture taller than the view has no room to
grow, so it shrinks to the floor and truncates, and its full text is one tap away. The translation is measured with
UIKit's text metrics with a 4% width margin, and every box has a line limit, so a line SwiftUI wraps beyond the measured
ones ends in the system's tail ellipsis instead of being clipped. A truncated passage is marked by that ellipsis and
reads "Shortened" to a screen reader (simulator flow `test15b` asserts the reading at the largest size). The 009 card never
truncates, so it has no growing to do.

### Story 11: Captures stay on the device (P1) · Met

- The full screenshot or its rendering is never persisted nor saved to the photo library, and is
  discarded on close or replace; app storage holds zero full screenshots after use.
- A captured screenshot never leaves the device. Recognized text and translations may be sent, and
  reports may include a screenshot the user attaches.
- The whole flow works in airplane mode after setup.

### Story 12: Remove a bad sentence or picture (P3) · Not met

- A sighting from the user's own captures can be deleted, after confirmation, from the word's detail, from a
  practice card or hint showing it (011), and from its passage on the capture screen.
- Deleting removes the whole sighting: sentence, reading, translation and picture, even when a practice card
  showed only one sentence of it. The word's other sightings with the same passage text go with it.
- While a capture is still collecting, its passages' delete shows disabled with the reason (as merge and split
  do, Story 3).
- On the capture screen, deleting a passage removes its sighting from every word it gave, and its box leaves
  the picture.
- A word left with no sightings stays in To Learn (unlike "Not text" and merge or split, which remove it).
- Bundled library sentences show no delete.
- The sighting leaves the screen at once and counts ("seen N times", Most seen) drop with it; the store write
  runs off the main actor and is safe whatever instant the screen closes (Story 6).
- A practice card whose sentence is deleted shows the word's next good sentence, or the library fallback;
  the card's grading is unchanged.

**Open:** not built (#78).

## Edge Cases

- The learning language is not on screen → nothing is collected.
- Translation data missing → the original is shown, passages are tappable, the word sheet works, a
  banner offers the download; collection still happens.
- Long translations grow into free space below, then shrink, then truncate; the full text is in the
  word sheet.
- Mixed-language passages: only words of the learning language are words.
- A word without a dictionary entry is not collected (unless the user made it by merging) and shows
  "no definition".
- View closed mid-collection → what was collected stays; nothing half-written.
- Private content on screen has its passages and crops stored (accepted, constitution principle I).

## Key Entities

- **To Learn entry**: one word in one language pair's list: word (unique per list), readings,
  definitions, familiarity, learning status (reserved), first-seen date, sightings.
- **Sighting**: one occasion a word was met, shared by every word in that sentence of a passage (a
  passage of one sentence is one sighting): sentence text, reading, translation?, crop?, origin
  (reading, writing, viewing, listening), date.
- **Passage** (transient): recognized text, position, translation; lives while the view is open.

## Assumptions

- Single owner on their own phone.
- Definitions are dictionary definitions, not context meanings.
- Crops are one passage each, shared by the words in it. Retention of stored crops (a cap, pruning) is decided later with file storage; until then they are kept and removed only by deletion. No sync beyond device backup.
- How familiarity and counts drive practice is the learning phase's spec.

## Platform Notes (iOS)

iPhone, iOS 26+. Capture trigger: a "Translate Screen" Shortcut (Take Screenshot → the app's App
Intent) on the Action button; setup gives instructions and a link, since a multi-step Shortcut
cannot be installed programmatically. Translation data: the Translation framework's language-pack
download.
