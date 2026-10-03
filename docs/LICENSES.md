# Third-party data and licences

literacy ships no third-party code. Bundled data:

## CC-CEDICT

- **What**: Chinese–English dictionary, compiled by `tools/build_dict.py` into
  `Packages/LiteracyKit/Sources/LiteracyDictionary/Resources/cedict.sqlite` (release recorded in the
  database's `meta` table).
- **Source**: https://www.mdbg.net/chinese/dictionary?page=cc-cedict
- **Licence**: Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0).
- **Obligations**:
  - Attribution shown in the app's About screen (FR-020):
    > Dictionary data from CC-CEDICT (https://cc-cedict.org), © MDBG, licensed under CC BY-SA 4.0.
  - Share-alike applies to the dictionary data and adaptations of it (our SQLite conversion), not
    to the app's code. Before App Store release, make the converted database available under
    CC BY-SA 4.0 (e.g., publish `cedict.sqlite` or the build script output).
  - Commercial use is permitted.

## jieba word frequencies

- **What**: the per-word counts in jieba's `dict.txt`, joined to dictionary entries by
  `tools/build_dict.py` as `entries.frequency` to rank keyboard suggestions
  (004-keyboard-translate-and-capture FR-007). Only the counts are used; the word list is not shipped
  on its own.
- **Source**: https://github.com/fxsjy/jieba (`jieba/dict.txt`)
- **Licence**: MIT (Copyright (c) 2013 Sun Junyi).
- **Obligations**: keep this notice and the licence text with the app's licences.

## librime (pinyin input engine)

- **What**: the Rime input engine, linked statically into the keyboard extension as the prebuilt
  `librime-xcframework` (`RimeStatic`) by `Packages/LiteracyKit` (target `RimeEngine`,
  004-keyboard-translate-and-capture FR-039–FR-043).
- **Source**: https://github.com/rime/librime (BSD-3-Clause), packaged by
  https://github.com/ghostflyby/librime-xcframework (BSD-3-Clause).
- **Bundled with it** (statically merged; texts in the package's `THIRD_PARTY_NOTICES`):
  librime plugins octagram, Lua and predict (each BSD-3-Clause; none is switched on by our schema);
  LevelDB, glog, gflags and darts-clone (BSD); marisa-trie (BSD-2-Clause, taken instead of its
  LGPL-2.1+ option); OpenCC (Apache-2.0); yaml-cpp and RapidJSON (MIT); Lua (MIT); TCLAP (MIT);
  Boost (Boost Software Licence).
- **Obligations**: keep these notices and the licence texts with the app's licences (About screen).
- **Not used**: the Rime project's pinyin data (rime-luna-pinyin, rime-prelude, rime-octagram-data,
  LGPL-3.0) and rime-ice (GPL-3.0). Our schema's dictionary is generated from CC-CEDICT and jieba.
