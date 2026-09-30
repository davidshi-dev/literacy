# Research 004: Keyboard Translate & Capture

**R1 Suggestions from translation only.** Dictionary lookup by meaning ranked poorly for polysemous
characters ("friend" → 故), and CC-CEDICT has no word frequencies. Decision (owner): every typed
text is translated on the phone and the translation is the one suggestion. Cost: nothing appears
until the 1 s pause, there are no alternatives, and it needs the pair's translation data. The
dictionary stays for readings and word splitting only.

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
