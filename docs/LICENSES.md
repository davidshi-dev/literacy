# Third-party data and licences

literacy ships no third-party code. Bundled data:

- **Alarm sound** (`App/Resources/AlarmRing.wav`): synthesised by `tools/build_alarm_sound.py` (sine beeps), no third-party audio, no licence obligations.

## CC-CEDICT

- **What**: Chinese–English dictionary, compiled by `tools/build_dict.py` into
  `Packages/LiteracyKit/Sources/LiteracyDictionary/Resources/cedict.sqlite` (release recorded in the
  database's `meta` table).
- **Source**: https://www.mdbg.net/chinese/dictionary?page=cc-cedict
- **Licence**: Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0).
- **Obligations**:
  - Attribution shown in the app's About screen:
    > Dictionary data from CC-CEDICT (https://cc-cedict.org), © MDBG, licensed under CC BY-SA 4.0.

    with a link to the licence (About, "Dictionary").
  - Share-alike applies to the dictionary data and adaptations of it (our SQLite conversion), not
    to the app's code. Before App Store release, make the converted database available under
    CC BY-SA 4.0 (e.g., publish `cedict.sqlite` or the build script output).
  - Commercial use is permitted.

## jieba word frequencies

- **What**: the per-word counts in jieba's `dict.txt`, joined to dictionary entries by
  `tools/build_dict.py` as `entries.frequency` to rank keyboard suggestions
  (004-keyboard-translate-and-capture, hold space to look a word up). The keyboard's pinyin table
  (`tools/build_rime_dict.py`) also contains the words of that list that CC-CEDICT lacks, all of them, read from their characters' readings (research R28); the list itself is not shipped.
- **Source**: https://github.com/fxsjy/jieba (`jieba/dict.txt`)
- **Licence**: MIT (Copyright (c) 2013 Sun Junyi).
- **Obligations**: keep this notice and the licence text with the app's licences (About: "Typing" credit, and the MIT text on the Licences screen).

## HSK 3.0 word levels

- **What**: the level of each word in `hsk30-expanded.csv`, joined to dictionary entries by
  `tools/build_dict.py` as `entries.hsk_level` (1-6, 7 for the 7-9 band) to order new words and label them
  (024-word-levels). The list itself is not shipped; only the level per word is.
- **Source**: https://github.com/ivankra/hsk30 (`hsk30-expanded.csv`)
- **Licence**: MIT (Copyright (c) 2023 Ivan Krasilnikov; Copyright (c) 2021 Shawky; Copyright (c) 2021 Pleco Inc.).
- **Origin**: the list reproduces the Ministry of Education's HSK 3.0 standard (2021), which states no licence.
  Accepted risk: the owner accepted this residual risk on 2026-10-31.
- **Obligations**: keep this notice and the licence text with the app's licences (About: "Word levels" credit with a link to the licence, and the MIT text, including the Pleco Inc. copyright, on the Licences screen).

## cjk-decomp (character parts)

- **What**: each character's top-level layout and direct parts in `cjk-decomp.txt`, turned by `tools/build_characters.py`
  (run by `tools/build_dict.py`) into the `characters` and `parts` tables of `cedict.sqlite`
  (022-character-breakdown). The file itself is not shipped; the roles (sound, meaning, shape) are derived at build time
  from CC-CEDICT readings and glosses.
- **Source**: https://github.com/amake/cjk-decomp, pinned to commit `c29b391fd6267e7a3541387e03a3dd60b1cd34d1` and the
  file's sha256 in `tools/cjkdecomp.lock` (checked on every read).
- **Licence**: the README offers the data under six licences; we take **Apache-2.0**. The original CodePlex page is gone,
  so the README is the only record of that offer.
- **Obligations**: keep the notice and the Apache-2.0 text with the app's licences (About credit and the text on the
  Licences screen: the README's offer and the Apache-2.0 text, built by `tools/build_licences.py`), and say the data
  was changed (converted to SQLite, parts given roles). Done: About's "Character parts" credit and the Licences text.

## Unicode Character Database (radical forms)

- **What**: `EquivalentUnifiedIdeograph.txt` links a radical form (⺮) to the character it stands for (竹).
  `tools/build_characters.py` uses it so a part written as a radical form takes that character's meaning and reading
  (022-character-breakdown). When that character has no meaning, `UnicodeData.txt` (same version) names the radical form
  ("CJK RADICAL BAMBOO") and the Kangxi radical with the same name (U+2F75), whose character stands in. Neither file is shipped.
- **Source**: https://www.unicode.org/Public/18.0.0/ucd/EquivalentUnifiedIdeograph.txt, its sha256 pinned in
  `tools/ucd-equivalent.lock`; https://www.unicode.org/Public/18.0.0/ucd/UnicodeData.txt, pinned in
  `tools/ucd-names.lock` (both checked on every read).
- **Licence**: Unicode License v3 (Copyright (c) 1991-2026 Unicode, Inc.).
- **Obligations**: keep the copyright notice and licence text with the app's licences (About: "Radical forms" credit and
  the licence text on the Licences screen, built by `tools/build_licences.py`).

## librime (pinyin input engine)

