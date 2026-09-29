# Device Checklist

Run on the iPhone. Unit tests cover FR-001, FR-002, FR-005, FR-006, FR-007a, FR-011, SC-004.

| # | Check | Expected | Covers | Result |
|---|---|---|---|---|
| D1 | Fresh install, phone in English: open Languages | Learning Chinese (Simplified), native English | FR-002, FR-004 | Open |
| D2 | Set the phone to 简体中文; relaunch | App labels stay English; native still English | FR-001, FR-010 | Open |
| D3 | Phone in Chinese: translate a Chinese web page | English overlay; word sheet shows pinyin and English definitions; list intact | FR-006, SC-001 | Open |
| D4 | Languages → My language | Names in English, no Chinese (Simplified); pick French → download prompt; after it, next capture translates to French, toggle reads "Show French", definitions labelled "Definitions in English" | FR-003, FR-008, FR-009 | Open |
| D5 | Switch back to English; then French again | Next capture is English with no download, ≤ 3 taps; each pair shows its own list intact | FR-007, FR-007a, SC-002 | Open |
| D6 | Airplane mode with an installed pair | Capture still works | FR-012 | Open |
| D7 | Remove the French pack in system settings while French is chosen; capture | Original + download notice, no crash; downloading translates the same screen without a new capture | edge cases | Open |
| D8 | A week with the phone in Chinese | No language-related problem | SC-005 | Open |

SC-003: search `Packages/LiteracyKit/Sources` and `App` for the learning-language implementation's terms
(for Simplified Chinese: `zh-Hans`, `Han.`, `Pinyin`, `CEDICT`, `simplifiedChinese`); matches belong only in
that implementation and its data.
