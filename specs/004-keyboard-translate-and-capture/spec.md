# Spec 004: Keyboard (Type & Capture)

**Status**: Approved · built; checks D20–D29 are Sim, Unit or Mac and mostly not automated yet (`quickstart.md`); the Sim check S1 passes. Not built: the learned-choices clear button (FR-052) and the About attributions.
**Depends on**: 001-screenshot-translate-and-capture (collection rules), 005-language-selection
(language pair).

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
same way, with Apple's on-device translation first, then up to five dictionary matches, and space
extends the composition while return inserts it; only search insertions are collected; the keyboard
learns the user's candidate choices on the phone; the two modes share only the keyboard's common parts
and never call each other.

## User Stories

- **US1 (P1) Type the learning language** ("nihaoma" → 你好吗): FR-001, FR-003–FR-005, FR-027–FR-029,
  FR-039–FR-046.
- **US2 (P2) Hold space to look a word up by meaning, insert it and collect it** ("train station" or
  "where is the station?" → tap a suggestion): FR-006–FR-010, FR-015–FR-022, FR-047–FR-050.
- **US3 (P3) The keyboard learns my choices**: FR-051–FR-052.
- **US4 (P4) Keyboard setup**: FR-026.

## Edge Cases

- Secure fields and apps that block custom keyboards → the system keyboard is used.
- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Numbers and symbols come from pages (numbers, then the `#+=` symbols page); in search with text in
  the bar they join it, like space, and with the bar empty they are inserted directly.
- Letters that are not a valid reading ("hello", "xyz") → the only candidate is the letters as typed.
- A learning language without reading-aid typing → the keyboard opens in search mode.
- App and keyboard save at once → both succeed; the word is stored once.
- Translation data for the pair not installed, or translation fails → the bar says so, dictionary
  matches are still suggested, and the typed text can still be inserted.
- Inflected queries ("eating") match the base word where the dictionary lists it (SC-002).

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards, named for its
  learning language ("Chinese (Simplified)"), so each learning language added later gets its own.
- **FR-003**: QWERTY letters, shift, delete (repeats on hold), space, return, numbers/symbols,
  next-keyboard key. As on the system keyboard, the numbers page (`123`) has a `#+=` key at the left
  of its bottom letter row that opens a second symbols page (`[ ] { } # % ^ * + = _ \ | ~ < > € £ ¥ •`,
  then `. , ? ! '`), whose matching key is `123` and goes back to the numbers page; `ABC` returns to
  the letters from the numbers page.
- **FR-004**: Typed letters stay in a composition bar until a candidate, a suggestion or the text is inserted.
- **FR-005**: Uses the current native and learning language; follows a change the next time the
  keyboard appears. It always opens in typing mode.
- **FR-027**: Each key tap gives tactile feedback, and the keyboard click sound where the system's
  keyboard clicks are on; a setting in the app turns the tactile feedback off.

- **FR-028**: The keyboard looks like the system keyboard: the same key shapes, spacing, colours in
  light and dark appearance, a preview bubble above a pressed letter, and a bar above the keys where
  the typed text and the suggestions sit side by side, divided by thin lines; with nothing typed it says how to
  look a word up ("Hold space to search by meaning"). The typed text takes only the room it needs, and a line
  too long for its share of the bar drops its start, so the newest letters stay in view.
- **FR-029**: The bar shows the candidates or suggestions that fit and never scrolls sideways. While there are
  any, an arrow at its far right opens a list of all of them in place of the bar and the keys, without
  making the keyboard taller. The list's first row is suggestions with the arrow, now pointing up, at its
  right edge, so no row is left empty; the rest follow below. Tapping an entry in the list inserts it and
  closes the list, long-press on a suggestion shows its definitions as in FR-008, a long list scrolls vertically, and the list also closes when the bar is empty.

**Typing feel (as close to the system keyboard as possible, in both modes)**

The standard is the system keyboard in the same run on the simulator (D20).

- **FR-030**: Every touch inside the keyboard's key area reaches a key: the gaps between keys and
  rows, and the margins at the screen edges, belong to the nearest key, as on the system keyboard.
  No touch there is lost, and a key at the edge works over its whole width to the screen edge.
- **FR-031**: A key reacts to touch the way the system keyboard's does: its pressed colour, preview
  bubble, haptic and click show when the finger lands. A letter is entered when the finger lifts, on
  the key under the finger then; sliding to a neighbouring key before lifting changes the letter, and
  sliding off the keyboard cancels it. Delete and shift act when the finger lands. Which keys act on
  landing and which on lifting is checked against the system keyboard in D20 and recorded in
  `research.md`.
- **FR-032**: Fingers are independent: a second key can be touched before the first is lifted
  (typing with both thumbs, or rolling from one key to the next). Each touch has its own pressed state
  and bubble, and every key is entered once, in the order the fingers landed.
- **FR-033**: Pressing or releasing a key redraws only that key and its bubble. The bar, the other
  keys and the key grid are not rebuilt, and a key's response never waits for suggestions, translation,
  the dictionary or a save.
