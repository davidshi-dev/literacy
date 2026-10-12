# Spec 004: Keyboard (Type & Capture)

**Status**: Approved · built and in use; the Sim flows (S1) pass and the other checks in `quickstart.md` are Sim, Unit or Mac and mostly not automated yet. Not built yet: the button that clears learned choices, and the licence credits screen.
**Depends on**: screenshot capture (the rules for collecting words) and language selection (the language pair).

A keyboard for the learning language that is also a capture channel for writing. By default it types the
learning language from its reading aid (pinyin → simplified hanzi), as the system's Chinese keyboard
does. Holding the space bar opens **search mode**: the user types the native language and gets the
translation first, then learning-language words with a matching meaning, each with its reading aid, and
inserts the tapped one. Every word inserted from search is collected into To Learn.

The **native language** and **learning language** are the pair chosen in settings. Examples use
Chinese, its reading aid (pinyin) and English. **Sharing permission** is whatever the platform
requires before a keyboard may write to storage shared with its app.

**Decisions** (owner): typing by reading aid is the default mode; holding space opens search and it
stays open until an insertion or a cancel; in search a typed word, few words or sentence all work the
same way (translation first, then up to five dictionary matches; space extends the composition, return
inserts it); only search insertions are collected; the keyboard learns candidate choices on the phone;
the modes share only the keyboard's common parts and never call each other; Full Access is required.

## User Stories

- **US1 (P1) Type the learning language** ("nihaoma" → 你好吗): FR-001, FR-003–FR-005, FR-027–FR-029,
  FR-039–FR-046, FR-054.
- **US2 (P2) Hold space to look a word up by meaning, insert it and collect it** ("train station" →
  tap a suggestion): FR-006–FR-010, FR-015–FR-022, FR-047–FR-050.
- **US3 (P3) The keyboard learns my choices and what I capture**: FR-051–FR-052.
- **US4 (P4) Keyboard setup**: FR-026.

## Edge Cases

- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Numbers and symbols come from pages; in search with text in the bar they join it, like space, and
  with the bar empty they are inserted directly.
- Letters that are not a valid reading ("hello", "xyz") → the only candidate is the letters as typed.
- A learning language with no reading aid to type → the keyboard types that language directly, and holding space still opens search.
- App and keyboard save at once → both succeed; the word is stored once.
- Translation data for the pair missing, or translation fails → the bar says so, dictionary matches are
  still suggested, and the typed text can still be inserted.
- Inflected queries ("eating") match the base word where the dictionary lists it.

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards, named for its
  learning language ("Chinese (Simplified)"); each language added later gets its own.
- **FR-003**: QWERTY letters, shift, delete, space, return, numbers/symbols, next-keyboard key. The
  numbers page (`123`) has a `#+=` key at the left of its bottom letter row opening a second symbols
  page (`[ ] { } # % ^ * + = _ \ | ~ < > € £ ¥ •`, then `. , ? ! '`) whose matching key is `123`; `ABC`
  returns from the numbers page to the letters.
- **FR-004**: Typed letters stay in a composition bar until a candidate, a suggestion or the text is inserted.
- **FR-005**: Uses the native and learning language chosen in settings, following a change the next time
  the keyboard appears, and never assumes there is only one learning language. It always opens in typing mode.
- **FR-027**: Each key tap gives tactile feedback, and the click sound where the system's keyboard
  clicks are on; an app setting turns the tactile feedback off.
- **FR-028**: The keyboard looks like the system keyboard: key shapes, spacing, light and dark colours, a
  preview bubble above a pressed letter, and a bar above the keys with the typed text and the
  suggestions side by side, divided by thin lines. With nothing typed the bar says "Hold space to search
  by meaning". The typed text takes only the room it needs; a line too long for its share drops its
  start so the newest letters stay in view.
- **FR-029**: The bar shows the candidates or suggestions that fit and never scrolls sideways. While
  there are any, an arrow at its far right opens a list of all of them in place of the bar and keys,
  at the same keyboard height. The list's first row is suggestions with the arrow, now pointing up, at
  its right edge; the rest follow below and scroll vertically. Tapping an entry inserts it and closes
  the list; long-press shows its definitions; the list also closes when the bar is empty.

**Typing feel** (the standard is the system keyboard in the same simulator run, D20; both modes)

