# Checklist

Every row is a Unit or Sim check (`tools/test.sh sim`, docs/testing.md); nothing needs the phone. The simulator
has no translation packs, so the pack and the language list are stand-ins (`-uitest-translator`,
`-uitest-catalog`). Unit tests cover FR-001, FR-002, FR-005, FR-006, FR-007a, FR-011, SC-004.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Fresh install: open More → Languages | Learning Chinese (Simplified), native English (the simulator is set to Chinese) | FR-002, FR-004 | Sim ✓ |
| D2 | Sim | With the simulator set to 简体中文, use the app | Every app label stays English; native is English, not the phone's Chinese | FR-001, FR-010 | Sim ✓ |
| D3 | Sim | Simulator set to 简体中文: capture a drawn Chinese screen with the translator stand-in | English overlay; word sheet shows pinyin and English definitions; list intact | FR-006, SC-001 | Open (Languages flow runs on a Chinese simulator; capture flow runs on English) |
| D4 | Sim | Languages → My language with `-uitest-catalog on`; pick French; capture with `-uitest-translator missing`, then `installed` | Names in English, no Chinese (Simplified); French → download prompt; after it the next capture translates, the toggle reads "Show French", definitions labelled "Definitions in English" | FR-003, FR-008, FR-009 | Sim partial (LanguagesUITests: French offered and chosen; labels asserted; the capture half to add) |
| D5 | Sim | Switch to English, then French again, with the stand-in translator for each pair | Next capture is English with no download, ≤ 3 taps; each pair shows its own list intact | FR-007, FR-007a, SC-002 | Open |
| D6 | Unit | `NoNetworkTests`; a capture with a translator that opens no connection | Capture still works | FR-012 | Open |
| D7 | Sim | `-uitest-translator missing` while French is chosen; capture; then switch the stand-in to `installed` | Original + download notice, no crash; translating the same screen needs no new capture | edge cases | Open (the missing-pack flow exists in CaptureFlowsUITests; the same-screen retry is not asserted) |
| D8 | Unit | 100 captures with the phone's locale set to zh-Hans and the learning language injected (`research.md`: the locale is never consulted) | No language-related problem | SC-005 | Open (replaces "a week with the phone in Chinese") |

SC-003: search `Packages/LiteracyKit/Sources` and `App` for the learning-language implementation's terms
(for Simplified Chinese: `zh-Hans`, `Han.`, `Pinyin`, `CEDICT`, `simplifiedChinese`); matches belong only in
that implementation and its data.
