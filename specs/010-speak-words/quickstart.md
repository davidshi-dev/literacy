# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

Speech is the app's `SpeechSynthesizing` port; the flows use the UI-test synthesizer (`-uitest-voice present|absent`, speaks for 2 s until stopped) and assert what the app asked it to do and what the UI shows. Whether a real voice sounds right is advisory, not a check. Core logic is covered by `swift test` (`SpeakerTests`).

## Story 1: Hear a word

- Partly automated (simulator): In To Learn, tap the speaker on a row → The synthesizer is asked for the word in `zh-Hans` within 0.5 s, the row stays in the list, the icon shows stop while speaking. (speak and stop pass in CaptureFlowsUITests; the 0.5 s and the language are not asserted) (seen on the phone earlier)
- Not automated (simulator): Open a word's detail and tap its speaker; go back → Word is spoken; going back stops it. (seen on the phone earlier)
- Not automated (simulator): Capture a drawn screen, tap a passage; tap the speaker on the passage, then on a word row → Passage text, then the word, asked for in `zh-Hans`; ≤ 2 taps from the passage. (seen on the phone earlier)
- Not automated (simulator): Open a word's detail with several sightings; tap the speaker beside a sentence, then another → That sentence is asked for in `zh-Hans`; the second replaces it. (seen on the phone earlier)

## Story 2: Hear a passage on the translated view

- Partly automated (simulator): In To Learn, tap the speaker on a row → The synthesizer is asked for the word in `zh-Hans` within 0.5 s, the row stays in the list, the icon shows stop while speaking. (speak and stop pass in CaptureFlowsUITests; the 0.5 s and the language are not asserted) (seen on the phone earlier)
- Partly automated (simulator): Tap the same icon while it speaks; tap another row's icon while one speaks → First stops; second replaces the first. (stop passes; replace is covered by `SpeakerTests`) (seen on the phone earlier)
- Not automated (simulator): Open a word's detail and tap its speaker; go back → Word is spoken; going back stops it. (seen on the phone earlier)
- Not automated (simulator): Capture a drawn screen, tap a passage; tap the speaker on the passage, then on a word row → Passage text, then the word, asked for in `zh-Hans`; ≤ 2 taps from the passage. (seen on the phone earlier)
- Not automated (simulator): Close the word sheet while speaking → Speech stops. (seen on the phone earlier)
- Not automated (simulator + unit test): Simulator language English (the default), then `-AppleLanguages (fr)`: speak a word; `SpeakerTests` assert the language and the audio session category (playback, so the silent switch does not mute it) → Still `zh-Hans`; category `.playback`. (seen on the phone earlier)

## Story 3: Speech follows the language and the phone

- Partly automated (simulator): In To Learn, tap the speaker on a row → The synthesizer is asked for the word in `zh-Hans` within 0.5 s, the row stays in the list, the icon shows stop while speaking. (speak and stop pass in CaptureFlowsUITests; the 0.5 s and the language are not asserted) (seen on the phone earlier)
- Not automated (unit test): `NoNetworkTests`; `SpeakerTests` with the synthesizer fake → Speech needs no connection and sends no text. (seen on the phone earlier)
- Automated (simulator): `-uitest-voice absent` → Speaker icons disabled, one notice on each screen saying how to add a voice. (no-voice flow in CaptureFlowsUITests)
- Not automated (simulator + unit test): Scroll a seeded 100-row To Learn list (`-uitest-seed`) with the synthesizer fake counting `availableVoices` calls → No voice lookup while scrolling; speak controls still work and still disable with no voice. (unit: the fake counts the lookups)

## Edge cases and cross-cutting

- Not automated (unit test): `SpeakerTests`: post `AVAudioSession.interruptionNotification` (began, then ended with and without `shouldResume`) → Speech stops and does not resume; the session is released so other audio resumes.
