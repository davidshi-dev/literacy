# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

The simulator has no translation packs, so the pack and the language list are stand-ins (`-uitest-translator`, `-uitest-catalog`). Unit tests cover Stories 1, 2 and 3.

## Story 1: The app keeps working when the phone's language changes

- Automated (simulator): Fresh install: open More → Languages → Learning Chinese (Simplified), native English (the simulator is set to Chinese).
- Automated (simulator): With the simulator set to 简体中文, use the app → Every app label stays English; native is English, not the phone's Chinese.
- Not automated (simulator): Simulator set to 简体中文: capture a drawn Chinese screen with the translator stand-in → English overlay; word sheet shows pinyin and English definitions; list intact. (Languages flow runs on a Chinese simulator; capture flow runs on English)
- Not automated (unit test): `NoNetworkTests`; a capture with a translator that opens no connection → Capture still works.
- Not automated (unit test): 100 captures with the phone's locale set to zh-Hans and the learning language injected (`research.md`: the locale is never consulted) → No language-related problem. (replaces "a week with the phone in Chinese")

## Story 2: Choose my native language

- Partly automated (simulator): Languages → My language with `-uitest-catalog on`; pick French; capture with `-uitest-translator missing`, then `installed` → Names in English, no Chinese (Simplified); French → download prompt; after it the next capture translates, the toggle reads "Show French", definitions labelled "Definitions in English". (LanguagesUITests: French offered and chosen; labels asserted; the capture half to add)
- Not automated (simulator): Switch to English, then French again, with the stand-in translator for each pair → Next capture is English with no download, ≤ 3 taps; each pair shows its own list intact.

## Story 3: See which language I'm learning

- Automated (simulator): Fresh install: open More → Languages → Learning Chinese (Simplified), native English (the simulator is set to Chinese).
- Partly automated (simulator): Languages → My language with `-uitest-catalog on`; pick French; capture with `-uitest-translator missing`, then `installed` → Names in English, no Chinese (Simplified); French → download prompt; after it the next capture translates, the toggle reads "Show French", definitions labelled "Definitions in English". (LanguagesUITests: French offered and chosen; labels asserted; the capture half to add)

## Edge cases and cross-cutting

- Not automated (simulator): `-uitest-translator missing` while French is chosen; capture; then switch the stand-in to `installed` → Original + download notice, no crash; translating the same screen needs no new capture. (the missing-pack flow exists in CaptureFlowsUITests; the same-screen retry is not asserted)

Story 3: search `Packages/LiteracyKit/Sources` and `App` for the learning-language implementation's terms
(for Simplified Chinese: `zh-Hans`, `Han.`, `Pinyin`, `CEDICT`, `simplifiedChinese`); matches belong only in
that implementation and its data.
