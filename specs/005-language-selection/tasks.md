# Tasks

All implementation is done. What remains:

- [ ] Write and run the Sim and Unit checks (see "Checks still to automate" below) (the Languages and app-language checks pass)
- [ ] Story 1: measure on the reference set once it exists (see `001-screenshot-translate-and-capture`)

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Story 1] Simulator: Simulator set to 简体中文: capture a drawn Chinese screen with the translator stand-in → English overlay; word sheet shows pinyin and English definitions; list intact. (Languages flow runs on a Chinese simulator; capture flow runs on English)
- [x] [Story 1] Unit test: `NoNetworkTests`; a capture with a translator that opens no connection → Capture still works. (`NoNetworkTests` scans every source for connection APIs; `CaptureSessionTests` captures, translates and collects with a stand-in translator)
- [x] [Story 1] Unit test: 100 captures with the phone's locale set to zh-Hans and the learning language injected (`research.md`: the locale is never consulted) → No language-related problem. (replaces "a week with the phone in Chinese"; `PhoneLocaleTests`)
- [ ] [Stories 2, 3] Simulator (partly done): Languages → My language with `-uitest-catalog on`; pick French; capture with `-uitest-translator missing`, then `installed` → Names in English, no Chinese (Simplified); French → download prompt; after it the next capture translates, the toggle reads "Show French", definitions labelled "Definitions in English". (LanguagesUITests: French offered and chosen; labels asserted; the capture half to add)
- [ ] [Story 2] Simulator: Switch to English, then French again, with the stand-in translator for each pair → Next capture is English with no download, ≤ 3 taps; each pair shows its own list intact.
- [ ] Simulator: `-uitest-translator missing` while French is chosen; capture; then switch the stand-in to `installed` → Original + download notice, no crash; translating the same screen needs no new capture. (the missing-pack flow exists in CaptureFlowsUITests; the same-screen retry is not asserted)