- **FR-030**: Every touch in the key area reaches a key: gaps between keys and rows and the screen-edge
  margins belong to the nearest key, and an edge key works over its whole width as far as the
  system delivers touches.
- **FR-031**: A key's pressed colour, preview bubble, haptic and click show when the finger lands. A
  letter is entered when the finger lifts, on the key under the finger then; sliding to a neighbour
  changes the letter, sliding off the keyboard cancels it. Delete and shift act on landing. Which keys
  act on landing or lifting is checked against the system keyboard in the same simulator run (D20) and recorded in `research.md`.
- **FR-032**: Fingers are independent: a second key can be touched before the first is lifted. Each
  touch has its own pressed state and bubble, and every key is entered once, in landing order.
- **FR-033**: Pressing or releasing a key redraws only that key and its bubble, and its response never
  waits for suggestions, translation, the dictionary or a save.
- **FR-034**: Shift as on the system keyboard: one tap capitalizes the next letter and shows on the key;
  a double tap turns caps lock on and a tap turns it off; the keyboard starts shifted when the field's
  capitalization setting asks for it (never its text).
- **FR-035**: Delete repeats while held, starting after a short hold and speeding up, timed against the
  system keyboard in the same simulator run.
- **FR-055**: A key's preview bubble is the same size on every row, including the top row, and is
  semi-transparent so what is behind it shows through, in light and dark appearance.
- **FR-056**: The keyboard reaches its final height as fast as the system keyboard does and then keeps it
  until it is dismissed: the host app is told the same heights, in the same order, as for the system keyboard.
- **FR-036**: Keys are usable the moment the keyboard appears. The dictionary, shared list and translator
  load in the background and their features become available when ready; the keyboard view is built
  once and reused. One translator per language pair is kept and warmed in the background, so the first
  translation after focusing a field doesn't pay the model load.
- **FR-037**: Inserting a suggestion puts its text into the field first; its words are saved afterwards,
  so a tap never waits for the save. A failed save is reported once, as in Collecting.
- **FR-038**: Work for text that has since changed (translation, dictionary lookup, word splitting) is
  cancelled at the next key and never runs on the main thread.

**Typing mode (default)**

- **FR-039**: Letters typed form a reading composition shown in the bar, split into syllables with a
  thin separator; candidates appear beside it after every keystroke with no pause.
- **FR-040**: Any letter string is split into syllables in every valid way; when the split is ambiguous
  (`xian` / `xi'an`) the candidates cover the likely splits, and an apostrophe key forces one. Tones
  are not typed; `v` stands for ü. Fuzzy pinyin is always on: `z`/`zh`, `s`/`sh`, `c`/`ch`, `an`/`ang`,
  `en`/`eng`, `in`/`ing`, `ian`/`iang` and `uan`/`uang` can be mixed up in either direction, and the
  letters as typed rank above the mixed-up ones.
- **FR-041**: Candidates, best first: a whole-input sentence, then words and phrases from the start of
  the input, longest first, then single characters. Each shows its reading aid and, where known, a short
  meaning in the user's language: a word's first definition at once, the best candidate's translation
  once typing has paused. Ranking uses learned choices, then word and phrase frequency. For an
  input of more than one syllable a single character is offered only if no multi-character word or
  phrase begins the input.
- **FR-042**: Choosing a candidate that covers the start of the input inserts it at once; the remaining
  letters stay in the composition with new candidates.
- **FR-043**: Space inserts the first candidate; with no composition it is an ordinary space. Return
  inserts the letters as typed; with no composition it is a line break.
- **FR-044**: Delete removes the last letter of the composition; with no composition it deletes from the field.
- **FR-045**: With no composition the punctuation keys insert the learning language's punctuation
  (`，。？！`); numbers insert directly.
- **FR-046**: The numbers and symbols pages, shift and the bar are those of Basics.
- **FR-054**: Common conversational phrases typed as unspaced pinyin (`nizhezhou` → 你这周,
  `zhegeyaoduoshaoqian` → 这个要多少钱) are offered as one whole-input or leading phrase candidate even
  when no dictionary entry or sentence list holds that exact phrase, and the order of the top
  candidates matches the system Chinese keyboard's for those inputs.

**Modes**

