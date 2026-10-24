# Spec 004: Keyboard (Type & Capture)

**Status**: Approved · Partly met (0 of 6 stories met). The keyboard is built and in use; the
keyboard simulator flows pass, and most other checks are not automated yet. Not built: the licence
credits screen. One accuracy target is red (see
Story 1).
**Depends on**: screenshot capture (the rules for collecting words) and language selection (the
language pair).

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

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Type the learning language (P1) · Partly met

"nihaoma" → 你好吗.

- A custom keyboard is usable wherever the system allows third-party keyboards, named for its
  learning language ("Chinese (Simplified)"); each language added later gets its own.
- It uses the native and learning language chosen in settings, following a change the next time the
  keyboard appears, and never assumes there is only one learning language. It always opens in typing
  mode.
- Keys: QWERTY letters, shift, delete, space, return, numbers/symbols, next-keyboard key. The numbers
  page (`123`) has a `#+=` key at the left of its bottom letter row opening a second symbols page
  (`[ ] { } # % ^ * + = _ \ | ~ < > € £ ¥ •`, then `. , ? ! '`) whose matching key is `123`; `ABC`
  returns from the numbers page to the letters.
- Typed letters stay in a composition bar, split into syllables with a thin separator, until a
  candidate, a suggestion or the text is inserted. Candidates appear beside it after every keystroke
  with no pause.
- The keyboard looks like the system keyboard: key shapes, spacing, light and dark colours, a preview
  bubble above a pressed letter, and a bar above the keys with the typed text and the suggestions side
  by side, divided by thin lines. With nothing typed the bar says "Hold space to search by meaning".
  The typed text takes only the room it needs; a line too long for its share drops its start so the
  newest letters stay in view.
- The bar shows the candidates or suggestions that fit and never scrolls sideways. While there are
  any, an arrow at its far right opens a list of all of them in place of the bar and keys, at the same
  keyboard height. The list's first row is suggestions with the arrow, now pointing up, at its right
  edge; the rest follow below and scroll vertically. Tapping an entry inserts it and closes the list;
  long-press shows its definitions; the list also closes when the bar is empty.
- Any letter string is split into syllables in every valid way; when the split is ambiguous
  (`xian` / `xi'an`) the candidates cover the likely splits, and an apostrophe key forces one. Tones
  are not typed; `v` stands for ü. Fuzzy pinyin is always on: `z`/`zh`, `s`/`sh`, `c`/`ch`, `an`/`ang`,
  `en`/`eng`, `in`/`ing`, `ian`/`iang` and `uan`/`uang` can be mixed up in either direction, and the
  letters as typed rank above the mixed-up ones.
- Candidates, best first: a whole-input sentence, then words and phrases from the start of the
  input, longest first, then single characters. Each shows its reading aid and, where known, a short
  meaning in the user's language: a word's first definition at once, the best candidate's translation
  once typing has paused. Ranking uses learned choices, then word and phrase frequency. For an input of
  more than one syllable a single character is offered only if no multi-character word or phrase begins
  the input.
- Common conversational phrases typed as unspaced pinyin (`nizhezhou` → 你这周,
  `zhegeyaoduoshaoqian` → 这个要多少钱) are offered as one whole-input or leading phrase candidate even
  when no dictionary entry or sentence list holds that exact phrase, and the order of the top
  candidates matches the system Chinese keyboard's for those inputs.
- Choosing a candidate that covers the start of the input inserts it at once; the remaining letters
  stay in the composition with new candidates.
- Space inserts the first candidate; with no composition it is an ordinary space. Return inserts the
  letters as typed; with no composition it is a line break. Delete removes the last letter of the
  composition; with no composition it deletes from the field.
- With no composition the punctuation keys insert the learning language's punctuation (`，。？！`);
  numbers insert directly.