- **FR-034**: Shift as on the system keyboard: one tap capitalizes the next letter and shows on the
  key; a double tap turns caps lock on, shown on the key, and a tap turns it off; the keyboard starts
  shifted when the field asks for capitals at the start of a sentence (the field's capitalization
  setting, never its text, FR-024).
- **FR-035**: Delete repeats while held, as the system keyboard does: it starts after a short hold and
  speeds up the longer it is held. Its timing is checked against the system keyboard in D20.
- **FR-036**: The keys are usable the moment the keyboard appears. The dictionary, the shared list and
  the translator load in the background, and suggestions and collection become available when they are
  ready; the keyboard view is built once and reused each time the keyboard appears. One translator is
  kept per language pair and warmed in the background, so the first translation after focusing a field
  does not pay the model load.
- **FR-037**: Inserting a suggestion puts its text into the field first; its words are saved to the list
  afterwards, so a tap never waits for the save. A failed save is still reported once (FR-018).
- **FR-038**: Work for text that has since changed (the translation, the dictionary lookup, the
  split into words) is cancelled at the next key and never runs on the main thread, so it can't delay
  a key.

**Typing mode (default)**

- **FR-039**: Letters typed form a reading composition shown in the bar, split into syllables with a
  thin separator, and candidates appear beside it after every keystroke with no pause.
- **FR-040**: Any letter string is split into syllables in every valid way; when the split is
  ambiguous (`xian` / `xi'an`) the candidates cover the likely splits, and an apostrophe key forces
  one. Tones are not typed; `v` stands for ü. Fuzzy
  pinyin is always on: `z`/`zh`, `s`/`sh`, `c`/`ch`, `an`/`ang`, `en`/`eng`, `in`/`ing`, `ian`/`iang` and
  `uan`/`uang` can be mixed up in either direction, and the letters as typed rank above the mixed-up ones.
- **FR-041**: Candidates, best first: a whole-input sentence, then words and phrases from the start of
  the input, then single characters; each shows its reading aid and, where known, a short meaning in the
  user's language, so they can tell what they typed makes sense: a word's first definition at once, and the
  best candidate's translation once typing has paused. Ranking uses learned choices (FR-051), then word and
  phrase frequency.
- **FR-042**: Choosing a candidate that covers the start of the input inserts it into the field at
  once; the remaining letters stay in the composition with new candidates.
- **FR-043**: Space inserts the first candidate; with no composition it is an ordinary space. Return
  inserts the letters as typed; with no composition it is a line break.
- **FR-044**: Delete removes the last letter of the composition; with no composition it deletes from
  the field.
- **FR-045**: With no composition, the punctuation keys insert the learning language's punctuation
  (`，。？！`); numbers insert directly.
- **FR-046**: The numbers and symbols pages, shift and the bar are those of FR-003 and FR-028.

**Modes**

- **FR-047**: Holding the space bar for 0.4 s, with a haptic, switches to search mode; the bar and the
  space bar show which mode is active. A tap on space is still FR-043, and the hold inserts no space.
- **FR-048**: Letters already in the composition when the hold fires become the search query.
- **FR-049**: Search mode ends when a suggestion is inserted, return is pressed or a cancel key is
  tapped; the keyboard then returns to typing with an empty composition.
- **FR-050**: Typing and search share only the keyboard's common parts (keys, feedback, candidate bar
  and list, insertion into the field, collection, language layer). Neither mode's logic can be reached
  from the other, and either works with the other removed.

**Learning choices**

- **FR-051**: When a typing candidate is chosen, the keyboard remembers the text and the letters it was
  typed from, how often and when last, so the same letters rank it first next time.
- **FR-052**: Learned choices store only the chosen text and its letters, never the surrounding text
  or the field's content. They live where the keyboard can write them (sharing permission is always granted), are
  never sent anywhere, and the app can clear them.

**Search mode (suggestions)**

- **FR-006**: Suggestions come once typing has paused for 0.4 s, with a loading indicator from the
  first keystroke until they arrive: the translation of the typed text first, then up to five
  learning-language words whose definitions match (none for a text longer than four words), each
  with its reading aid and, for a word, its short definition.
- **FR-007**: Dictionary matches rank whole-definition matches first, then common before rare.
- **FR-008**: Long-press on a suggestion or a candidate shows what it means in the user's language without
  inserting: all its definitions when it is one dictionary word, otherwise its translation (a moment after,
  with "Looking up…" meanwhile), or a note that none is available.
- **FR-009**: In search mode, space, numbers and symbols add to the composition, so phrases and sentences can be typed; return
  inserts the typed text; tapping a suggestion inserts it and clears the bar.
- **FR-010**: Dictionary matches search the dictionary's definition language (English today),
  whatever the native language.

**Collecting**

- **FR-015**: An inserted search suggestion is split into dictionary words by the usual word splitting
  (001-screenshot-translate-and-capture), and each word is collected into the current pair's list.
- **FR-016**: Each insertion records one example shared by its words: the inserted text, its
  reading aid, the typed native-language text, origin "keyboard", date; no image.
