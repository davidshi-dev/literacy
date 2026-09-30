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