- Targets:
  - Typing a 10-syllable sentence by pinyin takes within 25% of the system Chinese keyboard's time in
    the same simulator run.
  - Candidates appear in under 100 ms after a keystroke at the 95th percentile.
  - For 100 common sentences typed as full unspaced pinyin the exact sentence is in the top 3 for at
    least 80%; for 200 common words the word is in the top 5 for at least 95%.
  - For 100 conversational phrases of 2–8 syllables the phrase is first for at least 70% and in the
    top 3 for at least 90%; the system Chinese keyboard's first choice is first for at least 80% of
    the same list (the comparison run in the host).
  - For every input of 2 or more syllables that has a multi-character candidate, none of the first 5
    candidates is a single character.
  - Works in airplane mode.

**Open:**
- Met by simulator flow: choosing the start of the input keeps the rest, space and return, hold/
  insert/cancel, the list and its arrow, long-press meanings.
- Built; checks not written: the symbols page, ambiguous splits and fuzzy pinyin, bare space and
  delete, Chinese punctuation, the bar's snapshots in light and dark.
- Measured red: conversational phrases are top 3 at 87% against the 90% target (the sweep of
  settings is done; what is left is the composer or a larger corpus).
- Unmeasured: typing time against the system keyboard, candidate latency, the accuracy
  sets (the held-out set is written); the phone's number for airplane mode is a phone note.

### Story 2: Typing feels like the system keyboard (P1) · Partly met

The standard is the system keyboard in the same simulator run; both modes.

- Every touch in the key area reaches a key: gaps between keys and rows and the screen-edge margins
  belong to the nearest key, and an edge key works over its whole width as far as the system delivers
  touches.
- A key's pressed colour, preview bubble, haptic and click show when the finger lands. A letter is
  entered when the finger lifts, on the key under the finger then; sliding to a neighbour changes the
  letter, sliding off the keyboard cancels it. Delete and shift act on landing. Which keys act on
  landing or lifting is checked against the system keyboard in the same simulator run and recorded in
  `research.md`.
- Fingers are independent: a second key can be touched before the first is lifted. Each touch has its
  own pressed state and bubble, and every key is entered once, in landing order.
- Pressing or releasing a key redraws only that key and its bubble, and its response never waits for
  suggestions, translation, the dictionary or a save.
- Each key tap gives tactile feedback, and the click sound where the system's keyboard clicks are on;
  an app setting turns the tactile feedback off.
- Shift works as on the system keyboard: one tap capitalizes the next letter and shows on the key; a
  double tap turns caps lock on and a tap turns it off; the keyboard starts shifted when the field's
  capitalization setting asks for it (never its text).
- Delete repeats while held, starting after a short hold and speeding up, timed against the system
  keyboard in the same simulator run.
- A key's preview bubble is the same size on every row, including the top row, and is
  semi-transparent so what is behind it shows through, in light and dark appearance.
