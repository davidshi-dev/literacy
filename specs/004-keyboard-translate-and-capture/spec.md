# Spec 004: Keyboard Translate & Capture

**Status**: Approved. FR-030–FR-038 and SC-011–SC-014 (typing feel) are planned, owner-approved 2026-10-03, not built.
**Depends on**: 001-screenshot-translate-and-capture (collection rules), 005-language-selection
(language pair).

A capture channel for writing: a basic keyboard in the native language that suggests, for what the
user is typing, its translation into the learning language first and then learning-language words
with a matching meaning, each with its reading aid (pinyin), and inserts the tapped one into
whatever the user is typing. The words in every inserted suggestion are
collected into To Learn. Typing the learning language directly is left to the system keyboard for
that language.

The **native language** and **learning language** are the pair chosen in settings. Examples use
Chinese, its reading aid (pinyin) and English. **Sharing permission** is whatever the platform
requires before a keyboard may write to storage shared with its app.

**Decisions** (owner): suggestions only (no typing in the learning language); a typed word, few
words or sentence all work the same way; suggestions are Apple's on-device translation first, then up to five
dictionary matches; automatic collection; space extends the composition and return inserts it.

## User Stories

- **US1 (P1) Type in my native language, insert the learning language** ("train station" or "where
  is the station?" → tap a suggestion): FR-001–FR-010, FR-027, FR-028.
- **US2 (P2) The words I insert are collected into To Learn**: FR-015–FR-022.
- **US4 (P4) Keyboard setup**: FR-026.

## Edge Cases

- Secure fields and apps that block custom keyboards → the system keyboard is used.
- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Numbers and symbols come from pages (numbers, then the `#+=` symbols page); with text in the bar they join it, like space, and with the bar empty they are inserted directly. Nothing is inserted until return or a suggestion is tapped.
- App and keyboard save at once → both succeed; the word is stored once.
- Translation data for the pair not installed, or translation fails → the bar says so, dictionary
  matches are still suggested, and the typed text can still be inserted.
- Inflected queries ("eating") match the base word where the dictionary lists it (SC-002).

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards.
- **FR-003**: QWERTY letters, shift, delete (repeats on hold), space, return, numbers/symbols,
  next-keyboard key. As on the system keyboard, the numbers page (`123`) has a `#+=` key at the left
  of its bottom letter row that opens a second symbols page (`[ ] { } # % ^ * + = _ \ | ~ < > € £ ¥ •`,
  then `. , ? ! '`), whose matching key is `123` and goes back to the numbers page; `ABC` returns to
  the letters from the numbers page.
- **FR-004**: Typed letters stay in a composition bar until a suggestion or the text is inserted.
- **FR-005**: Uses the current native and learning language; follows a change the next time the
  keyboard appears.
- **FR-027**: Each key tap gives tactile feedback, and the keyboard click sound where the system's
  keyboard clicks are on; a setting in the app turns the tactile feedback off.

- **FR-028**: The keyboard looks like the system keyboard: the same key shapes, spacing, colours in
  light and dark appearance, a preview bubble above a pressed letter, and a bar above the keys where
  the typed text and the suggestions sit side by side, divided by thin lines.
- **FR-029**: The bar shows the suggestions that fit and never scrolls sideways. While there are
  suggestions, an arrow at its far right opens a list of all of them in place of the keys, without making
  the keyboard taller; the arrow then points back up and closes it. Tapping a suggestion in the
  list inserts it and closes the list, long-press shows its definitions as in FR-008, and the list also
  closes when the bar is empty.

**Typing feel (as close to the system keyboard as possible)**

Added 2026-10-03 (owner-approved, planned): the owner cannot type as fast, or as accurately, as on the
system keyboard. The standard is the system keyboard side by side on the same phone (D20).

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

**Suggestions**

- **FR-006**: Suggestions come once typing has paused for 0.4 s, with a loading indicator from the
  first keystroke until they arrive: the translation of the typed text first, then up to five
  learning-language words whose definitions match (none for a text longer than four words), each
  with its reading aid and, for a word, its short definition.
- **FR-007**: Dictionary matches rank whole-definition matches first, then common before rare.
- **FR-008**: Long-press on a suggestion that is one dictionary word shows all its definitions
  without inserting.
- **FR-009**: Space, numbers and symbols add to the composition, so phrases and sentences can be typed; return
  inserts the typed text; tapping a suggestion inserts it and clears the bar.
- **FR-010**: Dictionary matches search the dictionary's definition language (English today),
  whatever the native language.

**Collecting**

- **FR-015**: An inserted suggestion is split into dictionary words by the usual word splitting
  (001-screenshot-translate-and-capture), and each word is collected into the current pair's list.
- **FR-016**: Each insertion records one example shared by its words: the inserted text, its
  reading aid, the typed native-language text, origin "keyboard", date; no image.
- **FR-017**: A suggestion that is a word already in the list shows its familiarity; newly
  collected words are marked briefly without interrupting typing.
- **FR-018**: When a word can't be saved (the list can't be opened, or the save fails): insert it anyway,
  don't collect, say so once per session. Nothing is queued for later. Full Access is required (owner
  decision): the keyboard has no mode without it.
