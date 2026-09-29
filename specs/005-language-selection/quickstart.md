# Checklist

**Sim** checks run with `tools/simulator_checks.sh` (simulator set to Chinese); **Phone** checks need translation
packs, airplane mode or a week of use. Unit tests cover FR-001, FR-002, FR-005, FR-006, FR-007a, FR-011, SC-004.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Fresh install: open More → Languages | Learning Chinese (Simplified), native English (the simulator is set to Chinese) | FR-002, FR-004 | Sim ✓ |
| D2 | Sim | With the simulator set to 简体中文, use the app | Every app label stays English; native is English, not the phone's Chinese | FR-001, FR-010 | Sim ✓ |
| D3 | Phone | Phone in Chinese: translate a Chinese web page | English overlay; word sheet shows pinyin and English definitions; list intact | FR-006, SC-001 | Open |
| D4 | Phone | Languages → My language | Names in English, no Chinese (Simplified); pick French → download prompt; after it, next capture translates to French, toggle reads "Show French", definitions labelled "Definitions in English" | FR-003, FR-008, FR-009 | Open |
| D5 | Phone | Switch back to English; then French again | Next capture is English with no download, ≤ 3 taps; each pair shows its own list intact | FR-007, FR-007a, SC-002 | Open |
| D6 | Phone | Airplane mode with an installed pair | Capture still works | FR-012 | Open |
| D7 | Phone | Remove the French pack in system settings while French is chosen; capture | Original + download notice, no crash; downloading translates the same screen without a new capture | edge cases | Open |
| D8 | Phone | A week with the phone in Chinese | No language-related problem | SC-005 | Open |

SC-003: search `Packages/LiteracyKit/Sources` and `App` for the learning-language implementation's terms
(for Simplified Chinese: `zh-Hans`, `Han.`, `Pinyin`, `CEDICT`, `simplifiedChinese`); matches belong only in
that implementation and its data.