- The keyboard is the same height however it appears: the first time after the app opens, after the
  globe key, or shown again in the same app. iOS 26+ adds space above a custom keyboard on every
  showing but the first after the app opens (an iOS bug, `research.md` R29); the keyboard adds the same
  space itself on that first showing, on the phone only (the simulator doesn't add it).
- Keys are usable the moment the keyboard appears. The dictionary, shared list and translator load in
  the background and their features become available when ready; the keyboard view is built once and
  reused. One translator per language pair is kept and warmed in the background, so the first
  translation after focusing a field doesn't pay the model load.
- Inserting a suggestion puts its text into the field first; its words are saved afterwards, so a tap
  never waits for the save. A failed save is reported once.
- Work for text that has since changed (translation, dictionary lookup, word splitting) is cancelled
  at the next key and never runs on the main thread.
- Targets:
  - Ten sentences of about ten words, five at normal speed and five as fast as possible, take within
    10% of the system keyboard's time with no more wrong or missing letters (same-run comparison).
  - A key shows its pressed state within one frame of the touch (16 ms at 60 Hz, 8 ms at 120 Hz),
    measured with signpost intervals on the simulator; the number bounds what the app adds, not the
    phone's chip.
  - A scripted burst of 100 keys, and the same burst with two fingers overlapping, reach the
    composition complete and in order with 0 lost or repeated keys.
  - Keys respond within 0.3 s after the keyboard appears even while the dictionary, list and
    translator load; the first translation after focusing a field arrives within 1 s of the pause
    once the translator is warm; the keyboard appears in under 1 s and is never killed by the system
    in a week of daily use, with the typing data loaded.
  - Taps on the edge keys (q, p, delete) 8 pt from the screen edge are entered every time over 25
    taps each, and show pressed within the same one-frame budget as a central key.
  - On a screenshot of each row the bubble has the same height on all four rows and the keys behind it
    are visible through it.

**Open:**
- Met by simulator flow on iOS 26.5 and 27.0: edge keys entered every time, equal
  bubble on every row, burst and overlapping touches drop no keys.
- Partly: the two-thumb, slide, caps-lock and hold-delete flows pass; timing against the system
  keyboard is unmeasured.
- Built, checks not written or unmeasured: the one-frame press time, the 0.3 s response while loading,
  the haptic stand-in, the shift-on-field-setting, "never waits for suggestions".
- Met on the phone (owner, 2026-10-24): the same height on a first showing, after the globe key and shown
  again (R29). The rule is unit-tested; the simulator doesn't show the iOS space, so no simulator flow covers
  it; `KeyboardHeightProbeUITests` measures it on the phone (`tools/device_probe.sh`).

### Story 3: Hold space to look a word up by meaning, insert it and collect it (P2) · Partly met

"train station" → tap a suggestion.

- Holding the space bar for 0.4 s, with a haptic, switches to search mode; the bar and space bar show
  the mode. A tap on space still inserts the first candidate; the hold inserts no space.
- Letters already in the composition when the hold fires are cleared: search opens with an empty
  query, so what is typed next is the native language, not a continuation of the reading.
- Search mode ends when a suggestion is inserted, return is pressed or a cancel key is tapped; the
  keyboard then returns to typing with an empty composition.
- Typing and search share only the keyboard's common parts (keys, feedback, candidate bar and list,
  insertion, collection, language layer). Neither mode's logic can be reached from the other, and
  either works with the other removed.
- Suggestions come once typing has paused 0.4 s, with a loading indicator from the first keystroke:
  the translation of the typed text first, then up to five learning-language words whose definitions
  match (none for a text over four words), each with its reading aid and, for a word, its short
  definition. Dictionary matches rank whole-definition matches first, then common before rare, and
  search the dictionary's definition language (English today), whatever the native language.
- Long-press on a suggestion or candidate shows what it means without inserting: all its definitions
  when it is one dictionary word, otherwise its translation ("Looking up…" meanwhile), or a note that
  none is available.
- In search, space, numbers and symbols add to the composition; return inserts the typed text; tapping
  a suggestion inserts it and clears the bar.
- An inserted search suggestion is split into dictionary words by the usual word splitting (as in
  screenshot capture) and each word is collected into the current pair's list. Only search insertions
  are collected; words typed by reading aid are not.
- Each insertion records one example shared by its words: inserted text, reading aid, typed
  native-language text, origin "keyboard", date; no image.
- A suggestion already in the list shows its familiarity; newly collected words are marked briefly
  without interrupting typing.
- When a word can't be saved (list unavailable or save fails): it is inserted anyway, not collected,
  and the keyboard says so once per session. Nothing is queued.
- The keyboard never changes familiarity. Typed text is not collected.
- The list lives where app and keyboard can both read and write it; existing words are kept when it
  moves.
- In the app, keyboard examples show the inserted text, reading aid, typed text, keyboard marker and
  date, and look right without an image. Keyboard words behave like screenshot words in list, search,
  sort and filters; their sightings count toward "Most seen".
- Targets:
  - Typing a word or phrase and inserting a suggestion takes under 10 s; the hold fires within 0.5 s
    and a lookup round trip (hold, type, insert, back to typing) takes under 10 s.
  - For 100 common English words or phrases the expected word is in the top 5 dictionary matches for
    at least 90%.
  - A translation appears within 1.4 s of typing pausing (the 0.4 s wait included).
  - After the list moves to shared storage, every earlier word and example is present.
  - A hundred keyboard insertions and a hundred captures collect at least 20 new words with no blocking failure.
  - Removing either mode's code leaves the other building and its tests passing.