- **What**: the Rime input engine, linked statically into the keyboard extension as the prebuilt
  `librime-xcframework` (`RimeStatic`) by `Packages/LiteracyKit` (target `RimeEngine`,
  004-keyboard-translate-and-capture, type the learning language).
- **Source**: https://github.com/rime/librime (BSD-3-Clause), packaged by
  https://github.com/ghostflyby/librime-xcframework (BSD-3-Clause).
- **Bundled with it** (statically merged; texts in the package's `THIRD_PARTY_NOTICES`):
  librime plugins octagram, Lua and predict (each BSD-3-Clause; none is switched on by our schema);
  LevelDB, glog, gflags and darts-clone (BSD); marisa-trie (BSD-2-Clause, taken instead of its
  LGPL-2.1+ option); OpenCC (Apache-2.0); yaml-cpp and RapidJSON (MIT); Lua (MIT); TCLAP (MIT);
  Boost (Boost Software Licence).
- **Obligations**: keep these notices and the licence texts with the app's licences. Shown: About, "Typing" credit (summary and links), and in full on About's "Licences" screen: the packager's `THIRD_PARTY_NOTICES.md` and `LICENSE.txt` and the texts of `third-party-notices.zip` (every vcpkg port, the merged plugins, darts-clone, utf8-cpp), pinned in `tools/licences.lock` and assembled by `tools/build_licences.py` into `Packages/LiteracyKit/Sources/LiteracyKit/Resources/licences.txt`. A new librime-xcframework release means updating the lock.
- **Not used**: the Rime project's pinyin data (rime-luna-pinyin, rime-prelude, rime-octagram-data,
  LGPL-3.0) and rime-ice (GPL-3.0). Our schema's dictionary is generated from CC-CEDICT and jieba.

## Tatoeba Mandarin sentences (grammar model and example sentences)

- **What**: about 89,000 Mandarin sentences. Used to count character sequences (2 to 4 characters, plus sentence
  ends) for the keyboard's grammar model, built by `tools/build_rime_grammar.py` into `zh-hans-literacy.gram`
  (004-keyboard-translate-and-capture, type the learning language); to draw the example-sentence pass line
  (`tools/build_dict.py`, 011-word-practice Story 2): a few dozen numbers, `meta.sentence_lines` in `cedict.sqlite`;
  and **shipped as text**: the sentences that pass that line are bundled as `sentences.sqlite`
  (`tools/build_sentences.py`, `LiteracyDictionary`), used as the example sentence of a word that has no good
  sentence of its own (011-word-practice, 017). Each row keeps its Tatoeba sentence id, so a per-sentence credit
  link needs no rebuild. Traditional characters are made simplified by OpenCC (see Build tool below). A row of several
  sentences is cut into sentences with the kit's own split, and a text is kept once; sentences are not modified
  otherwise. Translations are not bundled.
- **Source**: https://tatoeba.org (export `cmn_sentences.tsv`, pinned by `tools/corpus.lock`; moving to a newer export is the manual procedure in `docs/testing.md`).
- **Licence**: CC BY 2.0 FR (Tatoeba's default for sentences).
- **Obligations**: attribution and the licence link (https://creativecommons.org/licenses/by/2.0/fr/) in the app's About screen ("Example sentences" section): "Example sentences come from
  Tatoeba (https://tatoeba.org), CC BY 2.0 FR, shared by its contributors." with a link to tatoeba.org (a blanket
  credit; the contributors are credited at tatoeba.org by sentence id). The keyboard's test sentences are left out.
- **Build tool**: `tools/rime-gram/build_gram.cc` uses darts-clone (BSD-2-Clause,
  https://github.com/s-yata/darts-clone), downloaded at build time and not shipped as source.
- **Build tool**: `tools/rime_corpus.py` uses OpenCC 1.4.2 (`pip install opencc==1.4.2`, released 2026-08-22;
  Apache-2.0, https://github.com/BYVoid/OpenCC), its `t2s` configuration, to make the traditional lines simplified by
  phrase (什麽 to 什么, 於 to 于). It is installed into the gitignored `tools/.cache/py` by `python3 tools/rime_corpus.py`,
  used only while building the pass line, the sentence bank and the keyboard's prediction files, and is neither shipped nor linked into the app, so it needs no notice in About. The earlier per-character table left forms such as 什麽 in the bank.

## Server development tools (not shipped)

- **What**: `wrangler`, `vitest`, `@cloudflare/vitest-plugin`, `@cloudflare/workers-types` and
  `typescript`, pinned exactly in `server/package.json`. They build, test and deploy the Worker in
  `server/` (007-telemetry-logging); none is in the app or the Worker's own bundle beyond what the
  Workers runtime provides.
- **Licence**: MIT or Apache-2.0 each.
- **Obligations**: none for the app.

## FSRS-6 scheduling parameters

- **What**: the published FSRS-6 formulas and default parameters (21 numbers), implemented in
  `Packages/LiteracyKit/Sources/LiteracyKit/Practice/Scheduler.swift` to decide when a practised word is next
  due (011-word-practice). No code or package is taken from the project; the model is written in the kit.
- **Source**: https://github.com/open-spaced-repetition (MIT).
- **Obligations**: none beyond this credit.
