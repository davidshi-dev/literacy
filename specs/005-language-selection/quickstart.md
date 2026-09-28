# Quickstart: Language Selection

## Automated

```sh
cd Packages/LiteracyKit && swift test
```

Expected: all tests pass, including `LanguageSettingsStoreTests`, `NativeLanguageOptionsTests`,
`SimplifiedChineseTests` and the stand-in-language recognizer test (SC-004).

SC-003 check. Expect matches only in the Chinese implementation (`Languages/SimplifiedChinese.swift`,
`Dictionary/`, `Segmentation/`, `Recognition/Passage.swift`'s `Han`) plus the store call sites
deferred to Phase B:

```sh
grep -rn "zh-Hans\|Han\.\|Pinyin\|CEDICT\|simplifiedChinese" Packages/LiteracyKit/Sources App
```

## Manual device checklist (constitution IV)

- D1 Fresh install, phone in English: Languages shows learning Chinese (Simplified), native English.
- D2 Set phone to 简体中文. Relaunch. App labels in English; native still English (US1-3).
- D3 Phone in Chinese: Translate Screen on a Chinese web page → English overlay, word sheet pinyin +
  English definitions; To Learn list intact (US1-1, SC-001).
- D4 Languages → My language: names in English, no Chinese (Simplified) in the list; pick French;
  download prompt appears; after download, next capture translates to French, toggle reads
  "Show French", definitions labelled "Definitions in English" (US2, US3).
- D5 Switch back to English: next capture is English with no download (SC-002, ≤ 3 taps).
- D6 Airplane mode: capture still works with an installed pair (FR-012).
- D7 Remove the French pack in iOS Settings while French is chosen: capture shows original +
  download notice, no crash.
