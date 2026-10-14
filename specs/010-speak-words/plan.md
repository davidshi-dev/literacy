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

`Speaker` keeps voice availability per speech language and looks again only when the installed voices
change or the app becomes active. It learns of both through the `NotificationCenter` it is given.
An audio interruption reaches it the same way: `Speaker` stops on it and starts nothing when it ends,
so the rule is unit-tested with the fake and the adapter needs no interruption code.

## Checks

- Unit (`SpeakerTests`, fake synthesizer): speak, toggle, replace, finish, stop, no voice, one lookup
  per language, recheck on voice change, stop on interruption.
- Simulator (`CaptureFlowsUITests`): the UI-test `FakeSynthesizer` records what it was asked for (text and
  language) and counts voice lookups, and the flows read that through the existing `-uitest-probes` view.
  One recorder serves every speech flow.
- Not checkable off the phone, because they live in the adapter to the system synthesizer: the audio
  session category (silent switch), turning other audio down and releasing the session. These are
  phone notes in `quickstart.md`.

## Constitution Check

- I On-device: the system synthesizer runs offline; no text leaves the phone. Pass.
- II Apple frameworks: AVFoundation only. Pass.
- III Shared core: speaking logic and the language's voice are in LiteracyKit; the app is wiring. Pass.
- IV Test-first: `SpeakerTests` written before `Speaker`. What the app asks the synthesizer for and shows is a Sim check with the UI-test synthesizer; the adapter is the only code left unchecked. Pass.
- V YAGNI: no voice choice, speed or auto-play. Pass.
- VI Fewest taps: 1 tap from a list row or the detail, 2 from a passage on the translated view (open the sheet, tap the control); stopping is 1 tap on the same control or none on leaving. None can be removed. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Speech/`: `Speaker`, `SystemSpeechSynthesizer`.
- `LearningLanguage.speechLanguage`, set in `SimplifiedChinese`.
- `App/Speech/SpeakButton.swift`: `SpeakButton`, `NoVoiceNotice`.
- Wired into `WordSheetView` (passage and word rows), `ToLearnListView` rows and `EntryDetailView` (word and each sighting sentence). The practice card (`PracticeSessionView`, `011-word-practice`) reuses `SpeakButton`.
- Speech stops when those screens disappear (Story 2).