- **FR-017**: A suggestion that is a word already in the list shows its familiarity; newly
  collected words are marked briefly without interrupting typing.
- **FR-018**: When a word can't be saved (the list can't be opened, or the save fails): insert it anyway,
  don't collect, say so once per session. Nothing is queued for later. Full Access is required (owner
  decision): the keyboard has no mode without it.
- **FR-019**: The keyboard never changes familiarity. Text inserted by typing is not collected (FR-053).
- **FR-020**: The list lives where app and keyboard can both read and write it; existing words are
  kept when it moves.

**App**

- **FR-021**: Keyboard examples show the inserted text, reading aid, typed text, keyboard marker and
  date, and look right without an image.
- **FR-022**: Keyboard words behave like screenshot words in list, search, sort and filters; their
  sightings count toward "Most seen".
- **FR-053**: Only search insertions are collected; words typed by reading aid are not.

**Privacy**

- **FR-023**: Makes no network requests; translation, lookup, candidate ranking and word splitting run on the phone.
- **FR-024**: Store nothing typed beyond FR-016 and FR-052; never read the host field's text.

**Setup**

- **FR-026**: Setup has a keyboard step: how to enable it, why sharing permission is asked, that
  nothing typed leaves the phone, and a link to system settings; it shows complete where the
  system lets the app tell, and stays reachable after setup.

## Success Criteria

- **SC-001**: Typing a word or phrase and inserting a suggestion takes < 10 s.
- **SC-002**: For 100 common English words/phrases, the expected word is in the top 5 dictionary
  matches for ≥ 90%.
- **SC-004**: Typing a 10-word sentence never drops or delays a key tap.
- **SC-005**: The keyboard appears < 1 s after selection and is never killed by the system in a
  week of daily use, with the typing data loaded.
- **SC-006**: Works in airplane mode; search translation needs the pair's data installed.
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.
- **SC-010**: A translation appears < 1.4 s after typing pauses (the 0.4 s wait included).
- **SC-011**: Typing the same ten sentences of about ten words on this keyboard and on the system keyboard
  in one sitting, five at normal speed and five as fast as possible, takes within 10% of the system
  keyboard's time with no more wrong or missing letters (yes/no, D20). Unmeasured.
- **SC-012**: A key shows its pressed state within one frame of the touch (≤ 16 ms at 60 Hz, ≤ 8 ms at
  120 Hz), measured with signpost intervals on the simulator (D21); the number bounds what the app adds, not the phone's chip. Unmeasured.
- **SC-013**: A scripted burst of 100 keys at the fastest rate the UI test driver can send, and the same
  burst with two fingers overlapping, reach the composition complete and in order, with 0 lost or
  repeated keys (`swift test` for the hit-testing, a UI test on the simulator for the burst).
- **SC-014**: Keys respond < 0.3 s after the keyboard appears, even with the dictionary, list and translator
  still loading, and the first translation after focusing a field arrives within 1 s of the pause
  once the translator has been warmed (D2, D21). Unmeasured.
- **SC-015**: Typing candidates appear < 100 ms after a keystroke at the 95th percentile, measured on the simulator (docs/testing.md, "Timing budgets").
  Unmeasured.
- **SC-016**: For 100 common sentences typed as full unspaced pinyin, the exact sentence is among the
  top 3 candidates for ≥ 80%; for 200 common words, the word is in the top 5 for ≥ 95%.
- **SC-017**: Typing a sentence of 10 syllables by pinyin takes within 25% of the system Chinese
  keyboard's time for the same sentence in the same simulator run (yes/no, Sim). Unmeasured.
- **SC-018**: The hold fires within 0.5 s, and a lookup round trip (hold, type, insert, back to typing)
  takes < 10 s.
- **SC-019**: A candidate chosen once ranks first the next time its letters are typed (yes/no, test).
- **SC-020**: Removing either mode's code leaves the other building and its tests passing (yes/no,
  `swift test`).

## Assumptions

- v1 types simplified Chinese by pinyin; other learning languages get the keyboard through the same
  language layer.
- Translation uses the same on-device translation and installed translation data as
  001-screenshot-translate-and-capture. CC-CEDICT (English) supplies meaning lookup, readings and
  word splitting; phrase and word frequency come from a source whose licence allows commercial
  release, recorded in `docs/LICENSES.md`.
- Out of scope: other fuzzy pairs, initials-only input, double pinyin, tones, next-word prediction,
  autocorrect, fuzzy search matching, handwriting, voice, swipe, emoji, Traditional characters,
  tablet layouts.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is the
  globe key. Tactile feedback is a haptic and needs Full Access; the click sound follows the
  system's Keyboard Clicks setting.
- Keyboard extension memory is limited (about 60-77 MB); typing data is loaded on demand and measured
  on the phone. The system's hold-space cursor gesture isn't available to a custom keyboard, so the
  hold is free for the mode switch.
- Shared storage, including learned choices, is an App Group (paid Developer Program team, `project.yml`); the list must live
  there for the extension to reach it.