- **FR-047**: Holding the space bar for 0.4 s, with a haptic, switches to search mode; the bar and space
  bar show the mode. A tap on space still inserts the first candidate; the hold inserts no space.
- **FR-048**: Letters already in the composition when the hold fires are cleared: search opens with an
  empty query, so what is typed next is the native language, not a continuation of the reading.
- **FR-049**: Search mode ends when a suggestion is inserted, return is pressed or a cancel key is
  tapped; the keyboard then returns to typing with an empty composition.
- **FR-050**: Typing and search share only the keyboard's common parts (keys, feedback, candidate bar
  and list, insertion, collection, language layer). Neither mode's logic can be reached from the other,
  and either works with the other removed.

**Learning choices**

- **FR-051**: When a typing candidate is chosen, the keyboard remembers its text and letters, how often
  and when last, so the same letters rank it first next time. Words and sentences captured in the app
  also teach it: the words in the To Learn list and the sentences they were captured in are candidates
  and rank above equally common words and phrases.
- **FR-052**: Only the chosen text and its letters are stored, never surrounding text or the field's
  content. They live where the keyboard can write them, are never sent anywhere, and the app can clear
  them. Captured words and sentences are read from the app's own list, never copied elsewhere.

**Search mode (suggestions)**

- **FR-006**: Suggestions come once typing has paused 0.4 s, with a loading indicator from the first
  keystroke: the translation of the typed text first, then up to five learning-language words whose
  definitions match (none for a text over four words), each with its reading aid and, for a word, its
  short definition.
- **FR-007**: Dictionary matches rank whole-definition matches first, then common before rare.
- **FR-008**: Long-press on a suggestion or candidate shows what it means without inserting: all its
  definitions when it is one dictionary word, otherwise its translation ("Looking up…" meanwhile), or a
  note that none is available.
- **FR-009**: In search, space, numbers and symbols add to the composition; return inserts the typed
  text; tapping a suggestion inserts it and clears the bar.
- **FR-010**: Dictionary matches search the dictionary's definition language (English today), whatever
  the native language.

**Collecting**

- **FR-015**: An inserted search suggestion is split into dictionary words by the usual word splitting
  (as in screenshot capture) and each word is collected into the current pair's list.
- **FR-016**: Each insertion records one example shared by its words: inserted text, reading aid, typed
  native-language text, origin "keyboard", date; no image.
- **FR-017**: A suggestion already in the list shows its familiarity; newly collected words are marked
  briefly without interrupting typing.
- **FR-018**: When a word can't be saved (list unavailable or save fails): insert it anyway, don't
  collect, say so once per session. Nothing is queued.
- **FR-019**: The keyboard never changes familiarity. Typed text is not collected.
- **FR-020**: The list lives where app and keyboard can both read and write it; existing words are kept
  when it moves.

**App**

- **FR-021**: Keyboard examples show the inserted text, reading aid, typed text, keyboard marker and
  date, and look right without an image.
- **FR-022**: Keyboard words behave like screenshot words in list, search, sort and filters; their
  sightings count toward "Most seen".
- **FR-053**: Only search insertions are collected; words typed by reading aid are not.

**Privacy and setup**

- **FR-023**: No network requests; translation, lookup, candidate ranking and word splitting run on the phone.
- **FR-024**: Store nothing typed beyond an insertion's example record and learned choices; never read the host field's text.
- **FR-026**: Setup has a keyboard step: how to enable it, why sharing permission is asked, that
  nothing typed leaves the phone, and a link to system settings; it shows complete where the system
  lets the app tell, and stays reachable after setup.

## Success Criteria

- **SC-001**: Typing a word or phrase and inserting a suggestion takes < 10 s.
- **SC-002**: For 100 common English words/phrases, the expected word is in the top 5 dictionary matches for ≥ 90%.
- **SC-004**: Typing a 10-word sentence never drops or delays a key tap.
- **SC-005**: The keyboard appears < 1 s after selection and is never killed by the system in a week of
  daily use, with the typing data loaded.
- **SC-006**: Works in airplane mode; search translation needs the pair's data installed.
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.
- **SC-010**: A translation appears < 1.4 s after typing pauses (the 0.4 s wait included).
- **SC-011**: Ten sentences of about ten words, five at normal speed and five as fast as possible, take
  within 10% of the system keyboard's time with no more wrong or missing letters (same-run comparison on the simulator, D20). Unmeasured.
