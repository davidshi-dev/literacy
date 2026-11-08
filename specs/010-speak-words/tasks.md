# Tasks 010: Speak Words

- [x] `SpeakerTests` (speak, toggle, replace, finish, stop, no voice) then `Speaker`, `SpeechSynthesizing`
- [x] `LearningLanguage.speechLanguage`; `SimplifiedChinese` = zh-CN; stand-in language in tests
- [x] `SystemSpeechSynthesizer` (playback session, releases when done)
- [x] `SpeakButton` and `NoVoiceNotice`; `AppServices.speaker`
- [x] Wire word sheet passage and word rows (Stories 1, 2)
- [x] Wire To Learn rows and detail (Story 1)
- [x] Stop speech when screens disappear (Story 2)
- [x] Speak control on each sighting sentence in the word detail (Story 1)
- [x] Story 3: `Speaker` caches voice availability per language and looks again when voices change or the app becomes active; counting fake in `SpeakerTests`

## Open

Never tick a check without running it. Each simulator flow keeps its own time allowance (CLAUDE.md "Bounded runs").

### Unit, test first

- [x] [Story 2] `SpeakerTests`: an audio interruption posted on the injected notification center (began; then ended, with and without the resume hint) stops speech, clears the speaking item and starts nothing again. Then make `Speaker` observe it (`plan.md`).
- [x] [Story 3] Run `NoNetworkTests` and confirm it scans the speech sources (`LiteracyKit/Speech`, `App/Speech`): speech opens no connection and sends no text. Add nothing unless it does not.

### Stand-in

- [x] [Stories 1, 2, 3] `FakeSynthesizer` records each request (text, language) and counts voice lookups; the flows read both through the existing `-uitest-probes` view. Update the speech row in `docs/testing.md`.

### Simulator flows (`CaptureWordFlowsUITests`)

- [x] [Stories 1, 3] To Learn row: tap the speaker → that word is asked for in the learning language's voice (`zh-CN`) within 0.5 s, the row stays in the list, the control shows stop. (speak and stop already pass; add the text, language and time)
- [x] [Stories 1, 2] Word detail: tap its speaker, go back → the word is asked for; going back stops it.
- [x] [Stories 1, 2] Capture a drawn screen, tap a passage, tap the passage's speaker, then a word row's → the passage text, then the word, each in `zh-CN`; 2 taps from the passage; the second replaces the first.
- [x] [Story 1] Word detail with several sightings: tap a sentence's speaker, then another's → each sentence is asked for; the second replaces the first.
- [x] [Story 2] Close the word sheet while it speaks → speech stops.
- [x] [Story 3] Launch with `-AppleLanguages (fr)` and speak a word → still asked for in `zh-CN`.
- [x] [Story 3] Seeded 100-row To Learn list (`-uitest-seed 100`; in `PracticeFlowsUITests`, whose flows may replace the whole list): at most 1 voice lookup after the list draws, none added by scrolling, and a control still speaks afterwards.
- [x] [Stories 2, 3] Practice card (`PracticeSessionView`): leaving practice while the word speaks stops it, and with `-uitest-voice absent` the card says why its speaker is off. Write the flow first; fix the screen only if it fails.

### Close

- [x] Run `tools/test.sh unit` and `tools/test.sh sim CaptureFlowsUITests` (and the practice class if its flow was added); set each story's status and Open paragraph and the Status line in `spec.md` from the results.

### Story 3 remainder

- [x] [Story 3] Unit, test first: speech is asked for at the voice's normal pace, with no rate, pitch or volume override. Check it where the request is built (`SpeakerTests` if `Speaker` builds it; else a source scan of `App/Speech` with the shared `SourceScan` helper).
- [x] [Story 3] Simulator (`CaptureFlowsUITests`, `-uitest-voice absent`): capture a drawn screen and open a passage's word sheet, then open a word's detail → on each screen every speak control is disabled and exactly one notice says why and where to install a voice.
- [x] Run `tools/test.sh unit` and `tools/test.sh sim CaptureFlowsUITests`; set Story 3's status and Open paragraph in `spec.md` from the results.
