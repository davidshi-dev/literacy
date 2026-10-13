# Tasks 010: Speak Words

- [x] `SpeakerTests` (speak, toggle, replace, finish, stop, no voice) then `Speaker`, `SpeechSynthesizing`
- [x] `LearningLanguage.speechLanguage`; `SimplifiedChinese` = zh-CN; stand-in language in tests
- [x] `SystemSpeechSynthesizer` (playback session, releases when done)
- [x] `SpeakButton` and `NoVoiceNotice`; `AppServices.speaker`
- [x] Wire word sheet passage and word rows (Stories 1, 2)
- [x] Wire To Learn rows and detail (Story 1)
- [x] Stop speech when screens disappear (Story 2)
- [x] Speak control on each sighting sentence in the word detail (Story 1)
- [ ] Write the remaining Sim and Unit checks (see "Checks still to automate" below); the no-voice flow passes
- [x] Story 3: `SpeakButton` stops calling `synthesizer.hasVoice` (which builds a voice object) per row per render; `Speaker` caches the result per language and the screens read it once. Test with a counting `SpeechSynthesizing` fake in `SpeakerTests`.
- [ ] Run the scrolling check (see "Checks still to automate" below).

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Stories 1, 2, 3] Simulator (partly done): In To Learn, tap the speaker on a row → The synthesizer is asked for the word in `zh-Hans` within 0.5 s, the row stays in the list, the icon shows stop while speaking. (speak and stop pass in CaptureFlowsUITests; the 0.5 s and the language are not asserted) (seen on the phone earlier)
- [ ] [Stories 1, 2] Simulator: Open a word's detail and tap its speaker; go back → Word is spoken; going back stops it. (seen on the phone earlier)
- [ ] [Stories 1, 2] Simulator: Capture a drawn screen, tap a passage; tap the speaker on the passage, then on a word row → Passage text, then the word, asked for in `zh-Hans`; ≤ 2 taps from the passage. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Open a word's detail with several sightings; tap the speaker beside a sentence, then another → That sentence is asked for in `zh-Hans`; the second replaces it. (seen on the phone earlier)
- [ ] [Story 2] Simulator (partly done): Tap the same icon while it speaks; tap another row's icon while one speaks → First stops; second replaces the first. (stop passes; replace is covered by `SpeakerTests`) (seen on the phone earlier)
- [ ] [Story 2] Simulator: Close the word sheet while speaking → Speech stops. (seen on the phone earlier)
- [ ] [Story 2] Simulator + Unit test: Simulator language English (the default), then `-AppleLanguages (fr)`: speak a word; `SpeakerTests` assert the language and the audio session category (playback, so the silent switch does not mute it) → Still `zh-Hans`; category `.playback`. (seen on the phone earlier)
- [ ] [Story 3] Unit test: `NoNetworkTests`; `SpeakerTests` with the synthesizer fake → Speech needs no connection and sends no text. (seen on the phone earlier)
- [ ] [Story 3] Simulator + Unit test: Scroll a seeded 100-row To Learn list (`-uitest-seed`) with the synthesizer fake counting `availableVoices` calls → No voice lookup while scrolling; speak controls still work and still disable with no voice. (unit: the fake counts the lookups)
- [ ] Unit test: `SpeakerTests`: post `AVAudioSession.interruptionNotification` (began, then ended with and without `shouldResume`) → Speech stops and does not resume; the session is released so other audio resumes.
