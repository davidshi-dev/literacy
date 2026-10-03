# Research 004: Keyboard Translate & Capture

**R1 Find a word by its meaning.** CC-CEDICT stores definitions as JSON per entry, with no index.
Decision: `build_dict.py` also writes one FTS5 table of senses (`porter unicode61`, each sense held
once) and a frequency column from jieba's `dict.txt` (MIT). Exact matches use an anchored phrase
filtered to equal the sense; prefix and whole-word matches a phrase with a trailing `*`. Ranking:
whole-definition matches first, then frequency divided by the word's number of senses, so a
polysemous character ("friend" → 故) doesn't beat 朋友. Inflection: the query's lemma is tried too.
One letter matches whole definitions only. Rejected: `LIKE '%q%'` over the JSON (a full scan per
keystroke); SUBTLEX-CH (non-commercial terms).

**R9 Suggestion quality.** Dictionary lookup alone ranks poorly, and Apple's translation returns one
result. Decision (owner): lead with the translation, follow with up to five dictionary matches.

**R2 Translating a phrase inside the keyboard.** `AppleTranslator` already takes source and target,
so native → learning is the same type with the pair reversed. Whether `TranslationSession(installedSource:target:)`
runs in a keyboard extension, and whether its memory counts against the extension's limit, is not
documented. Decision: build behind `TextTranslating`, run device check D1 before the UI work, and
show word suggestions only, with a note, when it fails or the pack is missing.



**R4 Sharing permission.** iOS gives a keyboard the group container only with Full Access; without
it, reading the language pair from the group's defaults may also fail. Decision: the session takes
its pair and its collector as inputs. Without Full Access the extension passes no collector and the
default pair; D6 records what the pair really is in that case. Not verified.

**R6 Moving the list into the group.** `.externalStorage` crops sit in a hidden support folder
beside the store file, so a row copy by the app is heavier and riskier than moving files. Decision:
move `Vocabulary.store`, its `-wal` and `-shm`, and `.Vocabulary_SUPPORT` as files, before the store
opens, only when the group has no store yet. Verify by opening the moved store and comparing entry
and occasion counts before deleting the old files; keep the old files if they differ. Unit tests use
temporary folders. The language settings are copied the same way, once.

**R7 Two processes writing.** The unique key on entries (language, native, text) already
stores a word once when the app and keyboard save together. The app's list refetches when it becomes
active, so it shows words collected meanwhile.

**R8 Memory.** Keyboard extensions have a small limit. The dictionary is opened read-only and is
memory-mapped; the segmenter runs on the translation, off the main thread. D2 measures peak memory.

**R10 Typing-feel measurements (T035).** `KeyboardSignposts` (LiteracyKit) marks three intervals in the
`com.davidshi.literacy.keyboard` / `typing` signpost category: `TouchToRedraw` (finger lands to the next
frame, a display-link tick), `AppearToTouchable` (`viewWillAppear` to the keys on screen) and
`PauseToSuggestion` (the typing pause ends to the suggestions published). No phone numbers are recorded
here: the simulator's timings say nothing about the phone and Instruments can't be run on a device from
this environment. The before and after figures come from D21. Which keys the system keyboard enters on
landing and on lifting is a device observation: to be recorded in D20.
