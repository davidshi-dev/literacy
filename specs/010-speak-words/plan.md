# Plan 010: Speak Words

## Approach

A `Speaker` in LiteracyKit owns what is speaking and toggles it. It talks to a small
`SpeechSynthesizing` protocol; `SystemSpeechSynthesizer` implements it with the system speech
synthesizer and its installed voices, and tests use a fake. The learning language names its voice
(`LearningLanguage.speechLanguage`, `zh-CN` for Simplified Chinese), so screens never pick a
language. The app holds one `Speaker` in `AppServices`. Screens only add a `SpeakButton` and, where
speech can't play, a `NoVoiceNotice`; both live in `App/Speech`.

Speech uses the playback audio session (spoken-audio mode), so the silent switch does not mute it,
and releases the session when done so other audio resumes. No dependency is added.

## Constitution Check

- I On-device: the system synthesizer runs offline; no text leaves the phone. Pass.
- II Apple frameworks: AVFoundation only. Pass.
- III Shared core: speaking logic and the language's voice are in LiteracyKit; the app is wiring. Pass.
- IV Test-first: `SpeakerTests` written before `Speaker`. What the app asks the synthesizer for and shows is a Sim check with the UI-test synthesizer; how a voice sounds is an advisory phone note. Pass.
- V YAGNI: no voice choice, speed or auto-play. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Speech/`: `Speaker`, `SystemSpeechSynthesizer`.
- `LearningLanguage.speechLanguage`, set in `SimplifiedChinese`.
- `App/Speech/SpeakButton.swift`: `SpeakButton`, `NoVoiceNotice`.
- Wired into `WordSheetView` (passage and word rows), `ToLearnListView` rows and `EntryDetailView` (word and each sighting sentence).
- Speech stops when those screens disappear (Story 2).
