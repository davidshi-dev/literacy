# Tasks 010: Speak Words

- [x] `SpeakerTests` (speak, toggle, replace, finish, stop, no voice) then `Speaker`, `SpeechSynthesizing`
- [x] `LearningLanguage.speechLanguage`; `SimplifiedChinese` = zh-CN; stand-in language in tests
- [x] `SystemSpeechSynthesizer` (playback session, releases when done)
- [x] `SpeakButton` and `NoVoiceNotice`; `AppServices.speaker`
- [x] Wire word sheet passage and word rows (Stories 1, 2)
- [x] Wire To Learn rows and detail (Story 1)
- [x] Stop speech when screens disappear (Story 2)
- [x] Speak control on each sighting sentence in the word detail (Story 1)
- [ ] Write the remaining Sim and Unit checks listed as not automated (`quickstart.md`); the no-voice flow passes
- [x] Story 3: `SpeakButton` stops calling `synthesizer.hasVoice` (which builds a voice object) per row per render; `Speaker` caches the result per language and the screens read it once. Test with a counting `SpeechSynthesizing` fake in `SpeakerTests`.
- [ ] Run the scrolling check in `quickstart.md`.