- **FR-019**: The keyboard never changes familiarity.
- **FR-020**: The list lives where app and keyboard can both read and write it; existing words are
  kept when it moves.

**App**

- **FR-021**: Keyboard examples show the inserted text, reading aid, typed text, keyboard marker and
  date, and look right without an image.
- **FR-022**: Keyboard words behave like screenshot words in list, search, sort and filters; their
  sightings count toward "Most seen".

**Privacy**

- **FR-023**: Makes no network requests; translation, lookup and word splitting run on the phone.
- **FR-024**: Store nothing typed beyond FR-016; never read the host field's text.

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
  week of daily use.
- **SC-006**: Works in airplane mode; the translation needs the pair's data installed.
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.
- **SC-010**: A translation appears < 1.4 s after typing pauses (the 0.4 s wait included).
- **SC-011**: Typing the same ten sentences of about ten words on this keyboard and on the system keyboard
  in one sitting, five at normal speed and five as fast as possible, takes within 10% of the system
  keyboard's time with no more wrong or missing letters (yes/no, D20). Unmeasured.
- **SC-012**: A key shows its pressed state within one frame of the touch (≤ 16 ms at 60 Hz, ≤ 8 ms at
  120 Hz), measured with Instruments signposts on the phone (D21). Unmeasured.
- **SC-013**: A scripted burst of 100 keys at the fastest rate the UI test driver can send, and the same
  burst with two fingers overlapping, reach the composition complete and in order, with 0 lost or
  repeated keys (`swift test` for the hit-testing, a UI test on the simulator for the burst).
- **SC-014**: Keys respond < 0.3 s after the keyboard appears, even with the dictionary, list and translator
  still loading, and the first translation after focusing a field arrives within 1 s of the pause
  once the translator has been warmed (D2, D21). Unmeasured.

## Assumptions

- Other learning languages get the keyboard through the same language layer.
- Translation uses the same on-device translation and installed translation data as
  001-screenshot-translate-and-capture. CC-CEDICT (English) supplies meaning lookup, readings and
  word splitting; word frequency comes from a source whose licence allows commercial release,
  recorded in `docs/LICENSES.md`.
- Out of scope: fuzzy matching,
  autocorrect/prediction, learning from typing history, handwriting, voice, swipe, Traditional
  characters, tablet layouts.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is the
  globe key. Tactile feedback is a haptic and needs Full Access; the click sound follows the
  system's Keyboard Clicks setting.
- Shared storage is an App Group (paid Developer Program team, `project.yml`); the list must live
  there for the extension to reach it.