- **SC-012**: A key shows its pressed state within one frame of the touch (≤ 16 ms at 60 Hz, ≤ 8 ms at
  120 Hz), measured with signpost intervals on the simulator (D21); the number bounds what the app adds, not the phone's chip. Unmeasured.
- **SC-013**: A scripted burst of 100 keys, and the same burst with two fingers overlapping, reach the
  composition complete and in order with 0 lost or repeated keys (`swift test` for hit-testing, a
  simulator UI test for the burst).
- **SC-014**: Keys respond < 0.3 s after the keyboard appears even while the dictionary, list and
  translator load, and the first translation after focusing a field arrives within 1 s of the pause once
  the translator is warm Unmeasured.
- **SC-015**: Typing candidates appear < 100 ms after a keystroke at the 95th percentile, measured on the simulator (docs/testing.md, "Timing budgets"). Unmeasured.
- **SC-016**: For 100 common sentences typed as full unspaced pinyin, the exact sentence is in the top 3
  for ≥ 80%; for 200 common words, the word is in the top 5 for ≥ 95%.
- **SC-017**: Typing a 10-syllable sentence by pinyin takes within 25% of the system Chinese keyboard's
  time in the same simulator run (Sim). Unmeasured.
- **SC-018**: The hold fires within 0.5 s, and a lookup round trip (hold, type, insert, back to typing) takes < 10 s.
- **SC-019**: A candidate chosen once ranks first the next time its letters are typed (test).
- **SC-020**: Removing either mode's code leaves the other building and its tests passing (`swift test`).
- **SC-021**: For 100 conversational phrases of 2-8 syllables (everyday chat, not textbook sentences,
  including `nizhezhou`), the phrase is first for ≥ 70% and in the top 3 for ≥ 90% (`swift test`
  against a fixed list); the system Chinese keyboard's first choice is first here for ≥ 80% of the same
  list (the comparison run in the host, D30).
- **SC-022**: For every input of 2 or more syllables that has a multi-character candidate, none of the
  first 5 candidates is a single character (`swift test`).
- **SC-023**: A word or sentence captured in the app is among the top 3 candidates the first time its
  letters are typed, without ever having been chosen on the keyboard (`swift test`).
- **SC-024**: On a launch, the keyboard heights the host app is told are the system keyboard's own sequence
  in the same host, and on every later appearance they are one height (simulator flow, iOS 26 and 27).
- **SC-025**: Taps on the edge keys (q, p, delete) 8 pt from the screen edge are entered every time over
  25 taps each (simulator flow), and show pressed within the same one-frame budget as a central key
  (SC-012, unmeasured on the phone).
- **SC-026**: On a screenshot of each row, the bubble has the same height on all four rows and the
  keys behind it are visible through it (simulator flow, yes/no).

## Assumptions

- v1 types simplified Chinese by pinyin and has one learning language. Further learning languages
  arrive as further keyboards, each using the same language layer, switched with the next-keyboard key.
- Translation uses the on-device translation and installed data of screenshot capture.
  CC-CEDICT (English) supplies meaning lookup, readings and word splitting; phrase and word frequency come
  from a source whose licence allows commercial release, recorded in `docs/LICENSES.md`.
- Out of scope: other fuzzy pairs, initials-only input, double pinyin, tones, next-word prediction,
  autocorrect, fuzzy search matching, handwriting, voice, swipe, emoji, Traditional characters, tablets.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is the
  globe key. Tactile feedback is a haptic and needs Full Access; the click follows the system's
  Keyboard Clicks setting.
- A keyboard extension can only draw inside its own view, and the system draws the keyboard's card behind
  all of it, so a bubble can't rise above the keyboard's top edge as the system keyboard's does; the top
  row's bubble can only be as tall as the room inside the keyboard above it (FR-055).
- The system keeps touches within about 5 pt of the screen's left and right edges for its own gestures:
  they never reach the keyboard, and nothing the keyboard does changes that (FR-030).
- Extension memory is limited (about 60-77 MB); typing data loads on demand and is measured on the
  phone. The system's hold-space cursor gesture isn't available to a custom keyboard, so the hold is
  free for the mode switch.
- Shared storage, including learned choices, is an App Group (paid Developer Program team,
  `project.yml`); the list must live there for the extension to reach it.