**Open:**
- Met by simulator flow: hold space opens search, insert returns to typing, cancel, hold with letters
  typed, hold-search finds 朋友 for "friend".
- Met by unit tests: a sentence insertion collects each word once into the real list with one example
  that lists them; the same word inserted twice is two sightings of one entry and deleting it removes
  both; a hundred keyboard insertions and a hundred captures add at least 20 words with no failure.
- Built, checks not written: the translation path in the keyboard (needs a keyboard translator
  stand-in), symbols joining the composition on the simulator, inflected queries, the haptic, the
  once-per-session save-failure note on the simulator.
- Unmeasured: the lookup top-5 hit rate, the 1.4 s translation time. The migration of earlier words to
  shared storage is covered by unit tests; its simulator half needs the previous build.

### Story 4: The keyboard learns my choices and what I capture (P3) · Partly met

- When a typing candidate is chosen, the keyboard remembers its text and letters, how often and when
  last, so the same letters rank it first next time. A candidate chosen once ranks first the next time
  its letters are typed.
- Words and sentences captured in the app also teach it: the words in the To Learn list and the
  sentences they were captured in are candidates and rank above equally common words and phrases. A
  word or sentence captured in the app is among the top 3 candidates the first time its letters are
  typed, without ever having been chosen on the keyboard.
- Only the chosen text and its letters are stored, never surrounding text or the field's content.
  They live where the keyboard can write them and are never sent anywhere, and the app can clear them.
  Captured words and sentences are read from the app's own list, never copied elsewhere.

**Open:**
- Built and checked: a candidate chosen once ranks first next time, and the app's "Clear learned
  choices" button (confirmed, disabled with a reason when nothing is learned) puts the usual order back
  in a keyboard that is already running.
- Not written: the checks that captured words are in the top 3.
- Unmeasured on the phone: that the running keyboard picks up the clearing the next time it appears.

### Story 5: Keyboard setup (P4) · Partly met

- Setup has a keyboard step: how to enable it, why sharing permission is asked, that nothing typed
  leaves the phone, and a link to system settings. It shows complete where the system lets the app
  tell, and stays reachable after setup.

**Open:** built; the simulator flow needs a Full Access stand-in (`-uitest-fullaccess`). The licence
credits for the bundled typing data are not on the About screen yet.

### Story 6: Nothing typed leaves the phone (P1) · Partly met

- No network requests: translation, lookup, candidate ranking and word splitting run on the phone.
  Translation needs the pair's data installed.
- Nothing typed is stored beyond an insertion's example record and learned choices; the host field's
  text is never read.

**Open:** the no-network rule is covered by a scan of the keyboard's sources; the keyboard flows with
a connection-less translator and the missing-data mode are not written.

## Edge Cases

- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Numbers and symbols come from pages; in search with text in the bar they join it, like space, and
  with the bar empty they are inserted directly.
- Letters that are not a valid reading ("hello", "xyz") → the only candidate is the letters as typed.
- The pinyin engine has no session (its start failed, or both restarts after clearing learned choices
  failed) → the keyboard acts as with no engine: the letters as typed, never keys that do nothing.
- A learning language with no reading aid to type → the keyboard types that language directly, and
  holding space still opens search.
- App and keyboard save at once → both succeed; the word is stored once.
- Translation data for the pair missing, or translation fails → the bar says so, dictionary matches
  are still suggested, and the typed text can still be inserted.
- Inflected queries ("eating") match the base word where the dictionary lists it.
- A secure text field → the system keyboard is used (the system enforces it).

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
  row's bubble can only be as tall as the room inside the keyboard above it.
- The system keeps touches within about 5 pt of the screen's left and right edges for its own gestures:
  they never reach the keyboard, and nothing the keyboard does changes that.
- Extension memory is limited (about 60-77 MB); typing data loads on demand and is measured on the
  phone. The system's hold-space cursor gesture isn't available to a custom keyboard, so the hold is
  free for the mode switch.
- Shared storage, including learned choices, is an App Group (paid Developer Program team,
  `project.yml`); the list must live there for the extension to reach it.
