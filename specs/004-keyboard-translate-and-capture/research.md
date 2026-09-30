# Research 004: Keyboard Translate & Capture

**R1 Find a word by its meaning.** CC-CEDICT stores definitions as JSON per entry, with no index.
Decision: `build_dict.py` also writes a single FTS5 table of senses with the `porter unicode61` tokenizer, holding each sense once. Exact
matches use an anchored phrase (`^"q"`) filtered to equal the sense, prefix and whole-word matches a
phrase with a trailing `*`. Rejected: `LIKE '%q%'` over the JSON (a full scan of ~120k
entries per keystroke, too slow for SC-004); an in-memory index (memory limit).

**R2 Translating a phrase inside the keyboard.** `AppleTranslator` already takes source and target,
so native → learning is the same type with the pair reversed. Whether `TranslationSession(installedSource:target:)`
runs in a keyboard extension, and whether its memory counts against the extension's limit, is not
documented. Decision: build behind `TextTranslating`, run device check D1 before the UI work, and
show word suggestions only, with a note, when it fails or the pack is missing.

**R9 Suggestion quality.** Dictionary meaning lookup alone ranks poorly for polysemous characters
("friend" → 故). Decision: translate every typed text, not only phrases, and lead with the
translation; dictionary matches follow as alternatives, at most four words of input.

**R3 Ranking (FR-007).** Tiers: a sense equal to the query (ignoring a leading "to "); a sense that
starts with it; a sense containing it as whole words; stemmed matches. Within a tier, higher word
frequency first, then fewer characters. Inflection: the query's lemma (NaturalLanguage) is tried as
well as the query.

**R4 Sharing permission.** iOS gives a keyboard the group container only with Full Access; without
it, reading the language pair from the group's defaults may also fail. Decision: the session takes
its pair and its collector as inputs. Without Full Access the extension passes no collector and the
default pair; D6 records what the pair really is in that case. Not verified.

**R5 Frequency data.** CC-CEDICT has none. Decision: jieba `dict.txt` (MIT), counts per word, joined
to entries by simplified form; unmatched words get 0. Rejected: SUBTLEX-CH (non-commercial terms);
Wiktionary frequency lists (a few thousand words only).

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
memory-mapped; the segmenter runs only when a suggestion is inserted. D2 measures peak memory.
