# Checklist: Speak Words

Every row is a Unit or Sim check; nothing needs the phone (`docs/testing.md`). Speech is the app's `SpeechSynthesizing`
port; the flows use the UI-test synthesizer (`-uitest-voice present|absent`, speaks for 2 s until stopped) and
assert what the app asked it to do and what the UI shows. Whether a real voice sounds right is advisory, not a
check. Core logic is covered by `swift test` (`SpeakerTests`). `Phone ✓` in brackets is what the owner heard
earlier.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | In To Learn, tap the speaker on a row | The synthesizer is asked for the word in `zh-Hans` within 0.5 s, the row stays in the list, the icon shows stop while speaking | FR-002, FR-005, FR-007, FR-009, SC-001 | Sim partial (speak and stop pass in CaptureFlowsUITests; the 0.5 s and the language are not asserted) (Phone ✓) |
| D2 | Sim | Tap the same icon while it speaks; tap another row's icon while one speaks | First stops; second replaces the first | FR-006, FR-007 | Sim partial (stop passes; replace is covered by `SpeakerTests`) (Phone ✓) |
| D3 | Sim | Open a word's detail and tap its speaker; go back | Word is spoken; going back stops it | FR-003, FR-008 | Open (Phone ✓) |
| D4 | Sim | Capture a drawn screen, tap a passage; tap the speaker on the passage, then on a word row | Passage text, then the word, asked for in `zh-Hans`; ≤ 2 taps from the passage | FR-001, FR-004, SC-002 | Open (Phone ✓) |
| D5 | Sim | Close the word sheet while speaking | Speech stops | FR-008 | Open (Phone ✓) |
| D6 | Sim + Unit | Simulator language English (the default), then `-AppleLanguages (fr)`: speak a word; `SpeakerTests` assert the language and the audio session category (playback, so the silent switch does not mute it) | Still `zh-Hans`; category `.playback` | FR-005 | Open (Phone ✓) |
| D7 | Unit | `NoNetworkTests`; `SpeakerTests` with the synthesizer fake | Speech needs no connection and sends no text | FR-011, SC-004 | Open (Phone ✓) |
| D8 | Unit | `SpeakerTests`: post `AVAudioSession.interruptionNotification` (began, then ended with and without `shouldResume`) | Speech stops and does not resume; the session is released so other audio resumes | Edge cases | Open |
| D10 | Sim | Open a word's detail with several sightings; tap the speaker beside a sentence, then another | That sentence is asked for in `zh-Hans`; the second replaces it | FR-012 | Open (Phone ✓) |
| D9 | Sim | `-uitest-voice absent` | Speaker icons disabled, one notice on each screen saying how to add a voice | FR-010, SC-003 | Sim ✓ (no-voice flow in CaptureFlowsUITests) |
| D11 | Sim + Unit | Scroll a seeded 100-row To Learn list (`-uitest-seed`) with the synthesizer fake counting `availableVoices` calls | No voice lookup while scrolling; speak controls still work and still disable with no voice | FR-013, SC-005 | Open (unit: the fake counts the lookups) |
