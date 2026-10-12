# Tasks 010: Speak Words

- [x] T001 `SpeakerTests` (speak, toggle, replace, finish, stop, no voice) then `Speaker`, `SpeechSynthesizing`
- [x] T002 `LearningLanguage.speechLanguage`; `SimplifiedChinese` = zh-CN; stand-in language in tests
- [x] T003 `SystemSpeechSynthesizer` (playback session, releases when done)
- [x] T004 `SpeakButton` and `NoVoiceNotice`; `AppServices.speaker`
- [x] T005 Wire word sheet passage and word rows (FR-001, FR-004)
- [x] T006 Wire To Learn rows and detail (FR-002, FR-003)
- [x] T007 Stop speech when screens disappear (FR-008)
- [x] T009 Speak control on each sighting sentence in the word detail (FR-012)
- [ ] T008 Write the remaining Sim and Unit checks D3–D8 and D10–D11 (`quickstart.md`); D9 passes
- [x] T010 FR-013, SC-005: `SpeakButton` stops calling `synthesizer.hasVoice` (which builds a voice object) per row per render; `Speaker` caches the result per language and the screens read it once. Test with a counting `SpeechSynthesizing` fake in `SpeakerTests`.
- [ ] T011 Run D11 in `quickstart.md`.
