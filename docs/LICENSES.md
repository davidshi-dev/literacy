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
